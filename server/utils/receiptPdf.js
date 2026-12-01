import { PDFDocument, StandardFonts, degrees, rgb } from 'pdf-lib'
import { formatInvoiceIDR } from './invoice.js'
import { logoPngBytes } from './logoPng.js'
import { formatLongDate } from './receiptRules.js'

// Kwitansi A5 mendatar. Koordinat di bawah memakai piksel board Penpot "10 · Dokumen · Kwitansi"
// (794 × 560) lalu diskalakan ke poin PDF.
const PAGE_W = 595.28
const PAGE_H = 419.53
const S = PAGE_W / 794
const L = 112
const R = 754
const CW = R - L

export const hex = (h) => {
  const n = parseInt(String(h || '#000000').slice(1), 16)
  return rgb(((n >> 16) & 255) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255)
}
const C = {
  ink900: hex('#1F2429'),
  ink700: hex('#3B424B'),
  ink600: hex('#48515C'),
  ink500: hex('#5B6672'),
  ink400: hex('#7A8592'),
  ink300: hex('#AAB2BC'),
  ink100: hex('#E9EBEE'),
  a50: hex('#F1F6FA'),
  a100: hex('#E2EEF6'),
  a500: hex('#1F7AAB'),
  a600: hex('#18628C'),
  a700: hex('#164F71'),
  white: rgb(1, 1, 1)
}

const REPLACE = { '→': '->', '←': '<-', '−': '-', '≈': '~', '✓': 'v' }

const DROP = /[\r​-‍︀-️]|\p{Extended_Pictographic}|\p{Emoji_Modifier}/u

// Font standar PDF hanya WinAnsi: emoji & karakter tak terlihat dibuang, baris baru/tab jadi spasi,
// sisanya yang tidak bisa dikodekan jadi '?'.
export function safe(font, text) {
  let out = ''
  for (const ch of String(text ?? '')) {
    if (DROP.test(ch)) continue
    const sub = ch === '\n' || ch === '\t' ? ' ' : (REPLACE[ch] ?? ch)
    try {
      font.encodeText(sub)
      out += sub
    } catch {
      out += '?'
    }
  }
  return out
}

export function fit(font, text, size, maxWidth, minSize) {
  let s = size
  while (s > minSize && font.widthOfTextAtSize(text, s) > maxWidth) s -= 0.5
  if (font.widthOfTextAtSize(text, s) <= maxWidth) return { text, size: s }
  let t = text
  while (t.length > 1 && font.widthOfTextAtSize(`${t}…`, s) > maxWidth) t = t.slice(0, -1)
  return { text: `${t.trimEnd()}…`, size: s }
}

