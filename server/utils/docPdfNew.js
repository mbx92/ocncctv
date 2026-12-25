import { PDFDocument, StandardFonts, degrees } from 'pdf-lib'
import { docCase, docMoney, docText } from './docModel.js'
import { painter } from './pdfPainter.js'
import { hex, safe } from './pdfText.js'

// PDF invoice & penawaran; susunannya sama dengan components/DocSheetNew.vue.
// Koordinat dalam piksel lembar (794 × 1123), diskalakan ke poin A4.
const PAGE_W = 595.28
const PAGE_H = 841.89
const S = PAGE_W / 794
const BOTTOM = 1040 // batas isi (kaki mulai 1062)
const L = 54
const R = 740
const W = R - L

const C = {
  ink: hex('#181D20'),
  soft: hex('#48545E'),
  muted: hex('#5D6973'),
  line: hex('#DDE2E6'),
  blue: hex('#0A6EBD'),
  red: hex('#C02A1F')
}
async function createDoc(title) {
  const pdf = await PDFDocument.create()
  pdf.setTitle(title)
  const f = { reg: await pdf.embedFont(StandardFonts.Helvetica), bold: await pdf.embedFont(StandardFonts.HelveticaBold) }
  return { pdf, f }
}

// Kaki dari Pengaturan bisa multi-baris; ruang di bawah garis cukup untuk 3 baris.
export function footerLines(text, max = 3) {
  const rows = String(text ?? '')
    .split(/\r?\n/)
    .map((s) => s.trim())
    .filter(Boolean)
  return rows.length > max ? [...rows.slice(0, max - 1), rows.slice(max - 1).join(', ')] : rows
}

// ===========================================================================

function head(p, f, doc, resmi) {
  const contact = [doc.business.address, doc.business.phone].filter(Boolean).join(', ')
  p.mark(L, 50, 46, C.ink)
  p.text(doc.business.name, L + 60, contact ? 56 : 66, 15, { font: f.bold, maxW: 330, minSize: 11 })
  if (contact) p.paragraph(contact, L + 60, 77, 11.5, 330, { color: C.muted, lh: 15 })
  let y = 100
  if (resmi) {
    let my = 54
    for (const m of doc.meta) {
      const w = p.text(docText(m.value), R, my, 11.5, { font: f.bold, align: 'right', maxW: 190, minSize: 8.5 })
      p.text(docCase(m.label), R - w - 8, my, 11.5, { color: C.muted, align: 'right' })
      my += 17
    }
    y = Math.max(y, my + 4)
  } else {
    p.text(docCase(doc.bandWord), R, 50, 30, { font: f.bold, align: 'right', maxW: 300, minSize: 20 })
    p.text(doc.number, R, 85, 11.5, { color: C.muted, align: 'right' })
  }
  if (contact) y = Math.max(y, 77 + p.paragraphHeight(contact, 11.5, 330, { lh: 15 }))
  p.rect(L, y + 18, W, 3, C.blue)
  return y + 21
}

function headNext(p, f, doc) {
  p.text(doc.business.name, L, 40, 13, { font: f.bold, maxW: 380 })
  p.text(`${doc.number}, lanjutan`, R, 41, 11.5, { color: C.muted, align: 'right' })
  p.rect(L, 64, W, 2, C.blue)
  return 88
}

function infoBlock(p, f, doc, y) {
  y += 28
  p.text(docCase(doc.to.label), L, y, 11.5, { color: C.muted })
  p.text('Tanggal', R, y, 11.5, { color: C.muted, align: 'right' })
  let ly = y + 17
  ly += p.paragraph(doc.to.name, L, ly, 14.5, 400, { font: f.bold, lh: 19 }) + 2
  if (doc.project) ly += p.paragraph(doc.project.value, L, ly, 13, 400, { color: C.soft, lh: 18 })
  let ry = y + 17
  p.text(doc.dateLong, R, ry, 14.5, { font: f.bold, align: 'right' })
  ry += 21
  if (doc.right) {
    p.text(`${docCase(doc.right.label)} ${doc.right.value}`, R, ry, 13, { color: C.soft, align: 'right' })
    ry += 20
  }
  if (doc.badge) {
    p.pill(docCase(doc.badge.text), R, ry + 2, doc.badge.tone)
    ry += 28
  }
  return Math.max(ly, ry) + 22
}

