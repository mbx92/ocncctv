import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { allocateReceiptNumber } from '../../../utils/receipts.js'
import { idParam } from '../../../utils/systemProjects.js'
import { ymdOrToday, PAYMENT_METHOD_LABEL } from '../../../utils/systemExecution.js'
import { getSubInvoiceOr404 } from '../../../utils/subscriptionBilling.js'
import { recheckInvoiceServices } from '../../../utils/subscriptionService.js'

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const body = (await readBody(event)) || {}
  const db = useDb()
  const row = await db.transaction(async (tx) => {
    const inv = await getSubInvoiceOr404(tx, id)
    if (inv.status !== 'unpaid') throw createError({ statusCode: 409, statusMessage: inv.status === 'paid' ? 'Invoice sudah lunas' : 'Invoice sudah dibatalkan' })
    const date = ymdOrToday(body.date)
    const receiptNumber = inv.receiptNumber || await allocateReceiptNumber(tx, date)
    const [updated] = await tx.update(schema.subscriptionInvoices).set({
      status: 'paid',
      paidAt: date,
      paidMethod: PAYMENT_METHOD_LABEL[body.method] ? body.method : 'transfer',
      receiptNumber
    }).where(eq(schema.subscriptionInvoices.id, id)).returning()
    return updated
  })
  await logAudit(event, { action: 'update', entity: 'subscription_invoice', entityId: id, summary: `Invoice ${row.number} lunas · ${row.receiptNumber}` })
  // Aktifkan lagi aplikasi klien di latar belakang; kalau Coolify gagal, jadwal berikutnya mencoba lagi.
  recheckInvoiceServices(id)
  return row
})
