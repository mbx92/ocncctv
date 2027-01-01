import { eq, inArray } from 'drizzle-orm'
import { usePackagingLot } from './packagingLots.js'
import { isUnitItem } from './projectSurplus.js'
import { normalizeProductStatus } from './projectStatus.js'
import { loadProjectRequiredByPackaging } from './rabPurchase.js'
import { loadStockReservations } from './stockReserve.js'

const qtyOf = (value) => Math.max(Math.round(Number(value) || 0), 0)

/**
 * Pilih lot untuk memenuhi `need`: lot yang dibeli untuk proyek ini dulu, lalu sisa terlama.
 * Dari lot milik proyek lain yang belum selesai, hanya kelebihan di atas kebutuhannya yang boleh
 * diambil: `holds` = jumlah yang ditahan per proyek. Tanpa `holds`, seluruh lotnya ditahan.
 */
export function planLotUsage({ lots, need, stock, projectId, openProjectIds = new Set(), holds = new Map() }) {
  let left = Math.min(qtyOf(need), qtyOf(stock))
  const own = (lot) => lot.originProjectId === projectId
  const held = new Map(holds)
  const usable = lots
    .map((lot) => {
      if (own(lot) || !openProjectIds.has(lot.originProjectId)) return lot
      const hold = Math.min(held.get(lot.originProjectId) ?? Infinity, Math.max(lot.remaining, 0))
      if (held.has(lot.originProjectId)) held.set(lot.originProjectId, held.get(lot.originProjectId) - hold)
      return { ...lot, remaining: lot.remaining - hold }
    })
    .filter((lot) => lot.remaining > 0)
    .sort((a, b) => own(b) - own(a) || String(a.receivedDate).localeCompare(String(b.receivedDate)) || a.id - b.id)
  const picks = []
  for (const lot of usable) {
    if (left <= 0) break
    const quantity = Math.min(lot.remaining, left)
    picks.push({ lotId: lot.id, quantity })
    left -= quantity
  }
  return picks
}

/**
 * Saat proyek selesai, kebutuhan yang belum tercatat dipotong dari stok: kabel roll (masuk stok saat
 * dibeli) dan barang satuan yang diambil dari gudang. Barang satuan yang dibeli untuk proyek ini sudah
 * tercatat sebagai pemakaian langsung. Stok yang kurang tidak menggagalkan penyelesaian.
 */
export async function consumeProjectStock(tx, schema, projectId, date) {
  const { required, packagingList } = await loadProjectRequiredByPackaging(tx, schema, projectId)
  const items = packagingList.filter((item) => required.get(item.id) > 0)
  if (!items.length) return []

  const lots = await tx
    .select()
    .from(schema.packagingLots)
    .where(inArray(schema.packagingLots.packagingId, items.map((item) => item.id)))
  const moves = lots.length
    ? await tx.select().from(schema.packagingLotMoves).where(inArray(schema.packagingLotMoves.lotId, lots.map((lot) => lot.id)))
    : []
  const originIds = [...new Set(lots.map((lot) => lot.originProjectId).filter(Boolean))]
  const origins = originIds.length
    ? await tx.select({ id: schema.products.id, status: schema.products.status }).from(schema.products).where(inArray(schema.products.id, originIds))
    : []
  const openProjectIds = new Set(origins.filter((p) => normalizeProductStatus(p.status) !== 'done').map((p) => p.id))
  const reservations = await loadStockReservations(tx, schema)
  const total = (rows) => rows.reduce((sum, move) => sum + qtyOf(move.quantity), 0)

  const changes = []
  for (const item of items) {
    const itemLots = lots
      .filter((lot) => lot.packagingId === item.id)
      .map((lot) => ({ ...lot, remaining: qtyOf(lot.quantityIn) - total(moves.filter((move) => move.lotId === lot.id)) }))
    const lotIds = new Set(itemLots.map((lot) => lot.id))
    const used = total(moves.filter((move) => move.projectId === projectId && lotIds.has(move.lotId)))
    const need = required.get(item.id) - used
    if (need <= 0) continue
    const [fresh] = await tx.select({ stock: schema.packaging.stockQuantity }).from(schema.packaging).where(eq(schema.packaging.id, item.id)).for('update')
    // Stok yang diisi manual belum punya lot; buatkan supaya pemakaiannya terlacak.
    const untracked = qtyOf(fresh?.stock) - itemLots.reduce((sum, lot) => sum + Math.max(lot.remaining, 0), 0)
    if (untracked > 0) {
      const [lot] = await tx
        .insert(schema.packagingLots)
        .values({ packagingId: item.id, source: 'opening', quantityIn: untracked, unitCost: item.pricePerUnit, receivedDate: date })
        .returning()
      itemLots.push({ ...lot, remaining: untracked })
    }
    // Roll milik proyek berjalan disisihkan; barang satuan yang tersisa di lot memang stok bebas.
    const reserved = isUnitItem(item) ? new Set() : openProjectIds
    const holds = new Map(
      (reservations.get(item.id)?.projects || []).filter((p) => p.projectId !== projectId).map((p) => [p.projectId, p.own])
    )
    for (const id of openProjectIds) if (!holds.has(id)) holds.set(id, 0)
    const picks = planLotUsage({ lots: itemLots, need, stock: fresh?.stock, projectId, openProjectIds: reserved, holds })
    for (const pick of picks) await usePackagingLot(tx, schema, { ...pick, projectId, date })
    const taken = total(picks)
    changes.push({ packagingId: item.id, name: item.name, unit: item.unit || '', returned: 0, taken, short: need - taken })
  }
  return changes
}
