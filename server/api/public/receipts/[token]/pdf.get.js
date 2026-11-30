import { loadPublicReceipt, receiptPdfFilename } from '../../../../utils/receiptPayload.js'
import { renderReceiptPdf } from '../../../../utils/receiptPdf.js'

export default defineEventHandler(async (event) => {
  const { receipt } = await loadPublicReceipt(getRouterParam(event, 'token'))
  const bytes = await renderReceiptPdf(receipt)
  setResponseHeaders(event, {
    'Content-Type': 'application/pdf',
    'Content-Disposition': `attachment; filename="${receiptPdfFilename(receipt)}"`
  })
  return send(event, Buffer.from(bytes))
})
