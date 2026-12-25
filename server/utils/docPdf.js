import { PDFDocument, StandardFonts, degrees, rgb } from 'pdf-lib'
import { logoPngBytes } from './logoPng.js'
import { fit, hex, safe } from './pdfText.js'

// PDF invoice & penawaran sesuai Penpot "11 · Dokumen · Invoice & Penawaran".
// Koordinat dalam piksel board Penpot (794 × 1123), diskalakan ke poin A4.
const PAGE_W = 595.28
const PAGE_H = 841.89
const S = PAGE_W / 794
const BOTTOM = 1046 // batas isi (kaki mulai 1068)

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
  white: rgb(1, 1, 1),
  stamp: hex('#B42318'),
  section: hex('#FAFBFC')
}
const BADGE = {
  paid: { fg: hex('#15803D'), bg: hex('#DCFCE7') },
  unpaid: { fg: hex('#B45309'), bg: hex('#FEF3C7') }
}

function wrap(font, text, size, maxWidth) {
  const out = []
  for (const para of String(text ?? '').split('\n')) {
    const words = para.split(/\s+/).filter(Boolean)
    let line = ''
    for (const word of words) {
      const next = line ? `${line} ${word}` : word
      if (!line || font.widthOfTextAtSize(next, size) <= maxWidth) line = next
      else {
        out.push(line)
        line = word
      }
    }
    if (line) out.push(line)
  }
  return out.length ? out : ['']
}

async function createDoc(doc) {
  const pdf = await PDFDocument.create()
  pdf.setTitle(`${doc.official?.title || doc.bandWord} ${doc.number}`)
  const f = {
    reg: await pdf.embedFont(StandardFonts.Helvetica),
    bold: await pdf.embedFont(StandardFonts.HelveticaBold),
    ital: await pdf.embedFont(StandardFonts.HelveticaOblique),
    mono: await pdf.embedFont(StandardFonts.CourierBold),
    monoReg: await pdf.embedFont(StandardFonts.Courier)
  }
  let logo = null
  const png = logoPngBytes()
  if (png) {
    try {
      logo = await pdf.embedPng(png)
    } catch {
      logo = null
    }
  }
  return { pdf, f, logo }
}

// Alat gambar untuk satu halaman (semua ukuran dalam piksel Penpot).
function painter(page, f) {
  const Y = (px) => PAGE_H - px * S
  const clean = (font, str) => safe(font, str)
  const width = (str, sizePx, font = f.reg) => font.widthOfTextAtSize(clean(font, str), sizePx * S) / S
  const text = (str, x, y, sizePx, o = {}) => {
    const font = o.font || f.reg
    let value = clean(font, str)
    let size = sizePx * S
    if (o.maxW) ({ text: value, size } = fit(font, value, size, o.maxW * S, (o.minSize || sizePx) * S))
    const ls = (o.ls || 0) * S
    const chars = ls ? [...value] : null
    const w = chars ? chars.reduce((sum, ch) => sum + font.widthOfTextAtSize(ch, size) + ls, -ls) : font.widthOfTextAtSize(value, size)
    let px = x * S
    if (o.align === 'right') px -= w
    if (o.align === 'center') px -= w / 2
    const py = Y(y) - size * 0.82
    const color = o.color || C.ink900
    if (!chars) page.drawText(value, { x: px, y: py, size, font, color })
    else
      for (const ch of chars) {
        page.drawText(ch, { x: px, y: py, size, font, color })
        px += font.widthOfTextAtSize(ch, size) + ls
      }
    return w / S
  }
  const rect = (x, y, w, h, o = {}) =>
    page.drawRectangle({
      x: x * S,
      y: Y(y + h),
      width: w * S,
      height: h * S,
      color: o.fill,
      borderColor: o.stroke,
      borderWidth: o.stroke ? (o.sw || 1) * S : 0
    })
  const hline = (x, y, w, color, sw = 1) =>
    page.drawLine({ start: { x: x * S, y: Y(y) }, end: { x: (x + w) * S, y: Y(y) }, thickness: sw * S, color })
  const paragraph = (str, x, y, sizePx, maxW, o = {}) => {
    const font = o.font || f.reg
    const lh = o.lh || sizePx * 1.45
    const rows = wrap(font, clean(font, str), sizePx * S, maxW * S)
    rows.forEach((row, i) => text(row, x, y + i * lh, sizePx, { ...o, font }))
    return rows.length * lh
  }
  const paragraphHeight = (str, sizePx, maxW, o = {}) => {
    const font = o.font || f.reg
    return wrap(font, clean(font, str), sizePx * S, maxW * S).length * (o.lh || sizePx * 1.45)
  }
  const stamp = (word, cx, cy) => {
    const color = C.stamp
    const size = 24 * S
    const ls = 4 * S
    const chars = [...clean(f.bold, word)]
    const textW = chars.reduce((sum, ch) => sum + f.bold.widthOfTextAtSize(ch, size) + ls, -ls)
    const w = Math.max(150 * S, textW + 40 * S)
    const h = 56 * S
    const ox = cx * S
    const oy = Y(cy)
    const a = (12 * Math.PI) / 180
    const at = (dx, dy) => ({ x: ox + dx * Math.cos(a) - dy * Math.sin(a), y: oy + dx * Math.sin(a) + dy * Math.cos(a) })
    page.drawRectangle({ ...at(-w / 2, -h / 2), width: w, height: h, rotate: degrees(12), borderColor: color, borderWidth: 3 * S, opacity: 0, borderOpacity: 0.8 })
    page.drawRectangle({ ...at(-w / 2 + 6 * S, -h / 2 + 6 * S), width: w - 12 * S, height: h - 12 * S, rotate: degrees(12), borderColor: color, borderWidth: 1 * S, opacity: 0, borderOpacity: 0.8 })
    let dx = -textW / 2
    for (const ch of chars) {
      page.drawText(ch, { ...at(dx, -size * 0.36), size, font: f.bold, color, rotate: degrees(12), opacity: 0.8 })
      dx += f.bold.widthOfTextAtSize(ch, size) + ls
    }
  }
  const label = (str, x, y, o = {}) => text(str, x, y, 9.5, { font: f.bold, color: C.ink500, ls: 1.2, ...o })
  return { page, Y, text, rect, hline, paragraph, paragraphHeight, width, stamp, label }
}

