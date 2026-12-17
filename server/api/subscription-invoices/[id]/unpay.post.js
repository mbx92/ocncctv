import { and, eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { requireAdmin } from '../../../utils/rbac.js'
import { idParam } from '../../../utils/systemProjects.js'
import { getSubInvoiceOr404 } from '../../../utils/subscriptionBilling.js'

// Nomor kwitansi tetap dicadangkan untuk invoice ini (dipakai lagi saat bayar dicatat ulang).
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = idParam(event)
  const db = useDb()
  const inv = await getSubInvoiceOr404(db, id)
  if (inv.status !== 'paid') throw createError({ statusCode: 409, statusMessage: 'Invoice belum lunas' })
  await db.transaction(async (tx) => {
    await tx.update(schema.subscriptionInvoices).set({ status: 'unpaid', paidAt: null, paidMethod: null }).where(eq(schema.subscriptionInvoices.id, id))
    await tx.delete(schema.systemShareLinks).where(and(eq(schema.systemShareLinks.kind, 'sub_receipt'), eq(schema.systemShareLinks.refId, id)))
  })
  await logAudit(event, { action: 'update', entity: 'subscription_invoice', entityId: id, summary: `Batalkan pembayaran ${inv.number} (kwitansi ${inv.receiptNumber} ditarik)` })
  return { ok: true }
})
