import { useDb } from '../../../db/index.js'
import { requireAdmin } from '../../../utils/rbac.js'
import { logAudit } from '../../../utils/audit.js'
import { mergeCustomers } from '../../../utils/customers.js'

// Pelanggan di alamat dipertahankan; semua pekerjaan `fromId` dipindah ke sini.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const keepId = Number(getRouterParam(event, 'id'))
  const { fromId } = (await readBody(event)) || {}
  const { customer, merged } = await useDb().transaction((tx) => mergeCustomers(tx, keepId, Number(fromId)))
  await logAudit(event, { action: 'update', entity: 'customer', entityId: keepId, summary: `Gabungkan pelanggan "${merged.name}" ke "${customer.name}"` })
  return customer
})