function pageNumbers(pdf, f, x, align) {
  const pages = pdf.getPages()
  if (pages.length < 2) return
  pages.forEach((page, i) => {
    const p = painter(page, f)
    p.text(`Halaman ${i + 1} / ${pages.length}`, x, 1078, 9.5, { color: C.ink400, align })
  })
}

// ===========================================================================
// Ringkas — pita kiri

function ringkasChrome(p, f, logo, doc) {
  p.rect(0, 0, 76, 1123, { fill: C.ink900 })
  p.rect(76, 0, 4, 1123, { fill: C.a500 })
  if (logo) p.page.drawImage(logo, { x: 18 * S, y: p.Y(64), width: 40 * S, height: 40 * S })
  const size = 26 * S
  const ls = 10 * S
  const chars = [...doc.bandWord]
  const total = chars.reduce((sum, ch) => sum + f.bold.widthOfTextAtSize(ch, size) + ls, -ls)
  let cy = p.Y(561) - total / 2
  for (const ch of chars) {
    p.page.drawText(ch, { x: 38 * S + size * 0.36, y: cy, size, font: f.bold, color: C.white, rotate: degrees(90) })
    cy += f.bold.widthOfTextAtSize(ch, size) + ls
  }
  p.text(doc.kindLabel, 38, 1083, 8.5, { font: f.bold, color: C.a100, align: 'center', ls: 1 })
  p.hline(112, 1068, 642, C.ink100, 1)
  footerLines(doc.footer).forEach((line, i) => p.text(line, 112, 1076 + i * 12.5, 9, { color: C.ink400, maxW: 520, minSize: 7.5 }))
}

// Kaki dari Pengaturan bisa multi-baris; ruang di bawah garis cukup untuk 3 baris.
export function footerLines(text, max = 3) {
  const rows = String(text ?? '')
    .split(/\r?\n/)
    .map((s) => s.trim())
    .filter(Boolean)
  return rows.length > max ? [...rows.slice(0, max - 1), rows.slice(max - 1).join(' · ')] : rows
}

