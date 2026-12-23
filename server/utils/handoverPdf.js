import { PDFDocument, StandardFonts } from 'pdf-lib'
import { localDateStr } from './dates.js'
import { painter } from './pdfPainter.js'
import { hex, safe } from './pdfText.js'
import { formatLongDate } from './receiptRules.js'

// Bukti serah terima akses, A4 tegak. Koordinat dalam piksel lembar (794 x 1123).
const S = 595.28 / 794
const L = 56
const R = 738
const BOTTOM = 1060
const C = { ink: hex('#181D20'), soft: hex('#48545E'), muted: hex('#5D6973'), line: hex('#E4E9EC'), tint: hex('#F3F5F6') }

const place = (i) => [[i.address, i.port].filter(Boolean).join(':'), i.username].filter(Boolean).join(', ') || '-'
export function signedTime(value) {
  const d = new Date(value)
  const [time, zone] = new Intl.DateTimeFormat('id-ID', { hour: '2-digit', minute: '2-digit', timeZoneName: 'short' }).format(d).split(' ')
  return `${formatLongDate(localDateStr(d))}, ${time} ${zone || ''}`.trim()
}

/** passwords=true hanya untuk salinan yang diunduh pelanggan sendiri. */
export async function renderHandoverPdf(doc, { passwords = false } = {}) {
  const pdf = await PDFDocument.create()
  pdf.setTitle(`${passwords ? 'Akses perangkat' : 'Bukti serah terima akses'} ${doc.number}`)
  const f = { reg: await pdf.embedFont(StandardFonts.Helvetica), bold: await pdf.embedFont(StandardFonts.HelveticaBold) }
  let p
  let y
  const newPage = () => {
    p = painter(pdf.addPage([595.28, 841.89]), f)
    y = 56
  }
  const room = (h) => { if (y + h > BOTTOM) newPage() }
  newPage()

  p.text(passwords ? 'Akses perangkat' : 'Bukti serah terima akses', L, 58, 26, { font: f.bold })
  p.text(`${doc.number}, ${formatLongDate(localDateStr(new Date(doc.signedAt)))}`, L, 92, 12, { color: C.muted })
  p.mark(R - 44, 56, 44, C.ink)
  y = 132
  for (const [label, value] of [['Proyek', doc.projectName], ['Pelanggan', doc.customerName || '-'], ['Penerima', [doc.recipientName, doc.recipientRole].filter(Boolean).join(', ')]]) {
    p.text(label, L, y, 13, { color: C.muted })
    y += Math.max(28, p.paragraph(value, L + 126, y, 13, R - L - 126, { font: f.bold, lh: 18 }) + 10)
  }
  y += 8

  const cols = passwords
    ? [['Perangkat', L + 12, 215, (i) => i.name], ['Alamat dan username', L + 242, 215, place], ['Password', L + 472, 200, passwordCell]]
    : [['Perangkat', L + 12, 225, (i) => i.name], ['Alamat dan username', L + 254, 275, place], ['Nomor seri', L + 548, 125, (i) => i.serialNumber || '-']]
  function passwordCell(i) {
    if (i.stale) return 'Sudah diganti, minta tautan baru'
    if (!i.password) return '-'
    // Huruf PDF bawaan tidak mengenal semua tanda; lebih baik kosong daripada password yang salah.
    return safe(f.bold, i.password) === i.password ? i.password : 'Lihat di halaman tautan'
  }
  const head = () => {
    p.rect(L, y, R - L, 36, C.tint)
    for (const [label, x] of cols) p.text(label, x, y + 12, 12, { color: C.soft })
    y += 36
  }
  head()
  for (const item of doc.items) {
    const cells = cols.map(([, x, w, get], n) => ({ x, w, value: get(item), font: passwords && n === 2 ? f.bold : f.reg }))
    const h = Math.max(...cells.map((c) => p.paragraphHeight(c.value, 13, c.w, { font: c.font, lh: 18 }))) + 23
    if (y + h > BOTTOM) { newPage(); head() }
    for (const c of cells) p.paragraph(c.value, c.x, y + 12, 13, c.w, { font: c.font, lh: 18 })
    y += h
    p.hline(L, y, R - L, C.line)
  }
  y += 28
  room(30)
  if (passwords) {
    y += p.paragraph('Simpan dokumen ini di tempat aman. Siapa pun yang membacanya bisa membuka perangkat Anda.', L, y, 12, R - L, { color: C.soft })
    return pdf.save()
  }
  p.text('Password tidak dicantumkan di dokumen ini.', L, y, 12, { color: C.muted })
  y += 42

  room(30)
  p.text('Penerima menyatakan', L, y, 13, { font: f.bold })
  y += 28
  doc.statements.forEach((line, n) => {
    const str = `${n + 1}. ${line}`
    room(p.paragraphHeight(str, 13, R - L, { lh: 19 }) + 9)
    y += p.paragraph(str, L, y, 13, R - L, { lh: 19 }) + 9
  })
  y += 32

  room(190)
  const right = L + 306
  p.text('Yang menyerahkan', L, y, 13, { color: C.soft })
  p.text('Yang menerima', right, y, 13, { color: C.soft })
  if (doc.signature) p.page.drawSvgPath(doc.signature, { x: right * S, y: p.Y(y + 20), scale: 0.78 * S, borderColor: C.ink, borderWidth: 2.4, borderLineCap: 1 })
  y += 118
  p.hline(L, y, 256, C.line)
  p.hline(right, y, 256, C.line)
  p.text(doc.businessName, L, y + 14, 13, { font: f.bold, maxW: 256, minSize: 9 })
  p.text(doc.signerName, right, y + 14, 13, { font: f.bold, maxW: 256, minSize: 9 })
  y += 56
  p.text(doc.signedVia === 'link' ? `Ditandatangani lewat tautan pada ${signedTime(doc.signedAt)}, setelah kode verifikasi cocok.` : `Ditandatangani di tempat pada ${signedTime(doc.signedAt)}.`, L, y, 12, { color: C.muted })
  return pdf.save()
}
