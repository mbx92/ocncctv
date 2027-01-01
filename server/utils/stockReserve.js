import { inArray } from 'drizzle-orm'
import { cableRollInfo, isMeterUnit, isRollUnit, packagingRollInfo, requiredMeters, rollsForMeters } from './cableRoll.js'
import { RAB_OPEN_STATUSES, loadRabLines, presentRabLines } from './customOrders.js'
import { findPackagingForLine, loadPackagingBase, matchKeyOf, similarPackaging } from './packagingMatch.js'
import { loadProjectScopeLines } from './projectLines.js'
import { normalizeProductStatus } from './projectStatus.js'

const qtyOf = (value) => Math.max(Math.round(Number(value) || 0), 0)

/** Jumlah baris RAB dalam satuan stok barangnya (kabel: meter). */
export function lineStockQty(line, packaging) {
  const count = line.omitted ? 0 : qtyOf(line.quantity)
  return isRollUnit(line.unit) ? requiredMeters(count, line.unit, packagingRollInfo(packaging)) : count
}

/**
 * Bagi stok satu barang ke proyek berjalan. Tiap proyek lebih dulu mendapat barang yang dibeli
 * untuknya (`own`), lalu sisanya dibagi menurut urutan deal. `claims` sudah terurut.
 */
export function allocateStock(stock, claims) {
  let left = qtyOf(stock)
  const out = claims.map((claim) => {
    const own = Math.min(qtyOf(claim.need), qtyOf(claim.own), left)
    left -= own
    return { ...claim, own, quantity: own }
  })
  for (const row of out) {
    const more = Math.min(qtyOf(row.need) - row.quantity, left)
    row.quantity += more
    left -= more
  }
  return { free: left, projects: out.filter((row) => row.quantity > 0) }
}

/**
 * Stok yang dipesan proyek deal yang belum selesai:
 * Map packagingId → { free, reserved, projects: [{ projectId, name, quantity, own }] }.
 */
export async function loadStockReservations(db, schema, base) {
  const { packagingList, links } = base || (await loadPackagingBase(db, schema))
  const projects = (
    await db
      .select({ id: schema.products.id, name: schema.products.name, customerName: schema.products.customerName, status: schema.products.status })
      .from(schema.products)
  )
    .filter((p) => normalizeProductStatus(p.status) !== 'done')
    .sort((a, b) => a.id - b.id)
  const scope = await loadProjectScopeLines(db, schema, projects.map((p) => p.id))
  const need = new Map()
  for (const p of projects) {
    for (const line of scope.get(p.id) || []) {
      const item = findPackagingForLine(packagingList, line, links)
      if (!item) continue
      const key = `${item.id}:${p.id}`
      need.set(key, (need.get(key) || 0) + lineStockQty(line, item))
    }
  }
  const itemIds = [...new Set([...need.keys()].map((key) => Number(key.split(':')[0])))]
  const own = new Map()
  const used = new Map()
  if (itemIds.length) {
    const lots = await db.select().from(schema.packagingLots).where(inArray(schema.packagingLots.packagingId, itemIds))
    const moves = lots.length
      ? await db.select().from(schema.packagingLotMoves).where(inArray(schema.packagingLotMoves.lotId, lots.map((lot) => lot.id)))
      : []
    const lotById = new Map(lots.map((lot) => [lot.id, { ...lot, remaining: qtyOf(lot.quantityIn) }]))
    for (const move of moves) {
      const lot = lotById.get(move.lotId)
      lot.remaining -= qtyOf(move.quantity)
      const key = `${lot.packagingId}:${move.projectId}`
      used.set(key, (used.get(key) || 0) + qtyOf(move.quantity))
    }
    for (const lot of lotById.values()) {
      const key = `${lot.packagingId}:${lot.originProjectId}`
      own.set(key, (own.get(key) || 0) + Math.max(lot.remaining, 0))
    }
  }
  const out = new Map()
  for (const item of packagingList) {
    const claims = projects
      .map((p) => {
        const key = `${item.id}:${p.id}`
        return { projectId: p.id, name: p.customerName || p.name, need: (need.get(key) || 0) - (used.get(key) || 0), own: own.get(key) || 0 }
      })
      .filter((claim) => claim.need > 0)
    const { free, projects: rows } = allocateStock(item.stockQuantity, claims)
    out.set(item.id, { free, reserved: rows.reduce((sum, row) => sum + row.quantity, 0), projects: rows })
  }
  return out
}

