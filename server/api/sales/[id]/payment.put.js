import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { parseSalePayment, resolveDueDate } from '../../../utils/salePayment.js'
import { queueReminderDispatch } from '../../../utils/reminders.js'
import { auditReceipt, syncSettlementReceipt } from '../../../utils/receipts.js'

export default defineEventHandler(async (event) => {
  const id = Number(getRouterParam(event, 'id'))
  const body = (await readBody(event).catch(() => null)) || {}
  const db = useDb()
  const [existing] = await db.select().from(schema.sales).where(eq(schema.sales.id, id))
  if (!existing) throw createError({ statusCode: 404, statusMessage: 'Penjualan tidak ditemukan' })

  const payment = parseSalePayment(
    { ...body, paymentStatus: body.paymentStatus || (body.paid === false ? 'unpaid' : 'paid') },
    existing.channel,
    body.paidAt || existing.date,
    existing
  )
  const { row, receipt } = await db.transaction(async (tx) => {
    const [row] = await tx
      .update(schema.sales)
      .set({
        ...payment,
        dueDate: resolveDueDate({
          dueDate: body.dueDate,
          paymentStatus: payment.paymentStatus,
          saleDate: existing.date,
          existingDueDate: existing.dueDate
        })
      })
      .where(eq(schema.sales.id, id))
      .returning()
    // Lunas → terbitkan kwitansi pelunasan; dibatalkan lunas → kwitansi dibatalkan.
    const receipt = await syncSettlementReceipt(tx, row)
    return { row, receipt }
  })
  await logAudit(event, {
    action: 'update',
    entity: 'sale',
    entityId: id,
    summary:
      payment.paymentStatus === 'paid'
        ? `Tandai lunas penjualan id ${id}`
        : `Tandai belum bayar penjualan id ${id}`
  })
  if (receipt.action !== 'none') await auditReceipt(event, receipt.action, receipt.receipt)
  queueReminderDispatch('sale-payment')
  const active = receipt.action === 'void' ? null : receipt.receipt
  return { ...row, settlementReceipt: active ? { id: active.id, number: active.number } : null }
})
