import { invoiceDoc } from '../../utils/docModel.js'
import { renderDocPdf } from './docPdf.js'

export { logoPngBytes } from './logoPng.js'

// style: 'resmi' (kop surat) atau selain itu = ringkas (pita kiri).
export async function buildInvoicePdf(invoice, { style } = {}) {
  return renderDocPdf(invoiceDoc(invoice), style === 'resmi' ? 'resmi' : 'ringkas')
}

export function invoicePdfFilename(invoice) {
  const raw = String(invoice?.invoiceNumber || 'invoice').replace(/[^\w.-]+/g, '_')
  return `${raw}.pdf`
}
