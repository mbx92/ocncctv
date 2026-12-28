import { and, eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { idParam } from '../../../utils/systemProjects.js'
import { getPaymentOr404 } from '../../../utils/systemExecution.js'

// Batalkan invoice yang belum dibayar: termin kembali ke rencana sehingga nominalnya bisa diubah
// atau terminnya dihapus. Nomor invoice lama hangus; tagihan berikutnya memakai nomor baru.
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const db = useDb()
  const payment = await db.transaction(async (tx) => {
    await tx.select({ id: schema.systemProjectPayments.id }).from(schema.systemProjectPayments)
      .where(eq(schema.systemProjectPayments.id, id)).for('update')
    const current = await getPaymentOr404(tx, id)
    if (current.status === 'paid') throw createError({ statusCode: 409, statusMessage: 'Termin sudah lunas. Batalkan pembayarannya dulu' })
    if (current.status !== 'invoiced') throw createError({ statusCode: 409, statusMessage: 'Termin belum ditagihkan' })
    await tx.insert(schema.systemVoidedInvoices).values({
      projectId: current.projectId,
      paymentId: id,
      invoiceNumber: current.invoiceNumber,
      receiptNumber: current.receiptNumber,
      label: current.label,
      amount: current.amount,
      invoicedAt: current.invoicedAt
    })
    await tx.update(schema.systemProjectPayments)
      .set({ status: 'planned', invoiceNumber: null, invoicedAt: null })
      .where(eq(schema.systemProjectPayments.id, id))
    await tx.delete(schema.systemShareLinks)
      .where(and(eq(schema.systemShareLinks.kind, 'invoice'), eq(schema.systemShareLinks.refId, id)))
    return current
  })
  await logAudit(event, { action: 'update', entity: 'system_payment', entityId: id, summary: `Batalkan invoice ${payment.invoiceNumber} untuk "${payment.label}"` })
  return { ok: true }
})
