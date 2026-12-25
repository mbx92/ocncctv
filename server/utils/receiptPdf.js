import { parseDocDesign } from './docDesign.js'
import { renderReceiptPdf as renderLegacy } from './receiptPdfLegacy.js'
import { renderReceiptPdf as renderNew } from './receiptPdfNew.js'

// PDF kwitansi, dengan desain dari Pengaturan > Dokumen.
export function renderReceiptPdf(receipt) {
  return parseDocDesign(receipt.business?.design) === 'new' ? renderNew(receipt) : renderLegacy(receipt)
}
