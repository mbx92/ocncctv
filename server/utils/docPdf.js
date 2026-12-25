import { parseDocDesign } from './docDesign.js'
import { renderDocPdf as renderLegacy } from './docPdfLegacy.js'
import { renderDocPdf as renderNew } from './docPdfNew.js'

// PDF invoice & penawaran, dengan desain dari Pengaturan > Dokumen.
export function renderDocPdf(doc, style) {
  return parseDocDesign(doc.business?.design) === 'new' ? renderNew(doc, style) : renderLegacy(doc, style)
}
