import { useDb } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { assertNameFree, insertCustomer, parseCustomerBody } from '../../utils/customers.js'

export default defineEventHandler(async (event) => {
  const values = parseCustomerBody((await readBody(event)) || {})
  const row = await useDb().transaction(async (tx) => {
    await assertNameFree(tx, values.nameKey)
    return insertCustomer(tx, values)
  })
  await logAudit(event, { action: 'create', entity: 'customer', entityId: row.id, summary: `Tambah pelanggan "${row.name}"` })
  return row
})
