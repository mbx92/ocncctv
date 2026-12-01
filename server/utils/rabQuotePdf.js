import { quoteDoc } from '../../utils/docModel.js'
import { renderDocPdf } from './docPdf.js'

// Penawaran RAB & daftar harga paket. style: 'resmi' atau selain itu = ringkas.
export async function buildRabQuotePdf(quote, { style } = {}) {
  return renderDocPdf(quoteDoc(quote), style === 'resmi' ? 'resmi' : 'ringkas')
}

export function rabQuotePdfFilename(quote) {
  const raw = String(quote?.quoteNumber || 'penawaran').replace(/[^\w.-]+/g, '_')
  return `${raw}.pdf`
}
