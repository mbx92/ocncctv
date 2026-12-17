import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { allocateReceiptNumber } from '../../../utils/receipts.js'
import { idParam } from '../../../utils/systemProjects.js'
import { allocateSystemInvoiceNumber, getPaymentOr404, ymdOrToday, PAYMENT_METHOD_LABEL } from '../../../utils/systemExecution.js'

// Catat pembayaran termin → status lunas + nomor kwitansi (urutan KWT bersama).
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const body = (await readBody(event)) || {}
  const db = useDb()
  const row = await db.transaction(async (tx) => {
    const payment = await getPaymentOr404(tx, id)
    if (payment.status === 'paid') throw createError({ statusCode: 409, statusMessage: 'Termin sudah lunas' })
    const date = ymdOrToday(body.date)
    const invoiceNumber = payment.invoiceNumber || await allocateSystemInvoiceNumber(tx, date)
    const receiptNumber = payment.receiptNumber || await allocateReceiptNumber(tx, date)
    const [updated] = await tx.update(schema.systemProjectPayments).set({
      status: 'paid',
      invoiceNumber,
      invoicedAt: payment.invoicedAt || date,
      paidAt: date,
      paidMethod: PAYMENT_METHOD_LABEL[body.method] ? body.method : 'transfer',
      receiptNumber
    }).where(eq(schema.systemProjectPayments.id, id)).returning()
    return updated
  })
  await logAudit(event, { action: 'update', entity: 'system_payment', entityId: id, summary: `Termin "${row.label}" lunas · ${row.receiptNumber}` })
  return row
})
