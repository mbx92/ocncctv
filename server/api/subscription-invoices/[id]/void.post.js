import { and, eq, inArray } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { idParam } from '../../../utils/systemProjects.js'
import { getSubInvoiceOr404 } from '../../../utils/subscriptionBilling.js'
import { recheckInvoiceServices } from '../../../utils/subscriptionService.js'

// Batalkan invoice yang belum dibayar. Periodenya tidak ditagih ulang otomatis
// (mis. dibebaskan / ditagih manual di luar sistem).
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const db = useDb()
  const inv = await getSubInvoiceOr404(db, id)
  if (inv.status !== 'unpaid') throw createError({ statusCode: 409, statusMessage: 'Hanya invoice belum dibayar yang bisa dibatalkan' })
  await db.transaction(async (tx) => {
    await tx.update(schema.subscriptionInvoices).set({ status: 'void', voidedAt: new Date() }).where(eq(schema.subscriptionInvoices.id, id))
    await tx.delete(schema.systemShareLinks).where(and(inArray(schema.systemShareLinks.kind, ['sub_invoice', 'sub_receipt']), eq(schema.systemShareLinks.refId, id)))
  })
  await logAudit(event, { action: 'update', entity: 'subscription_invoice', entityId: id, summary: `Batalkan invoice ${inv.number}` })
  recheckInvoiceServices(id)
  return { ok: true }
})