function ringkasHead(p, f, doc, first) {
  if (!first) {
    p.text(doc.business.name, 112, 34, 13, { font: f.bold, maxW: 380 })
    p.text(`${doc.number} · lanjutan`, 754, 36, 11, { font: f.monoReg, color: C.ink500, align: 'right' })
    p.hline(112, 58, 642, C.ink900, 1.5)
    return 76
  }
  p.text(doc.business.name, 112, 34, 20, { font: f.bold, maxW: 380, minSize: 13 })
  const contact = [doc.business.address, doc.business.phone].filter(Boolean).join(' · ')
  if (contact) p.text(contact, 112, 62, 11, { color: C.ink500, maxW: 400, minSize: 8 })
  p.text('Nomor', 754, 30, 10, { color: C.ink500, align: 'right' })
  p.text(doc.number, 754, 45, 15, { font: f.mono, align: 'right' })
  p.text(doc.date, 754, 66, 11, { color: C.ink500, align: 'right' })
  p.hline(112, 92, 642, C.ink900, 2)
  p.hline(112, 96, 642, C.a500, 1)

  p.label(doc.to.label, 112, 120)
  p.paragraph(doc.to.name, 112, 138, 14, 270, { font: f.bold, lh: 18 })
  if (doc.project) {
    p.label(doc.project.label, 400, 120)
    p.paragraph(doc.project.value, 400, 138, 13, 170, { font: f.bold, lh: 17 })
  }
  if (doc.right) {
    p.label(doc.right.label, 754, 120, { align: 'right' })
    p.text(doc.right.value, 754, 138, 13, { font: f.bold, align: 'right' })
  }
  if (doc.badge) {
    const b = BADGE[doc.badge.tone] || BADGE.unpaid
    const w = p.width(doc.badge.text, 9.5, f.bold) + doc.badge.text.length * 1 + 22
    p.page.drawRectangle({ x: (754 - w) * S, y: p.Y(184), width: w * S, height: 22 * S, color: b.bg })
    p.text(doc.badge.text, 754 - w + 11, 168, 9.5, { font: f.bold, color: b.fg, ls: 1 })
  }
  return 212
}

function ringkasTableHead(p, f, y) {
  p.rect(112, y, 642, 30, { fill: C.a50 })
  p.hline(112, y + 30, 642, C.a600, 1.5)
  const o = { font: f.bold, color: C.a700, ls: 1 }
  p.text('NO', 124, y + 10, 9.5, o)
  p.text('ITEM', 156, y + 10, 9.5, o)
  p.text('QTY', 510, y + 10, 9.5, { ...o, align: 'right' })
  p.text('HARGA', 630, y + 10, 9.5, { ...o, align: 'right' })
  p.text('JUMLAH', 742, y + 10, 9.5, { ...o, align: 'right' })
  return y + 40
}

