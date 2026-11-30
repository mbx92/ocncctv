import { useDb } from '../../../db/index.js'
import { buildReceiptPayload, receiptPdfFilename } from '../../../utils/receiptPayload.js'
import { renderReceiptPdf } from '../../../utils/receiptPdf.js'

export default defineEventHandler(async (event) => {
  const id = Number(getRouterParam(event, 'id'))
  if (!Number.isInteger(id) || id <= 0) throw createError({ statusCode: 404, statusMessage: 'Kwitansi tidak ditemukan' })
  const receipt = await buildReceiptPayload(useDb(), id)
  const bytes = await renderReceiptPdf(receipt)
  setResponseHeaders(event, {
    'Content-Type': 'application/pdf',
    'Content-Disposition': `attachment; filename="${receiptPdfFilename(receipt)}"`
  })
  return send(event, Buffer.from(bytes))
})
