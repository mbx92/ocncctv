import { loadSystemShare } from '../../../../utils/systemExecution.js'
import { renderDocPdf } from '../../../../utils/docPdf.js'
import { renderReceiptPdf } from '../../../../utils/receiptPdf.js'
import { systemQuoteDoc, systemInvoiceDoc } from '../../../../utils/systemDocs.js'

export default defineEventHandler(async (event) => {
  const { kind, payload } = await loadSystemShare(getRouterParam(event, 'token'))
  const style = String(getQuery(event).tampilan || '') === 'resmi' ? 'resmi' : 'ringkas'
  let bytes
  let name
  if (kind === 'receipt') {
    bytes = await renderReceiptPdf(payload)
    name = `Kwitansi-${payload.number}`
  } else if (kind === 'invoice') {
    bytes = await renderDocPdf(systemInvoiceDoc(payload), style)
    name = payload.invoiceNumber
  } else {
    bytes = await renderDocPdf(systemQuoteDoc(payload), style)
    name = `${payload.number}-v${payload.version}`
  }
  setResponseHeaders(event, {
    'Content-Type': 'application/pdf',
    'Content-Disposition': `attachment; filename="${String(name).replace(/[^\w.-]+/g, '-')}.pdf"`
  })
  return send(event, Buffer.from(bytes))
})