export async function renderRingkasPdf(doc) {
  const { pdf, f, logo } = await createDoc(doc)
  let p
  let y
  const newPage = (first = false) => {
    p = painter(pdf.addPage([PAGE_W, PAGE_H]), f)
    ringkasChrome(p, f, logo, doc)
    y = ringkasHead(p, f, doc, first)
  }
  newPage(true)
  y = ringkasTableHead(p, f, y)

  for (const section of doc.sections) {
    if (section.title) {
      if (y + 22 + 32 > BOTTOM) {
        newPage()
        y = ringkasTableHead(p, f, y)
      }
      p.text(section.title.toUpperCase(), 156, y + 4, 9, { font: f.bold, color: C.ink500, ls: 1.2 })
      y += 22
    }
    for (const item of section.items) {
      const nameRows = wrap(f.reg, safe(f.reg, item.name), 12.5 * S, 270 * S)
      const noteRows = item.note ? wrap(f.reg, safe(f.reg, item.note), 10 * S, 270 * S) : []
      const extra = (nameRows.length - 1) * 16 + noteRows.length * 14
      const h = 32 + extra
      if (y + h > BOTTOM) {
        newPage()
        y = ringkasTableHead(p, f, y)
      }
      p.text(String(item.no), 124, y + 8, 12, { color: C.ink500 })
      nameRows.forEach((row, i) => p.text(row, 156, y + 8 + i * 16, 12.5))
      noteRows.forEach((row, i) => p.text(row, 156, y + 8 + nameRows.length * 16 + i * 14, 10, { color: C.ink400 }))
      p.text(item.qtyLabel, 510, y + 8, 12, { color: C.ink600, align: 'right', maxW: 74, minSize: 9 })
      p.text(item.price, 630, y + 8, 12, { font: f.monoReg, color: C.ink600, align: 'right' })
      p.text(item.amount, 742, y + 8, 12, { font: f.monoReg, align: 'right' })
      p.hline(112, y + h, 642, C.ink100, 1)
      y += h
    }
    y += 6
  }
  if (!doc.rows.length) {
    p.text('Belum ada item.', 433, y + 8, 12, { color: C.ink400, align: 'center' })
    y += 32
  }
  p.hline(112, y, 642, C.ink900, 1)

  // Blok total (kanan) + terbilang & blok kiri
  const leftH =
    60 + (doc.left ? 20 + doc.left.lines.reduce((s, l) => s + p.paragraphHeight(l, 11.5, 330, { lh: 19 }), 0) : 0)
  const rightH = doc.totals.length * 22 + (doc.totals.length ? 16 : 0) + 70
  if (y + 18 + Math.max(leftH, rightH) > BOTTOM) {
    newPage()
    y = y + 8
  }
  let ry = y + 18
  doc.totals.forEach((row) => {
    p.text(row.label, 470, ry, 12, { color: C.ink600, maxW: 170, minSize: 9 })
    p.text(row.value, 754, ry, 12, { font: f.monoReg, align: 'right' })
    ry += 22
  })
  if (doc.totals.length) {
    p.hline(470, ry + 4, 284, C.ink300, 1)
    ry += 16
  }
  p.rect(470, ry, 284, 70, { fill: C.a50, stroke: C.a600, sw: 1.5 })
  p.rect(470, ry, 8, 70, { fill: C.a600 })
  p.label(doc.box.label, 494, ry + 10, { color: C.a700 })
  p.text('Rp', 494, ry + 38, 14, { font: f.bold, color: C.a700 })
  p.text(doc.box.amount, 742, ry + 30, 26, { font: f.mono, align: 'right', maxW: 210, minSize: 14 })
  const boxEnd = ry + 70

  let ly = y + 18
  p.label('TERBILANG', 112, ly)
  p.paragraph(doc.terbilang, 112, ly + 18, 13, 330, { font: f.ital, lh: 17 })
  ly += 18 + p.paragraphHeight(doc.terbilang, 13, 330, { font: f.ital, lh: 17 }) + 25
  if (doc.left) {
    p.label(doc.left.title, 112, ly)
    ly += 20
    for (const line of doc.left.lines) ly += p.paragraph(line, 112, ly, 11.5, 330, { color: C.ink600, lh: 19 })
  }

  // Catatan + tanda tangan (+ cap)
  const sign = doc.signInRingkas
  const noteH = doc.note ? 18 + p.paragraphHeight(doc.note, 11.5, 330, { lh: 16 }) : 0
  const blockH = Math.max(noteH, sign ? 152 : 0, doc.stamp ? 130 : 0)
  let sy = Math.max(boxEnd, ly) + 40
  if (blockH && sy + blockH > BOTTOM) {
    newPage()
    sy = y + 8
  }
  if (doc.note) {
    p.label('CATATAN', 112, sy)
    p.paragraph(doc.note, 112, sy + 18, 11.5, 330, { color: C.ink600, lh: 16 })
  }
  if (sign) {
    p.text(`${doc.sign.place}, ${doc.sign.date}`, 654, sy, 12, { color: C.ink700, align: 'center' })
    p.text(doc.sign.role, 654, sy + 18, 12, { color: C.ink700, align: 'center' })
    p.hline(554, sy + 128, 200, C.ink400, 1)
    p.text(doc.sign.name, 654, sy + 134, 12.5, { font: f.bold, align: 'center', maxW: 200, minSize: 9 })
  }
  if (doc.stamp) p.stamp(doc.stamp.text, 440, sy + 94)

  pageNumbers(pdf, f, 754, 'right')
  return pdf.save()
}

// ===========================================================================
// Resmi — kop surat

const L = 64
const R = 730
const W = R - L
const COL = {
  no: L + 10,
  uraian: L + 42,
  qtyR: L + 350,
  sat: L + 360,
  hargaR: L + 524,
  jumlahR: L + 656
}

function resmiChrome(p, f, doc) {
  p.rect(0, 0, 794, 6, { fill: C.ink900 })
  p.rect(0, 6, 794, 2, { fill: C.a500 })
  p.hline(L, 1068, W, C.ink100, 1)
  const foot = [doc.business.name, doc.business.address, doc.business.phone].filter(Boolean).join(' · ')
  p.text(foot, 397, 1078, 9.5, { color: C.ink400, align: 'center', maxW: 480, minSize: 7.5 })
}

