import { useDb } from '../../../db/index.js'
import { requireAdmin } from '../../../utils/rbac.js'
import { logAudit } from '../../../utils/audit.js'
import { getCustomerOr404, linkRecords } from '../../../utils/customers.js'

// Hubungkan pekerjaan lama ke pelanggan: { records: [{ type: 'rab', id: 1 }, …] }.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const { records } = (await readBody(event)) || {}
  if (!Array.isArray(records) || !records.length) throw createError({ statusCode: 400, statusMessage: 'Pilih minimal satu pekerjaan' })
  const { customer, linked } = await useDb().transaction(async (tx) => {
    const row = await getCustomerOr404(tx, Number(getRouterParam(event, 'id')))
    return { customer: row, linked: await linkRecords(tx, row.id, records) }
  })
  const text = Object.entries(linked).filter(([, ids]) => ids.length).map(([type, ids]) => `${type} ${ids.join(', ')}`).join('; ')
  await logAudit(event, { action: 'update', entity: 'customer', entityId: customer.id, summary: `Hubungkan ke pelanggan "${customer.name}": ${text}` })
  return { id: customer.id, name: customer.name, linked }
})