function letterBlock(p, f, doc, y) {
  y += 28
  p.text(docCase(doc.official.title), L, y, 22, { font: f.bold, maxW: W, minSize: 15 })
  y += 30
  if (doc.official.subtitle) y += p.paragraph(doc.official.subtitle, L, y, 13, W, { color: C.soft, lh: 18 })
  y += 14
  if (doc.kind !== 'package') {
    p.text('Kepada Yth.', L, y, 13, { color: C.soft })
    p.text(doc.to.name, L, y + 18, 14, { font: f.bold, maxW: W })
    p.text('di tempat', L, y + 38, 13, { color: C.soft })
    y += 68
  }
  p.text(doc.official.greeting, L, y, 13)
  y += 22
  return y + p.paragraph(doc.official.intro, L, y, 13, W, { lh: 18 }) + 18
}

const COL = { qty: L + 392, priceR: R - 132 }

function tableHead(p, y, columns) {
  if (!columns) return y
  p.text('Uraian', L, y, 11.5, { color: C.muted })
  p.text('Jumlah', COL.qty, y, 11.5, { color: C.muted })
  p.text('Harga', COL.priceR, y, 11.5, { color: C.muted, align: 'right' })
  p.text('Total', R, y, 11.5, { color: C.muted, align: 'right' })
  p.hline(L, y + 21, W, C.line)
  return y + 22
}