function resmiHead(p, f, logo, doc, first) {
  if (!first) {
    p.text(doc.business.name, L, 30, 13, { font: f.bold, maxW: 380 })
    p.text(`${doc.number} · lanjutan`, R, 32, 11, { font: f.monoReg, color: C.ink500, align: 'right' })
    p.hline(L, 54, W, C.ink900, 1.5)
    return 72
  }
  p.rect(L, 36, 52, 52, { fill: C.ink900 })
  if (logo) p.page.drawImage(logo, { x: (L + 6) * S, y: p.Y(82), width: 40 * S, height: 40 * S })
  p.text(doc.business.name, L + 66, 40, 20, { font: f.bold, maxW: 330, minSize: 13 })
  let cy = 68
  for (const row of [doc.business.address, doc.business.phone].filter(Boolean)) {
    p.text(row, L + 66, cy, 11, { color: C.ink500, maxW: 330, minSize: 8 })
    cy += 15
  }
  let my = 36
  for (const m of doc.meta) {
    p.text(m.label, 470, my, 10.5, { color: C.ink500 })
    p.text(m.value, R, my, m.mono ? 11.5 : 11, { font: m.mono ? f.mono : f.bold, align: 'right', maxW: 190, minSize: 8 })
    my += 17
  }
  const rule = Math.max(112, cy + 8, my + 8)
  p.hline(L, rule, W, C.ink900, 2)
  p.hline(L, rule + 4, W, C.a500, 1)

  let y = rule + 28
  p.text(doc.official.title, 397, y, 20, { font: f.bold, align: 'center', ls: 3, maxW: W, minSize: 14 })
  p.rect(397 - 24, y + 32, 48, 3, { fill: C.a500 })
  y += 44
  if (doc.official.subtitle) {
    p.text(doc.official.subtitle, 397, y, 12.5, { color: C.ink600, align: 'center', maxW: W })
    y += 20
  }
  y += 18
  if (doc.kind !== 'package') {
    p.text('Kepada Yth.', L, y, 12, { color: C.ink600 })
    p.text(doc.to.name, L, y + 17, 14, { font: f.bold, maxW: W })
    p.text('di tempat', L, y + 37, 12, { color: C.ink600 })
    y += 70
  }
  p.text(doc.official.greeting, L, y, 12.5)
  y += 22
  y += p.paragraph(doc.official.intro, L, y, 12.5, W, { lh: 18 })
  return y + 14
}

function resmiTableHead(p, f, y) {
  p.rect(L, y, W, 30, { fill: C.a50, stroke: C.a600, sw: 1 })
  const o = { font: f.bold, color: C.a700, ls: 1 }
  p.text('NO', COL.no, y + 10, 9.5, o)
  p.text('URAIAN', COL.uraian, y + 10, 9.5, o)
  p.text('QTY', COL.qtyR, y + 10, 9.5, { ...o, align: 'right' })
  p.text('SAT.', COL.sat, y + 10, 9.5, o)
  p.text('HARGA', COL.hargaR, y + 10, 9.5, { ...o, align: 'right' })
  p.text('JUMLAH', COL.jumlahR, y + 10, 9.5, { ...o, align: 'right' })
  return y + 30
}