export async function renderReceiptPdf(r) {
  const doc = await PDFDocument.create()
  doc.setTitle(`Kwitansi ${r.number}`)
  const page = doc.addPage([PAGE_W, PAGE_H])
  const f = {
    reg: await doc.embedFont(StandardFonts.Helvetica),
    bold: await doc.embedFont(StandardFonts.HelveticaBold),
    ital: await doc.embedFont(StandardFonts.HelveticaOblique),
    mono: await doc.embedFont(StandardFonts.CourierBold),
    monoReg: await doc.embedFont(StandardFonts.Courier)
  }
  const y = (px) => PAGE_H - px * S
  // Teks dengan "top" pada py (piksel Penpot) dan ukuran px.
  const text = (str, px, py, sizePx, o = {}) => {
    const font = o.font || f.reg
    const clean = safe(font, str)
    let size = sizePx * S
    let value = clean
    if (o.maxWidthPx) ({ text: value, size } = fit(font, clean, size, o.maxWidthPx * S, (o.minSizePx || sizePx) * S))
    const w = font.widthOfTextAtSize(value, size)
    let x = px * S
    if (o.align === 'right') x -= w
    if (o.align === 'center') x -= w / 2
    page.drawText(value, { x, y: y(py) - size * 0.82, size, font, color: o.color || C.ink900 })
    return w
  }
  const rect = (px, py, w, h, o) =>
    page.drawRectangle({
      x: px * S,
      y: y(py + h),
      width: w * S,
      height: h * S,
      color: o.fill,
      borderColor: o.stroke,
      borderWidth: o.stroke ? (o.sw || 1) * S : 0
    })
  const hline = (px, py, w, color, sw = 1, dash) =>
    page.drawLine({
      start: { x: px * S, y: y(py) },
      end: { x: (px + w) * S, y: y(py) },
      thickness: sw * S,
      color,
      dashArray: dash
    })

  // Pita kiri
  rect(0, 0, 76, 560, { fill: C.ink900 })
  rect(76, 0, 4, 560, { fill: C.a500 })
  const png = logoPngBytes()
  if (png) {
    try {
      const img = await doc.embedPng(png)
      page.drawImage(img, { x: 18 * S, y: y(64), width: 40 * S, height: 40 * S })
    } catch {
      /* logo opsional */
    }
  }
  {
    const size = 26 * S
    const ls = 10 * S
    const chars = [...'KWITANSI']
    const total = chars.reduce((sum, ch) => sum + f.bold.widthOfTextAtSize(ch, size) + ls, -ls)
    const x = 38 * S + size * 0.36
    let cy = y(280) - total / 2
    for (const ch of chars) {
      page.drawText(ch, { x, y: cy, size, font: f.bold, color: C.white, rotate: degrees(90) })
      cy += f.bold.widthOfTextAtSize(ch, size) + ls
    }
  }
  text(r.kindLabel, 38, 520, 8.5, { font: f.bold, color: C.a100, align: 'center' })

  // Kop
  text(r.business?.name || 'OCN', L, 34, 20, { font: f.bold, maxWidthPx: CW - 290, minSizePx: 13 })
  const contact = [r.business?.address, r.business?.phone].filter(Boolean).join(' · ').replace(/\s*\n\s*/g, ', ')
  if (contact) text(contact, L, 62, 11, { color: C.ink500, maxWidthPx: CW - 290, minSizePx: 8.5 })
  text('Nomor', R, 30, 10, { color: C.ink500, align: 'right' })
  text(r.number, R, 45, 15, { font: f.mono, align: 'right' })
  text(formatLongDate(r.issuedAt, true), R, 66, 11, { color: C.ink500, align: 'right' })
  hline(L, 92, CW, C.ink900, 2)
  hline(L, 96, CW, C.a500, 1)

  // Baris isian
  const rows = [
    ['Sudah terima dari', r.from, f.reg],
    ['Uang sejumlah', r.amountWords, f.ital],
    ['Untuk pembayaran', r.purpose, f.reg],
    ['Cara bayar', r.method, f.reg]
  ]
  rows.forEach(([label, value, font], i) => {
    const ry = 116 + i * 40
    text(label, L, ry + 2, 12, { color: C.ink500 })
    text(':', L + 132, ry + 2, 12, { color: C.ink500 })
    text(value || '—', L + 146, ry, 13.5, { font, maxWidthPx: CW - 146, minSizePx: 10 })
    hline(L + 146, ry + 26, CW - 146, C.ink300, 1, [1, 2])
  })

  // Nominal
  const by = 300
  rect(L, by, 270, 60, { fill: C.a50, stroke: C.a600, sw: 1.5 })
  rect(L, by, 8, 60, { fill: C.a600 })
  text('Rp', L + 24, by + 20, 14, { font: f.bold, color: C.a700 })
  text(formatInvoiceIDR(r.amount).replace(/^Rp\s*/, ''), L + 52, by + 15, 27, {
    font: f.mono,
    maxWidthPx: 270 - 64,
    minSizePx: 16
  })

  // Ringkasan proyek
  let sy = by + 76
  text(r.summaryTitle || 'RINGKASAN PROYEK', L, sy, 9.5, { font: f.bold, color: C.ink500 })
  sy += 18
  for (const row of r.summary?.rows || []) {
    if (row.strong) {
      sy += 7
      hline(L, sy - 4, 270, C.ink300, 1)
    }
    const font = row.strong ? f.bold : f.reg
    text(row.label, L, sy, 11.5, { font, color: row.strong ? C.ink900 : C.ink600, maxWidthPx: 150, minSizePx: 9 })
    text(formatInvoiceIDR(row.value), L + 270, sy, 11.5, { font: row.strong ? f.mono : f.monoReg, align: 'right' })
    sy += 19
  }

  // Cap miring
  {
    const color = hex(r.stamp?.color)
    const word = safe(f.bold, r.stamp?.text || '')
    const size = 24 * S
    const ls = 4 * S
    const chars = [...word]
    const textW = chars.reduce((sum, ch) => sum + f.bold.widthOfTextAtSize(ch, size) + ls, -ls)
    const w = Math.max(110 * S, textW + 40 * S)
    const h = 56 * S
    const cx = (418 + 75) * S
    const cy = y(358)
    const a = (12 * Math.PI) / 180
    const at = (dx, dy) => ({ x: cx + dx * Math.cos(a) - dy * Math.sin(a), y: cy + dx * Math.sin(a) + dy * Math.cos(a) })
    const outer = at(-w / 2, -h / 2)
    page.drawRectangle({ ...outer, width: w, height: h, rotate: degrees(12), borderColor: color, borderWidth: 3 * S, opacity: 0, borderOpacity: 0.85 })
    const inner = at(-w / 2 + 5 * S, -h / 2 + 5 * S)
    page.drawRectangle({ ...inner, width: w - 10 * S, height: h - 10 * S, rotate: degrees(12), borderColor: color, borderWidth: 1 * S, opacity: 0, borderOpacity: 0.85 })
    let dx = -textW / 2
    for (const ch of chars) {
      const p = at(dx, -size * 0.36)
      page.drawText(ch, { ...p, size, font: f.bold, color, rotate: degrees(12), opacity: 0.85 })
      dx += f.bold.widthOfTextAtSize(ch, size) + ls
    }
  }

  // Tanda tangan
  const sx = R - 100
  text(`${r.city || 'Denpasar'}, ${formatLongDate(r.issuedAt)}`, sx, by + 4, 12, { color: C.ink700, align: 'center' })
  text('Penerima,', sx, by + 22, 12, { color: C.ink700, align: 'center' })
  hline(R - 200, by + 132, 200, C.ink400, 1)
  text(r.signer || r.business?.name || 'OCN', sx, by + 138, 12.5, { font: f.bold, align: 'center', maxWidthPx: 200, minSizePx: 9 })

  // Kaki
  hline(L, 516, CW, C.ink100, 1)
  if (r.footer) text(r.footer, L, 526, 9.5, { color: C.ink400, maxWidthPx: CW, minSizePx: 7.5 })

  return doc.save()
}
