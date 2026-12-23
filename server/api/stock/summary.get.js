import { and, count, eq, gte, isNotNull, lte, max, sql } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { localDateStr, monthStartStr } from '../../utils/dates.js'

// Angka bersama untuk halaman Stok dan Pembelian: jumlah per tab, barang jual yang
// dipakai proyek bulan ini (harga beli sekarang), dan tanggal beli terakhir perlengkapan.
export default defineEventHandler(async () => {
  const db = useDb()
  const moves = schema.packagingLotMoves
  const lines = schema.supplierPurchaseLines
  const total = (table) => db.select({ n: count() }).from(table).then((r) => r[0].n)
  const [products, materials, machines, purchases, [used], bought] = await Promise.all([
    total(schema.packaging),
    total(schema.materials),
    total(schema.machines),
    total(schema.supplierPurchases),
    db
      .select({ value: sql`coalesce(sum(${moves.quantity}::bigint * ${schema.packaging.pricePerUnit}), 0)`.mapWith(Number) })
      .from(moves)
      .innerJoin(schema.packagingLots, eq(moves.lotId, schema.packagingLots.id))
      .innerJoin(schema.packaging, eq(schema.packagingLots.packagingId, schema.packaging.id))
      .where(and(isNotNull(moves.projectId), gte(moves.date, monthStartStr()), lte(moves.date, localDateStr()))),
    db
      .select({ materialId: lines.materialId, date: max(schema.supplierPurchases.date) })
      .from(lines)
      .innerJoin(schema.supplierPurchases, eq(lines.purchaseId, schema.supplierPurchases.id))
      .where(isNotNull(lines.materialId))
      .groupBy(lines.materialId)
  ])
  return {
    counts: { products, materials, machines, purchases },
    usedThisMonth: used?.value || 0,
    lastBought: Object.fromEntries(bought.map((r) => [r.materialId, r.date]))
  }
})
