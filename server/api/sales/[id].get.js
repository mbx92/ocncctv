import { eq, inArray } from 'drizzle-orm'
import { getSettings } from '../../utils/settings.js'
import { ensureSaleInvoiceNumber, loadSaleInvoiceRow, buildInvoicePayload } from '../../utils/invoice.js'
import { useDb, schema } from '../../db/index.js'
import { activeSettlementReceipt } from '../../utils/receipts.js'

export default defineEventHandler(async (event) => {
  const id = Number(getRouterParam(event, 'id'))
  const db = useDb()
  const payload = await db.transaction(async (tx) => {
    const row = await loadSaleInvoiceRow(tx, schema, id)
    if (!row) throw createError({ statusCode: 404, statusMessage: 'Penjualan tidak ditemukan' })
    const ensured = await ensureSaleInvoiceNumber(tx, schema, row)
    return { ...row, invoiceNumber: ensured.invoiceNumber }
  })
  const settings = await getSettings()
  const invoice = await buildInvoicePayload(db, schema, payload, settings)
  // Tambahan khusus halaman admin; tidak ikut ke tautan publik.
  const [extra] = await db
    .select({ paymentNotes: schema.sales.paymentNotes, imageKey: schema.products.imageKey })
    .from(schema.sales)
    .leftJoin(schema.products, eq(schema.sales.productId, schema.products.id))
    .where(eq(schema.sales.id, id))
  const numbers = invoice.receipts.map((r) => r.number)
  const receiptIds = numbers.length
    ? await db
        .select({ id: schema.paymentReceipts.id, number: schema.paymentReceipts.number })
        .from(schema.paymentReceipts)
        .where(inArray(schema.paymentReceipts.number, numbers))
    : []
  const idByNumber = new Map(receiptIds.map((r) => [r.number, r.id]))
  return {
    ...invoice,
    receipts: invoice.receipts.map((r) => ({ ...r, id: idByNumber.get(r.number) || null })),
    settlementReceipt: await activeSettlementReceipt(db, id),
    sale: {
      ...extra,
      id,
      productId: payload.productId,
      productName: invoice.title,
      invoiceNumber: payload.invoiceNumber,
      customerName: payload.customerName || payload.customCustomerName,
      quantity: payload.quantity,
      salePricePerUnit: payload.salePricePerUnit,
      paymentStatus: payload.paymentStatus,
      paymentMethod: payload.paymentMethod,
      paidAt: payload.paidAt,
      dueDate: payload.dueDate,
      discountAmount: payload.discountAmount,
      discountKind: payload.discountKind,
      discountPercent: payload.discountPercent,
      downPaymentAmount: payload.downPaymentAmount
    }
  }
})