export async function renderResmiPdf(doc) {
  const { pdf, f, logo } = await createDoc(doc)
  let p
  let y
  const newPage = (first = false) => {
    p = painter(pdf.addPage([PAGE_W, PAGE_H]), f)
    resmiChrome(p, f, doc)
    y = resmiHead(p, f, logo, doc, first)
  }
  newPage(true)
  y = resmiTableHead(p, f, y)

  const sections = doc.kind === 'invoice' || doc.kind === 'notice' ? doc.sections : [{ title: null, items: doc.rows }]
  for (const section of sections) {
    if (section.title) {
      if (y + 22 + 32 > BOTTOM) {
        newPage()
        y = resmiTableHead(p, f, y)
      }
      p.rect(L, y, W, 22, { fill: C.section })
      p.text(section.title.toUpperCase(), COL.uraian, y + 6, 9, { font: f.bold, color: C.ink500, ls: 1.2 })
      p.hline(L, y + 22, W, C.ink100, 1)
      y += 22
    }
    for (const item of section.items) {
      const nameRows = wrap(f.reg, safe(f.reg, item.name), 12.5 * S, 240 * S)
      const noteRows = item.note ? wrap(f.reg, safe(f.reg, item.note), 10 * S, 240 * S) : []
      const h = 32 + (nameRows.length - 1) * 16 + noteRows.length * 14
      if (y + h > BOTTOM) {
        newPage()
        y = resmiTableHead(p, f, y)
      }
      p.text(String(item.no), COL.no, y + 9, 12, { color: C.ink500 })
      nameRows.forEach((row, i) => p.text(row, COL.uraian, y + 9 + i * 16, 12.5))
      noteRows.forEach((row, i) => p.text(row, COL.uraian, y + 9 + nameRows.length * 16 + i * 14, 10, { color: C.ink400 }))
      p.text(item.qty, COL.qtyR, y + 9, 12, { font: f.monoReg, align: 'right' })
      p.text(item.unit, COL.sat, y + 9, 12, { color: C.ink600, maxW: 50, minSize: 8 })
      p.text(item.price, COL.hargaR, y + 9, 12, { font: f.monoReg, color: C.ink600, align: 'right' })
      p.text(item.amount, COL.jumlahR, y + 9, 12, { font: f.monoReg, align: 'right' })
      p.hline(L, y + h, W, C.ink100, 1)
      y += h
    }
  }
  if (!doc.rows.length) {
    p.text('Belum ada item.', 397, y + 9, 12, { color: C.ink400, align: 'center' })
    y += 32
  }

  const totals = [...doc.totals, { ...doc.grand, strong: true }]
  if (y + totals.length * 30 + 50 > BOTTOM) {
    newPage()
    y = resmiTableHead(p, f, y)
  }
  for (const row of totals) {
    const h = row.strong ? 34 : 28
    if (row.strong) p.rect(L, y, W, h, { fill: C.a50 })
    p.text(row.label, L + 524, y + (row.strong ? 10 : 8), row.strong ? 12.5 : 12, {
      font: row.strong ? f.bold : f.reg,
      color: row.strong ? C.ink900 : C.ink600,
      align: 'right',
      maxW: 300,
      minSize: 9
    })
    p.text(row.value, COL.jumlahR, y + (row.strong ? 9 : 8), row.strong ? 14 : 12, {
      font: row.strong ? f.mono : f.monoReg,
      align: 'right'
    })
    y += h
  }
  p.hline(L, y, W, C.ink900, 1.5)
  y += 12
  y += p.paragraph(`Terbilang: ${doc.terbilang}`, L, y, 12.5, W, { font: f.ital, lh: 17 }) + 18

  const terms = doc.official.terms
  const termsH = terms.length ? 20 + terms.reduce((s, t) => s + p.paragraphHeight(t, 12, W - 16, { lh: 17 }) + 3, 0) : 0
  if (termsH && y + termsH > BOTTOM) {
    newPage()
    y += 8
  }
  if (terms.length) {
    p.label('KETERANGAN', L, y)
    y += 20
    for (const t of terms) {
      p.rect(L + 2, y + 5, 4, 4, { fill: C.a500 })
      y += p.paragraph(t, L + 16, y, 12, W - 16, { color: C.ink700, lh: 17 }) + 3
    }
    y += 12
  }
  if (doc.official.closing) {
    const h = p.paragraphHeight(doc.official.closing, 12.5, W, { lh: 18 })
    if (y + h > BOTTOM) {
      newPage()
      y += 8
    }
    y += p.paragraph(doc.official.closing, L, y, 12.5, W, { lh: 18 })
  }

  // Blok tanda tangan boleh turun sampai tepat di atas kaki (petunjuk berakhir di sy + 170).
  let sy = y + 26
  if (sy + 172 > 1062) {
    newPage()
    sy = y + 8
  }
  const cx = 605
  p.text(`${doc.sign.place}, ${doc.sign.date}`, cx, sy, 12, { color: C.ink700, align: 'center' })
  p.text(doc.sign.role, cx, sy + 18, 12, { color: C.ink700, align: 'center' })
  p.text(doc.sign.name, cx, sy + 118, 13, { font: f.bold, align: 'center', maxW: 250, minSize: 9 })
  p.hline(cx - 75, sy + 136, 150, C.ink900, 1)
  p.text(doc.sign.org, cx, sy + 140, 11, { color: C.ink600, align: 'center', maxW: 250, minSize: 8 })
  p.text(doc.sign.hint, cx, sy + 158, 10, { color: C.ink400, align: 'center' })
  if (doc.stamp) p.stamp(doc.stamp.text, 300, sy + 80)

  pageNumbers(pdf, f, R, 'right')
  return pdf.save()
}

export function renderDocPdf(doc, style) {
  return style === 'resmi' ? renderResmiPdf(doc) : renderRingkasPdf(doc)
}
