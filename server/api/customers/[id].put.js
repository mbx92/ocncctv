import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { assertNameFree, getCustomerOr404, parseCustomerBody } from '../../utils/customers.js'

// Hanya kolom yang dikirim yang berubah. Nama di RAB, invoice, dan kwitansi yang sudah ada tidak ikut berubah.
export default defineEventHandler(async (event) => {
  const id = Number(getRouterParam(event, 'id'))
  const values = parseCustomerBody((await readBody(event)) || {}, { partial: true })
  const row = await useDb().transaction(async (tx) => {
    const old = await getCustomerOr404(tx, id)
    if (values.nameKey) await assertNameFree(tx, values.nameKey, id)
    if (!Object.keys(values).length) return old
    const [updated] = await tx.update(schema.customers).set(values).where(eq(schema.customers.id, id)).returning()
    return updated
  })
  const verb = 'archivedAt' in values ? (values.archivedAt ? 'Arsipkan' : 'Aktifkan lagi') : 'Ubah'
  await logAudit(event, { action: 'update', entity: 'customer', entityId: id, summary: `${verb} pelanggan "${row.name}"` })
  return row
})
