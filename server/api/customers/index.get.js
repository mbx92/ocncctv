import { asc } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { listDuplicates, loadCustomerRecords } from '../../utils/customers.js'
import { summarizeCustomer } from '../../../utils/customers.js'

export default defineEventHandler(async () => {
  const db = useDb()
  const rows = await db.select().from(schema.customers).orderBy(asc(schema.customers.name))
  const records = await loadCustomerRecords(db, rows.map((r) => r.id))
  return {
    customers: rows.map(({ nameKey: _k, ...r }) => ({ ...r, ...summarizeCustomer(records.get(r.id)) })),
    duplicates: await listDuplicates(db, rows)
  }
})
