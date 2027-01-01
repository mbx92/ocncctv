import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { requireAdmin } from '../../utils/rbac.js'
import { logAudit } from '../../utils/audit.js'
import { getCustomerOr404, loadCustomerRecords } from '../../utils/customers.js'
import { summarizeCustomer } from '../../../utils/customers.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const db = useDb()
  const row = await getCustomerOr404(db, Number(getRouterParam(event, 'id')))
  const records = (await loadCustomerRecords(db, [row.id])).get(row.id)
  if (summarizeCustomer(records).recordCount) {
    throw createError({ statusCode: 409, statusMessage: 'Pelanggan ini punya riwayat. Arsipkan, atau gabungkan dengan pelanggan lain.' })
  }
  await db.delete(schema.customers).where(eq(schema.customers.id, row.id))
  await logAudit(event, { action: 'delete', entity: 'customer', entityId: row.id, summary: `Hapus pelanggan "${row.name}"` })
  return { ok: true }
})
