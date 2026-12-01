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
  return { ...invoice, settlementReceipt: await activeSettlementReceipt(db, id) }
})
