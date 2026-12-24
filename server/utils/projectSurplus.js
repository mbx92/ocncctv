import { eq, inArray, sql } from 'drizzle-orm'
import { packagingRollInfo } from './cableRoll.js'
import { loadProjectRequiredByPackaging } from './rabPurchase.js'

function qtyOf(value) {
  return Math.max(Math.round(Number(value) || 0), 0)
}

// Barang satuan (bukan kabel roll / kemasan isi banyak). Roll sudah masuk stok saat dibeli,
// jadi tidak ada "pemakaian langsung" yang perlu dikembalikan.
export function isUnitItem(packaging) {
  if (!packaging) return false
  if (qtyOf(packaging.unitsPerPurchase) > 1) return false
  return !packagingRollInfo(packaging)
}

async function loadProjectPurchaseEntries(tx, schema, productId) {
  const purchases = await tx
    .select({ id: schema.supplierPurchases.id, date: schema.supplierPurchases.date })
    .from(schema.supplierPurchases)
    .where(eq(schema.supplierPurchases.projectId, productId))
  if (!purchases.length) return { entries: [], projectMoves: [] }
  const purchaseMap = new Map(purchases.map((row) => [row.id, row]))

  const lines = (
    await tx
      .select()
      .from(schema.supplierPurchaseLines)
      .where(inArray(schema.supplierPurchaseLines.purchaseId, [...purchaseMap.keys()]))
  ).filter((line) => line.itemType === 'packaging' && line.packagingId)
  if (!lines.length) return { entries: [], projectMoves: [] }

  const lots = await tx
    .select()
    .from(schema.packagingLots)
    .where(inArray(schema.packagingLots.purchaseLineId, lines.map((line) => line.id)))
  const lotByLine = new Map(lots.map((lot) => [lot.purchaseLineId, lot]))

  const packagingIds = [...new Set(lines.map((line) => line.packagingId))]
  const allLots = await tx
    .select({ id: schema.packagingLots.id, packagingId: schema.packagingLots.packagingId })
    .from(schema.packagingLots)
    .where(inArray(schema.packagingLots.packagingId, packagingIds))
  const lotPackaging = new Map(allLots.map((lot) => [lot.id, lot.packagingId]))
  const moves = allLots.length
    ? await tx
        .select()
        .from(schema.packagingLotMoves)
        .where(inArray(schema.packagingLotMoves.lotId, allLots.map((lot) => lot.id)))
    : []

  const entries = []
  for (const line of lines) {
    const lot = lotByLine.get(line.id)
    if (!lot) continue
    const lotMoves = moves.filter((move) => move.lotId === lot.id)
    const directMove =
      lotMoves.find((move) => !move.affectsStock && move.projectId === productId) || null
    entries.push({
      line,
      lot,
      purchase: purchaseMap.get(line.purchaseId),
      directMove,
      lotUsed: lotMoves.reduce((sum, move) => sum + qtyOf(move.quantity), 0)
    })
  }

  // Pemakaian sisa stok (lot mana pun) oleh proyek ini, per produk.
  const projectMoves = moves
    .filter((move) => move.affectsStock && move.projectId === productId)
    .map((move) => ({ ...move, packagingId: lotPackaging.get(move.lotId) }))

  return { entries, projectMoves }
}

async function setDirectMove(tx, schema, entry, productId, nextQty) {
  if (entry.directMove) {
    if (nextQty > 0) {
      await tx
        .update(schema.packagingLotMoves)
        .set({ quantity: nextQty })
        .where(eq(schema.packagingLotMoves.id, entry.directMove.id))
    } else {
      await tx.delete(schema.packagingLotMoves).where(eq(schema.packagingLotMoves.id, entry.directMove.id))
    }
    return
  }
  if (nextQty <= 0) return
  await tx.insert(schema.packagingLotMoves).values({
    lotId: entry.lot.id,
    projectId: productId,
    quantity: nextQty,
    date: entry.purchase?.date || entry.lot.receivedDate,
    affectsStock: false
  })
}

/**
 * Menyamakan barang yang dibeli untuk proyek dengan kebutuhan proyek saat ini.
 * - Qty proyek dikurangi setelah barang dibeli → kelebihan masuk stok gudang
 *   (pemakaian lot berkurang, "qty masuk stok" di baris pembelian bertambah).
 * - Qty dinaikkan lagi → barang yang tadi dikembalikan diambil lagi dari stok, sejauh masih ada.
 * Nilai pembelian (pengeluaran) tidak berubah; hanya alokasi antara proyek dan gudang.
 */
