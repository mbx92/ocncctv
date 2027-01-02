import { asc, sql } from 'drizzle-orm'
import { daysBetween } from '../../utils/dateText.js'
import { localDateStr, toDateStr } from './dates.js'

/** Nilai stok sekarang dengan harga beli terakhir. Stok minus (belum dihitung ulang) dianggap nol. */
export function stockValueOf(rows) {
  return rows.reduce((sum, r) => sum + Math.round(Math.max(Number(r.quantity) || 0, 0) * Math.max(Number(r.price) || 0, 0)), 0)
}

export async function loadStockValue(db, schema) {
  const read = (t) => db.select({ quantity: t.stockQuantity, price: t.pricePerUnit }).from(t)
  const [goods, supplies] = await Promise.all([read(schema.packaging), read(schema.materials)])
  return { date: localDateStr(), goods: stockValueOf(goods), supplies: stockValueOf(supplies) }
}

/** Catat nilai stok hari ini; dipanggil berkala, jadi yang tersisa adalah nilai terakhir hari itu. */
export async function recordStockValue(db, schema) {
  const { date, goods, supplies } = await loadStockValue(db, schema)
  await db
    .insert(schema.stockValues)
    .values({ date, goods, supplies })
    .onConflictDoUpdate({ target: schema.stockValues.date, set: { goods, supplies, updatedAt: sql`now()` } })
}

/** Catatan dengan tanggal paling dekat; yang lebih awal menang bila sama jauh. */
export function nearestStockValue(rows, date) {
  const gap = (r) => Math.abs(daysBetween(r.date, date))
  return rows.reduce((best, r) => (!best || gap(r) < gap(best) ? r : best), null)
}

export async function loadStockValueAt(db, schema, date) {
  const now = await loadStockValue(db, schema)
  if (date >= now.date) return now
  const rows = await db.select().from(schema.stockValues).orderBy(asc(schema.stockValues.date))
  const past = rows.map((r) => ({ date: toDateStr(r.date), goods: r.goods, supplies: r.supplies })).filter((r) => r.date < now.date)
  return nearestStockValue([...past, now], date)
}
