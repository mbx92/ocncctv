import { rgb } from 'pdf-lib'
import { OCN_MARK } from './ocnMark.js'
import { fit, hex, safe } from './pdfText.js'

// Semua dokumen PDF digambar dengan lebar lembar 794 piksel, sama dengan lembar di layar.
const S = 595.28 / 794
const INK = hex('#181D20')
const PILL = {
  paid: { fg: hex('#0B6B46'), bg: hex('#D5F2E4') },
  unpaid: { fg: hex('#855000'), bg: hex('#FDEBC5') },
  void: { fg: hex('#48545E'), bg: hex('#E4E9EC') }
}
export const WHITE = rgb(1, 1, 1)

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

const rounded = (w, h, r) =>
  `M${r} 0H${w - r}A${r} ${r} 0 0 1 ${w} ${r}V${h - r}A${r} ${r} 0 0 1 ${w - r} ${h}H${r}A${r} ${r} 0 0 1 0 ${h - r}V${r}A${r} ${r} 0 0 1 ${r} 0Z`

/** Alat gambar untuk satu halaman; semua ukuran dalam piksel lembar (lebar 794). */
export function painter(page, f) {
  const H = page.getHeight()
  const Y = (px) => H - px * S
  const clean = (font, str) => safe(font, str)
  const width = (str, sizePx, font = f.reg) => font.widthOfTextAtSize(clean(font, str), sizePx * S) / S
  const text = (str, x, y, sizePx, o = {}) => {
    const font = o.font || f.reg
    let value = clean(font, str)
    let size = sizePx * S
    if (o.maxW) ({ text: value, size } = fit(font, value, size, o.maxW * S, (o.minSize || sizePx) * S))
    const w = font.widthOfTextAtSize(value, size)
    let px = x * S
    if (o.align === 'right') px -= w
    if (o.align === 'center') px -= w / 2
    page.drawText(value, { x: px, y: Y(y) - size * 0.82, size, font, color: o.color || INK })
    return w / S
  }
  const rect = (x, y, w, h, fill) => page.drawRectangle({ x: x * S, y: Y(y + h), width: w * S, height: h * S, color: fill })
  const box = (x, y, w, h, fill, r = 8) => page.drawSvgPath(rounded(w, h, r), { x: x * S, y: Y(y), scale: S, color: fill })
  const mark = (x, y, size, color) => page.drawSvgPath(OCN_MARK, { x: x * S, y: Y(y), scale: (size / 48) * S, color })
  const hline = (x, y, w, color, sw = 1) =>
    page.drawLine({ start: { x: x * S, y: Y(y) }, end: { x: (x + w) * S, y: Y(y) }, thickness: sw * S, color })
  const rows = (str, sizePx, maxW, font = f.reg) => wrap(font, String(str ?? '').split('\n').map((l) => clean(font, l)).join('\n'), sizePx * S, maxW * S)
  const paragraph = (str, x, y, sizePx, maxW, o = {}) => {
    const lh = o.lh || sizePx * 1.45
    const out = rows(str, sizePx, maxW, o.font)
    out.forEach((row, i) => text(row, x, y + i * lh, sizePx, o))
    return out.length * lh
  }
  const paragraphHeight = (str, sizePx, maxW, o = {}) => rows(str, sizePx, maxW, o.font).length * (o.lh || sizePx * 1.45)
  /** Label berlatar warna; mengembalikan lebarnya. */
  const pill = (str, right, y, tone) => {
    const c = PILL[tone] || PILL.unpaid
    const w = width(str, 11.5) + 18
    box(right - w, y, w, 22, c.bg, 7)
    text(str, right - w + 9, y + 6, 11.5, { color: c.fg })
    return w
  }
  return { page, Y, text, rect, box, mark, hline, rows, paragraph, paragraphHeight, width, pill }
}