export async function syncProjectPurchaseSurplus(tx, schema, productId) {
  const { entries, projectMoves } = await loadProjectPurchaseEntries(tx, schema, productId)
  if (!entries.length) return []
  const { required, packagingList } = await loadProjectRequiredByPackaging(tx, schema, productId)
  const packagingMap = new Map(packagingList.map((row) => [row.id, row]))

  const byPackaging = new Map()
  for (const entry of entries) {
    const list = byPackaging.get(entry.line.packagingId) || []
    list.push(entry)
    byPackaging.set(entry.line.packagingId, list)
  }

  const changes = []
  for (const [packagingId, list] of byPackaging) {
    const packaging = packagingMap.get(packagingId)
    // Hanya produk yang ada di lingkup proyek; pembelian di luar RAB/tambahan dibiarkan.
    if (!required.has(packagingId) || !isUnitItem(packaging)) continue

    const direct = list.reduce((sum, entry) => sum + qtyOf(entry.directMove?.quantity), 0)
    const fromStock = projectMoves
      .filter((move) => move.packagingId === packagingId)
      .reduce((sum, move) => sum + qtyOf(move.quantity), 0)
    const target = Math.max(qtyOf(required.get(packagingId)) - fromStock, 0)
    if (direct === target) continue

    let stock = qtyOf(packaging.stockQuantity)
    let returned = 0
    let taken = 0

    if (direct > target) {
      let surplus = direct - target
      const newestFirst = [...list].sort(
        (a, b) => String(b.purchase?.date).localeCompare(String(a.purchase?.date)) || b.line.id - a.line.id
      )
      for (const entry of newestFirst) {
        if (surplus <= 0) break
        const used = qtyOf(entry.directMove?.quantity)
        const give = Math.min(surplus, used, qtyOf(entry.line.quantity) - qtyOf(entry.line.stockQuantity))
        if (give <= 0) continue
        await setDirectMove(tx, schema, entry, productId, used - give)
        await tx
          .update(schema.supplierPurchaseLines)
          .set({ stockQuantity: qtyOf(entry.line.stockQuantity) + give })
          .where(eq(schema.supplierPurchaseLines.id, entry.line.id))
        surplus -= give
        returned += give
      }
      stock += returned
    } else {
      let deficit = target - direct
      const oldestFirst = [...list].sort(
        (a, b) => String(a.purchase?.date).localeCompare(String(b.purchase?.date)) || a.line.id - b.line.id
      )
      for (const entry of oldestFirst) {
        if (deficit <= 0 || stock <= 0) break
        const lotRemaining = qtyOf(entry.lot.quantityIn) - entry.lotUsed
        const take = Math.min(deficit, qtyOf(entry.line.stockQuantity), lotRemaining, stock)
        if (take <= 0) continue
        await setDirectMove(tx, schema, entry, productId, qtyOf(entry.directMove?.quantity) + take)
        await tx
          .update(schema.supplierPurchaseLines)
          .set({ stockQuantity: qtyOf(entry.line.stockQuantity) - take })
          .where(eq(schema.supplierPurchaseLines.id, entry.line.id))
        deficit -= take
        taken += take
        stock -= take
      }
    }

    if (!returned && !taken) continue
    const delta = returned - taken
    await tx
      .update(schema.packaging)
      .set({ stockQuantity: sql`GREATEST(${schema.packaging.stockQuantity} + ${delta}, 0)` })
      .where(eq(schema.packaging.id, packagingId))
    changes.push({
      packagingId,
      name: packaging.name,
      unit: packaging.unit || '',
      returned,
      taken
    })
  }
  return changes
}

export function describeSurplusChanges(changes) {
  const parts = []
  for (const row of changes || []) {
    const unit = row.unit ? ` ${row.unit}` : ''
    if (row.returned) parts.push(`${row.name} ${row.returned}${unit} kembali ke stok`)
    if (row.taken) parts.push(`${row.name} ${row.taken}${unit} diambil dari stok`)
    if (row.short) parts.push(`${row.name} kurang ${row.short}${unit} di stok`)
  }
  return parts.join(', ')
}
