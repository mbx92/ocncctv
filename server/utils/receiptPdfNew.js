import { PDFDocument, StandardFonts } from 'pdf-lib'
import { docCase, docText } from './docModel.js'
import { formatInvoiceIDR } from './invoice.js'
import { WHITE, painter } from './pdfPainter.js'
import { hex } from './pdfText.js'
import { formatLongDate } from './receiptRules.js'

// Kwitansi A5 mendatar; susunannya sama dengan components/ReceiptSheetNew.vue.
// Koordinat dalam piksel lembar (794 × 560), diskalakan ke poin PDF oleh painter().
const PAGE_W = 595.28
const PAGE_H = 419.53
const L = 140
const R = 740

const C = { ink: hex('#181D20'), soft: hex('#48545E'), muted: hex('#5D6973'), blue: hex('#0A6EBD'), tint: hex('#DCECF9') }

export async function renderReceiptPdf(r) {
  const pdf = await PDFDocument.create()
  pdf.setTitle(`Kwitansi ${r.number}`)
  const page = pdf.addPage([PAGE_W, PAGE_H])
  const f = { reg: await pdf.embedFont(StandardFonts.Helvetica), bold: await pdf.embedFont(StandardFonts.HelveticaBold) }
  const p = painter(page, f)

  p.rect(0, 0, 97, 560, C.ink)
  p.mark(24, 34, 49, WHITE)

  // Kop: judul dan nomor di kiri, nama usaha di kanan
  p.text('Kwitansi', L, 34, 28, { font: f.bold })
  p.text(`${r.number}, ${docCase(r.kindLabel).toLowerCase()}`, L, 70, 13, { color: C.muted, maxW: 330 })
  p.text(formatLongDate(r.issuedAt), R, 38, 13, { font: f.bold, align: 'right' })
  p.text(r.business?.name || 'OCN', R, 57, 12, { color: C.soft, align: 'right', maxW: 280, minSize: 9 })
  const contact = [r.business?.address, r.business?.phone].filter(Boolean).join(', ').replace(/\s*\n\s*/g, ', ')
  if (contact) p.text(contact, R, 74, 11, { color: C.muted, align: 'right', maxW: 280, minSize: 8 })

  const fields = [
    ['Sudah terima dari', r.from],
    ['Uang sejumlah', r.amountWords],
    ['Untuk pembayaran', r.purpose],
    ['Cara bayar', r.method]
  ]
  let y = 118
  for (const [label, value] of fields) {
    const rows = p.rows(docText(value) || '-', 13.5, R - L - 150).slice(0, 2)
    p.text(label, L, y, 13, { color: C.muted })
    rows.forEach((row, i) => p.text(row, L + 150, y + i * 17, 13.5, { font: f.bold }))
    y += 24 + rows.length * 14
  }

  // Nominal dan status
  y = 290
  const amount = formatInvoiceIDR(r.amount)
  const w = Math.max(170, p.width(amount, 24, f.bold) + 40)
  p.box(L, y, w, 56, C.tint, 12)
  p.text(amount, L + 20, y + 18, 24, { font: f.bold, color: r.voided ? C.muted : C.blue })
  p.pill(r.voided ? 'Batal' : 'Dibayar', L + w + 16 + p.width(r.voided ? 'Batal' : 'Dibayar', 11.5) + 18, y + 17, r.voided ? 'void' : 'paid')

  // Ringkasan
  let sy = y + 78
  p.text(docCase(r.summaryTitle || 'RINGKASAN PROYEK'), L, sy, 11.5, { color: C.muted })
  sy += 20
  for (const row of r.summary?.rows || []) {
    const font = row.strong ? f.bold : f.reg
    p.text(docText(row.label), L, sy, 12, { font, color: row.strong ? C.ink : C.soft, maxW: 170, minSize: 9 })
    p.text(formatInvoiceIDR(row.value), L + 290, sy, 12, { font, align: 'right' })
    sy += 19
  }

  // Tanda tangan
  const cx = R - 100
  p.text(`${r.city || 'Denpasar'}, ${formatLongDate(r.issuedAt)}`, cx, y + 78, 12, { color: C.soft, align: 'center', maxW: 210, minSize: 9 })
  p.text('Penerima,', cx, y + 95, 12, { color: C.soft, align: 'center' })
  p.text(r.signer || r.business?.name || 'OCN', cx, y + 172, 13.5, { font: f.bold, align: 'center', maxW: 210, minSize: 9 })

  if (r.footer) p.text(docText(r.footer), L, 526, 11, { color: C.muted, maxW: R - L, minSize: 8 })
  return pdf.save()
}
