import { inArray } from 'drizzle-orm'
import { toDateStr, localDateStr } from './dates.js'
import { findPackagingForLine, loadPackagingBase } from './packagingMatch.js'
import { loadProjectScopeLines } from './projectLines.js'
import { lineStockQty } from './stockReserve.js'

// Proyek yang dibuat mulai tanggal ini memakai modal nyata (harga nota); yang lama tetap modal RAB.
export const ACTUAL_COST_FROM = '2027-01-01'

const num = (value) => Math.max(Number(value) || 0, 0)

export function usesActualCost(project) {
  const created = project?.createdAt instanceof Date ? localDateStr(project.createdAt) : toDateStr(project?.createdAt)
  return Boolean(created) && created >= ACTUAL_COST_FROM
}

/** Harga modal satu satuan stok dari lot: harga nota + bagian ongkir, atau modal yang dicatat. */
export function lotUnitCost(lot, line, purchase, item) {
  if (line && purchase && num(lot.quantityIn)) {
    const fees = num(purchase.shippingFee) + num(purchase.platformFee)
    const goods = num(purchase.totalAmount) - fees
    const amount = num(line.amount) + (goods > 0 ? (fees * num(line.amount)) / goods : 0)
    return amount / num(lot.quantityIn)
  }
  return num(lot.unitCost ?? item?.pricePerUnit)
}

/**
 * Modal barang satu proyek. `needs`: [{ packagingId, quantity, unitCost, cost }] dari RAB + tambahan;
 * `uses`: barang yang sudah tercatat terpakai; `held`: pembelian proyek ini yang masih di gudang (roll).
 * Kebutuhan yang belum punya nota dihitung dengan harga RAB sebagai perkiraan.
 */
export function actualGoodsCost({ needs, uses, held = [] }) {
  const covered = new Map()
  const add = (id, quantity) => covered.set(id, (covered.get(id) || 0) + quantity)
  let bought = 0
  let stock = 0
  let estimate = 0
  for (const use of uses) {
    if (use.own) bought += use.quantity * use.unitCost
    else stock += use.quantity * use.unitCost
    add(use.packagingId, use.quantity)
  }
  const pool = held.map((lot) => ({ ...lot }))
  for (const need of needs) {
    if (!need.packagingId) {
      estimate += need.cost
      continue
    }
    const done = Math.min(covered.get(need.packagingId) || 0, need.quantity)
    add(need.packagingId, -done)
    let left = need.quantity - done
    for (const lot of pool) {
      if (left <= 0) break
      if (lot.packagingId !== need.packagingId) continue
      const take = Math.min(lot.quantity, left)
      bought += take * lot.unitCost
      lot.quantity -= take
      left -= take
    }
    estimate += left * need.unitCost
  }
  const parts = { bought: Math.round(bought), stock: Math.round(stock), estimate: Math.round(estimate) }
  return { ...parts, total: parts.bought + parts.stock + parts.estimate }
}

/** Map projectId → modal nyata, hanya untuk proyek yang memakainya. */
export async function loadProjectActualCosts(db, schema, projects) {
  const ids = (projects || []).filter(usesActualCost).map((p) => p.id)
  const out = new Map()
  if (!ids.length) return out
  const { packagingList, links } = await loadPackagingBase(db, schema)
  const itemById = new Map(packagingList.map((item) => [item.id, item]))
  const scope = await loadProjectScopeLines(db, schema, ids)
  const moves = await db.select().from(schema.packagingLotMoves).where(inArray(schema.packagingLotMoves.projectId, ids))
  const ownLots = await db.select().from(schema.packagingLots).where(inArray(schema.packagingLots.originProjectId, ids))
  const missing = [...new Set(moves.map((move) => move.lotId))].filter((id) => !ownLots.some((lot) => lot.id === id))
  const otherLots = missing.length ? await db.select().from(schema.packagingLots).where(inArray(schema.packagingLots.id, missing)) : []
  const lots = new Map([...ownLots, ...otherLots].map((lot) => [lot.id, lot]))
  const lineIds = [...lots.values()].map((lot) => lot.purchaseLineId).filter(Boolean)
  const lineRows = lineIds.length ? await db.select().from(schema.supplierPurchaseLines).where(inArray(schema.supplierPurchaseLines.id, lineIds)) : []
  const purchaseIds = [...new Set(lineRows.map((line) => line.purchaseId))]
  const purchaseRows = purchaseIds.length ? await db.select().from(schema.supplierPurchases).where(inArray(schema.supplierPurchases.id, purchaseIds)) : []
  const lineById = new Map(lineRows.map((line) => [line.id, line]))
  const purchaseById = new Map(purchaseRows.map((row) => [row.id, row]))
  const costOf = (lot) => {
    const line = lineById.get(lot.purchaseLineId)
    return lotUnitCost(lot, line, purchaseById.get(line?.purchaseId), itemById.get(lot.packagingId))
  }
  // Roll proyek ini bisa sebagian sudah dipakai proyek lain, jadi semua pemakaian lotnya dihitung.
  const ownMoves = ownLots.length
    ? await db.select().from(schema.packagingLotMoves).where(inArray(schema.packagingLotMoves.lotId, ownLots.map((lot) => lot.id)))
    : []

  for (const id of ids) {
    const needs = (scope.get(id) || []).filter((line) => !line.omitted).map((line) => {
      const item = findPackagingForLine(packagingList, line, links)
      const cost = Math.round(num(line.quantity) * num(line.costPrice))
      const quantity = item ? lineStockQty(line, item) : 0
      return { packagingId: quantity ? item.id : null, quantity, unitCost: quantity ? cost / quantity : 0, cost }
    })
    const uses = moves.filter((move) => move.projectId === id && lots.has(move.lotId)).map((move) => {
      const lot = lots.get(move.lotId)
      return { packagingId: lot.packagingId, quantity: num(move.quantity), unitCost: costOf(lot), own: lot.originProjectId === id }
    })
    const held = ownLots.filter((lot) => lot.originProjectId === id).map((lot) => ({
      packagingId: lot.packagingId,
      unitCost: costOf(lot),
      quantity: Math.max(num(lot.quantityIn) - ownMoves.filter((m) => m.lotId === lot.id).reduce((sum, m) => sum + num(m.quantity), 0), 0)
    }))
    out.set(id, actualGoodsCost({ needs, uses, held }))
  }
  return out
}