export async function renderDocPdf(doc, style) {
  const resmi = style === 'resmi'
  const columns = resmi || doc.kind !== 'invoice' || doc.rows.length > 12
  const { pdf, f } = await createDoc(`${docCase(resmi ? doc.official.title : doc.bandWord)} ${doc.number}`)
  const foot = resmi ? [[doc.business.name, doc.business.address, doc.business.phone].filter(Boolean).join(', ')] : footerLines(docText(doc.footer))
  let p
  let y
  const newPage = () => {
    const first = !p
    p = painter(pdf.addPage([PAGE_W, PAGE_H]), f)
    if (foot.length) p.hline(L, 1062, W, C.line)
    foot.forEach((line, i) => p.text(line, L, 1072 + i * 14, 11, { color: C.muted, maxW: W - 110, minSize: 8 }))
    if (first) y = resmi ? letterBlock(p, f, doc, head(p, f, doc, true)) : infoBlock(p, f, doc, head(p, f, doc, false))
    else y = headNext(p, f, doc)
  }
  /** Pindah halaman bila blok setinggi h tidak muat; true bila pindah. */
  const need = (h) => {
    if (y + h <= BOTTOM) return false
    newPage()
    return true
  }
  newPage()
  y = tableHead(p, y, columns)

  const nameW = columns ? 372 : 500
  const sections = resmi && doc.kind !== 'invoice' && doc.kind !== 'notice' ? [{ title: null, items: doc.rows }] : doc.sections
  for (const section of sections) {
    if (section.title) {
      if (need(80)) y = tableHead(p, y, columns)
      p.text(docText(section.title), L, y + 16, 11.5, { color: C.muted, maxW: W })
      y += 36
    }
    for (const item of section.items) {
      const names = p.rows(docText(item.name), 13, nameW)
      const notes = item.note ? p.rows(docText(item.note), 11.5, nameW) : []
      const each = columns ? 0 : 1
      const h = 22 + names.length * 17 + (notes.length + each) * 16
      if (need(h)) y = tableHead(p, y, columns)
      let ty = y + 12
      names.forEach((row) => { p.text(row, L, ty, 13, { font: f.bold }); ty += 17 })
      notes.forEach((row) => { p.text(row, L, ty, 11.5, { color: C.muted }); ty += 16 })
      if (each) p.text(`${item.qtyLabel} × ${docMoney(item.price)}`, L, ty, 11.5, { color: C.muted })
      const my = y + h / 2 - 6
      if (columns) {
        p.text(item.qtyLabel, COL.qty, my, 13, { maxW: 74, minSize: 9 })
        p.text(docMoney(item.price), COL.priceR, my, 13, { align: 'right', maxW: 112, minSize: 9 })
      }
      p.text(docMoney(item.amount), R, my, 13, { font: f.bold, align: 'right' })
      y += h
      p.hline(L, y, W, C.line)
    }
  }
  if (!doc.rows.length) {
    p.text('Belum ada item.', 397, y + 14, 13, { color: C.muted, align: 'center' })
    y += 40
  }

  // Total dan terbilang
  need(22 + doc.totals.length * 25 + 32 + 20 + p.paragraphHeight(`Terbilang: ${doc.terbilang}`, 13, W, { lh: 18 }))
  y += 22
  for (const row of doc.totals) {
    p.text(docText(row.label), R - 330, y, 13, { color: C.soft, maxW: 200, minSize: 9 })
    p.text(docMoney(row.value), R, y, 13, { align: 'right' })
    y += 25
  }
  p.text(doc.grand.label, R - 330, y + 4, 13, { color: C.soft, maxW: 180, minSize: 9 })
  p.text(docMoney(doc.grand.value), R, y, 19, { font: f.bold, align: 'right', maxW: 220, minSize: 13 })
  y += 46
  y += p.paragraph(`Terbilang: ${doc.terbilang}`, L, y, 13, W, { color: C.soft, lh: 18 })

  // Keterangan (kiri) dan tanda tangan (kanan). Keterangan panjang boleh menyeberang halaman.
  const noteW = W - 270
  const blocks = []
  const add = (title, lines) => {
    const list = (lines || []).filter(Boolean)
    if (!list.length) return
    if (blocks.length) blocks.push({ gap: 12 })
    if (title) blocks.push({ row: title, bold: true })
    for (const line of list) for (const row of p.rows(docText(line), 11.5, noteW)) blocks.push({ row })
  }
  if (resmi) {
    add('Keterangan', doc.official.terms)
    add(null, [doc.official.closing])
  } else {
    add(docCase(doc.left?.title), doc.left?.lines)
    add('Catatan', [doc.note])
  }
  y += 34
  const signH = resmi ? 168 : 116
  need(signH)
  let sy = y
  const cx = R - 105
  const sign = [
    [`${doc.sign.place}, ${doc.sign.date}`, 11.5, C.soft],
    ...(resmi || doc.signInRingkas ? [[doc.sign.role, 11.5, C.soft]] : [])
  ]
  for (const [str, size, color] of sign) {
    p.text(str, cx, sy, size, { color, align: 'center', maxW: 210, minSize: 9 })
    sy += 17
  }
  if (resmi && doc.stamp) stamp(p, f, docCase(doc.stamp.text), cx, sy + 32)
  sy += 66
  p.text(doc.sign.name, cx, sy, 13, { font: f.bold, align: 'center', maxW: 210, minSize: 9 })
  if (resmi) {
    sy += 18
    if (doc.sign.org !== doc.sign.name) {
      p.text(doc.sign.org, cx, sy, 11.5, { color: C.soft, align: 'center', maxW: 210, minSize: 8.5 })
      sy += 16
    }
    p.text(doc.sign.hint, cx, sy, 11, { color: C.muted, align: 'center', maxW: 210, minSize: 8.5 })
  }
  for (const b of blocks) {
    if (b.gap) {
      y += b.gap
      continue
    }
    need(16)
    p.text(b.row, L, y, 11.5, { font: b.bold ? f.bold : f.reg, color: b.bold ? C.ink : C.soft })
    y += 17
  }

  const pages = pdf.getPages()
  if (pages.length > 1) pages.forEach((page, i) => painter(page, f).text(`Halaman ${i + 1} dari ${pages.length}`, R, 1072, 11, { color: C.muted, align: 'right' }))
  return pdf.save()
}

function stamp(p, f, word, cx, cy) {
  const size = 16 * S
  const value = safe(f.bold, word)
  const tw = f.bold.widthOfTextAtSize(value, size)
  const w = tw + 28 * S
  const h = 28 * S
  const a = (8 * Math.PI) / 180
  const at = (dx, dy) => ({ x: cx * S + dx * Math.cos(a) - dy * Math.sin(a), y: p.Y(cy) + dx * Math.sin(a) + dy * Math.cos(a) })
  p.page.drawRectangle({ ...at(-w / 2, -h / 2), width: w, height: h, rotate: degrees(8), borderColor: C.red, borderWidth: 2 * S, opacity: 0 })
  p.page.drawText(value, { ...at(-tw / 2, -size * 0.36), size, font: f.bold, color: C.red, rotate: degrees(8) })
}
