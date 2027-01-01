import { asc, isNotNull, isNull, sql } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'

// Daftar ringan untuk pilihan pelanggan di form.
export default defineEventHandler(async () => {
  const db = useDb()
  const c = schema.customers
  const count = (table) => db.select({ id: table.customerId, n: sql`count(*)::int` }).from(table).where(isNotNull(table.customerId)).groupBy(table.customerId)
  const [rows, projects, systems, rabs] = await Promise.all([
    db.select({ id: c.id, name: c.name, contactName: c.contactName, phone: c.phone, address: c.address, payerNames: c.payerNames }).from(c).where(isNull(c.archivedAt)).orderBy(asc(c.name)),
    count(schema.products), count(schema.systemProjects), count(schema.customOrders)
  ])
  const of = (list, id) => list.find((r) => r.id === id)?.n || 0
  return rows.map((r) => {
    const jobs = of(projects, r.id) + of(systems, r.id)
    const offers = of(rabs, r.id)
    return { ...r, work: jobs ? `${jobs} proyek` : offers ? `${offers} RAB` : '' }
  })
})
