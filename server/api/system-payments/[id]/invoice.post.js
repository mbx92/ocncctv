import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { idParam } from '../../../utils/systemProjects.js'
import { allocateSystemInvoiceNumber, getPaymentOr404, ymdOrToday } from '../../../utils/systemExecution.js'

// Terbitkan invoice untuk termin. Nomor invoice tetap walau tanggal diubah lagi.
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const body = (await readBody(event)) || {}
  const db = useDb()
  const row = await db.transaction(async (tx) => {
    const payment = await getPaymentOr404(tx, id)
    if (payment.status !== 'planned') throw createError({ statusCode: 409, statusMessage: 'Termin sudah ditagihkan' })
    if (!payment.amount) throw createError({ statusCode: 400, statusMessage: 'Nominal termin masih 0' })
    const date = ymdOrToday(body.date)
    const invoiceNumber = payment.invoiceNumber || await allocateSystemInvoiceNumber(tx, date)
    const [updated] = await tx.update(schema.systemProjectPayments).set({
      status: 'invoiced',
      invoiceNumber,
      invoicedAt: date,
      dueDate: /^\d{4}-\d{2}-\d{2}$/.test(body.dueDate || '') ? body.dueDate : payment.dueDate
    }).where(eq(schema.systemProjectPayments.id, id)).returning()
    return updated
  })
  await logAudit(event, { action: 'update', entity: 'system_payment', entityId: id, summary: `Invoice ${row.invoiceNumber} untuk "${row.label}"` })
  return row
})
