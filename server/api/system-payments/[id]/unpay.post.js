import { and, eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { requireAdmin } from '../../../utils/rbac.js'
import { idParam } from '../../../utils/systemProjects.js'
import { getPaymentOr404 } from '../../../utils/systemExecution.js'

// Batalkan pencatatan bayar (salah input). Nomor kwitansi tetap dicadangkan untuk termin ini
// (dipakai lagi saat bayar dicatat ulang) supaya nomor KWT tidak pernah dipakai pembayaran lain.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = idParam(event)
  const db = useDb()
  const payment = await getPaymentOr404(db, id)
  if (payment.status !== 'paid') throw createError({ statusCode: 409, statusMessage: 'Termin belum lunas' })
  await db.transaction(async (tx) => {
    await tx.update(schema.systemProjectPayments)
      .set({ status: 'invoiced', paidAt: null, paidMethod: null })
      .where(eq(schema.systemProjectPayments.id, id))
    await tx.delete(schema.systemShareLinks)
      .where(and(eq(schema.systemShareLinks.kind, 'receipt'), eq(schema.systemShareLinks.refId, id)))
  })
  await logAudit(event, { action: 'update', entity: 'system_payment', entityId: id, summary: `Batalkan pembayaran "${payment.label}" (kwitansi ${payment.receiptNumber} ditarik)` })
  return { ok: true }
})