/** Stok yang bebas untuk satu proyek: stok dikurangi pesanan proyek lain. */
export function freeForProject(reservation, projectId) {
  if (!reservation) return 0
  const mine = reservation.projects.find((row) => row.projectId === projectId)
  return reservation.free + (mine?.quantity || 0)
}

/** Hitungan stok tiap baris RAB yang belum deal. Murni, tanpa database. */
export function planRabStock(lines, { packagingList, links, reservations, drafts = new Map() }) {
  const left = new Map()
  const suggest = (line) =>
    similarPackaging(packagingList, line).map((item) => ({
      id: item.id, name: item.name, unit: item.unit, free: reservations.get(item.id)?.free || 0
    }))
  return (lines || []).map((line) => {
    if (line.lineType === 'service' || !String(line.name || '').trim()) return null
    const item = findPackagingForLine(packagingList, line, links)
    const key = matchKeyOf(line)
    const roll = item ? packagingRollInfo(item) : cableRollInfo({ name: line.name, code: line.code, unit: line.unit, costPrice: line.costPrice })
    const inRolls = isRollUnit(line.unit)
    const required = item ? lineStockQty(line, item) : roll ? requiredMeters(line.quantity, inRolls ? 'roll' : 'm', roll) : qtyOf(line.quantity)
    const info = reservations.get(item?.id)
    // Dua baris dengan barang yang sama berbagi stok yang sama.
    const free = item ? (left.get(item.id) ?? info?.free ?? 0) : 0
    const fromStock = Math.min(required, free)
    if (item) left.set(item.id, free - fromStock)
    const short = required - fromStock
    const perRoll = roll?.metersPerRoll || 0
    const buy = perRoll ? rollsForMeters(short, perRoll) : short
    const unit = item?.unit || (roll ? 'meter' : line.unit || 'pcs')
    const cost = Math.max(Math.round(Number(line.costPrice) || 0), 0)
    const buyPrice = perRoll && !inRolls ? cost * perRoll : cost
    return {
      matchKey: key,
      packagingId: item?.id || null,
      packagingName: item?.name || '',
      skipped: !line.packagingId && links.has(key) && links.get(key) == null,
      required,
      unit: isMeterUnit(unit) ? 'm' : unit,
      stock: qtyOf(item?.stockQuantity),
      reserved: info?.reserved || 0,
      reservedBy: (info?.projects || []).map(({ projectId, name, quantity }) => ({ projectId, name, quantity })),
      free,
      fromStock,
      buy,
      buyUnit: perRoll ? roll.purchaseUnit : unit,
      perRoll,
      leftover: perRoll ? buy * perRoll - short : 0,
      stockValue: fromStock * qtyOf(item?.pricePerUnit),
      buyValue: buy * buyPrice,
      state: !short ? 'stock' : fromStock ? 'partial' : info?.reserved ? 'reserved' : 'buy',
      drafts: drafts.get(item?.id) || [],
      suggestions: item || line.packagingId ? [] : suggest(line)
    }
  })
}

/** Barang stok yang juga diminta RAB lain yang belum deal: Map packagingId → [nama pelanggan]. */
async function loadDraftDemand(db, schema, { packagingList, links }, exceptId) {
  const orders = (
    await db
      .select({ id: schema.customOrders.id, customerName: schema.customOrders.customerName })
      .from(schema.customOrders)
      .where(inArray(schema.customOrders.status, RAB_OPEN_STATUSES))
  ).filter((order) => order.id !== exceptId)
  const lineMap = await loadRabLines(db, orders.map((order) => order.id))
  const out = new Map()
  for (const order of orders) {
    for (const line of presentRabLines(lineMap.get(order.id))) {
      if (line.lineType === 'service') continue
      const item = findPackagingForLine(packagingList, line, links)
      if (!item) continue
      const names = out.get(item.id) || []
      if (!names.includes(order.customerName)) names.push(order.customerName)
      out.set(item.id, names)
    }
  }
  return out
}

export async function checkRabStock(db, schema, { lines, orderId }) {
  const base = await loadPackagingBase(db, schema)
  const reservations = await loadStockReservations(db, schema, base)
  const drafts = await loadDraftDemand(db, schema, base, orderId)
  return planRabStock(lines, { ...base, reservations, drafts })
}
