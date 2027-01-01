import { PDFDocument, StandardFonts } from 'pdf-lib'
import { docText } from './docModel.js'
import { hex } from './pdfText.js'
import { WHITE, painter } from './pdfPainter.js'
import { REPORT_TABS, profitLossLines, statementNumber } from './profitLoss.js'
import { reportSubtitle } from './reportHead.js'
import { chartMonths, chartTotals, lineChart, millions } from '../../utils/reportChart.js'
import { monthName } from '../../utils/period.js'

// PDF Laporan (A4 tegak). Isinya sama dengan tab yang dibuka di halaman Laporan, dengan semua barisnya.
const PAGE_W = 595.28
const PAGE_H = 841.89
const PAGE_PX = 794
const S = PAGE_W / PAGE_PX
const L = 54
const R = 740
const W = R - L
const BOTTOM = 1040
const C = { ink: hex('#171C20'), soft: hex('#4C5862'), muted: hex('#5C6873'), line: hex('#DDE2E6'), strong: hex('#C9D1D8'), blue: hex('#0870BF'), slate: hex('#3A434B'), green: hex('#0B8562'), red: hex('#CF2A1C'), tint: hex('#EDF0F2') }

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des']
const rp = (v) => {
  const n = Math.round(Number(v) || 0)
  return `${n < 0 ? '-' : ''}Rp ${Math.abs(n).toLocaleString('id-ID')}`
}
const day = (v) => {
  const [y, m, d] = String(v || '').slice(0, 10).split('-').map(Number)
  return d ? `${d} ${MONTHS[m - 1]} ${y}` : '-'
}
const month = (key) => `${MONTHS[Number(key.slice(5, 7)) - 1]} ${key.slice(0, 4)}`
const loss = (v) => (Number(v) < 0 ? C.red : C.ink)

/** data: { tab, dateFrom, dateTo, printedAt, business, summary, products, expenses, monthly, balance } */
export async function renderReportPdf(data) {
  const title = (REPORT_TABS.find((t) => t.key === data.tab) || REPORT_TABS[0]).title
  const pdf = await PDFDocument.create()
  pdf.setTitle(title)
  const f = { reg: await pdf.embedFont(StandardFonts.Helvetica), bold: await pdf.embedFont(StandardFonts.HelveticaBold) }
  let p
  let y
  const newPage = () => {
    const first = !p
    p = painter(pdf.addPage([PAGE_W, PAGE_H]), f)
    if (first) {
      const mid = PAGE_PX / 2
      p.mark(mid - 22, 44, 44, C.ink)
      p.text(title, mid, 100, 20, { font: f.bold, align: 'center', maxW: W, minSize: 14 })
      p.text(reportSubtitle(data), mid, 128, 12.5, { color: C.muted, align: 'center', maxW: W, minSize: 10 })
      p.hline(L, 160, W, C.line)
      y = 184
    } else {
      p.text(`${title}, lanjutan`, L, 40, 13, { font: f.bold })
      p.hline(L, 66, W, C.line)
      y = 88
    }
  }
  const need = (h) => {
    if (y + h <= BOTTOM) return false
    newPage()
    return true
  }

  // cols: [{ label, x, right, w, bold, value(row), color(row), note(row) }]
  const table = (cols, rows) => {
    const head = () => {
      for (const c of cols) p.text(c.label, c.x, y, 11.5, { color: C.muted, align: c.right ? 'right' : undefined })
      y += 21
      p.hline(L, y, W, C.line)
    }
    head()
    for (const row of rows) {
      const wraps = cols.map((c) => (c.right ? null : p.rows(c.value(row), 12.5, c.w, c.bold ? f.bold : f.reg)))
      const note = cols[0].note?.(row)
      const h = 20 + Math.max(1, ...wraps.map((w) => w?.length || 1)) * 16 + (note ? 15 : 0)
      if (need(h)) head()
      cols.forEach((c, i) => {
        const font = c.bold ? f.bold : f.reg
        const color = c.color?.(row) || C.ink
        if (c.right) return p.text(c.value(row), c.x, y + 11, 12.5, { font, color, align: 'right', maxW: c.w, minSize: 9 })
        wraps[i].forEach((line, n) => p.text(line, c.x, y + 11 + n * 16, 12.5, { font, color }))
      })
      if (note) p.text(note, L, y + h - 24, 11, { color: C.muted, maxW: cols[0].w, minSize: 9 })
      y += h
      p.hline(L, y, W, C.line)
    }
    y += 24
  }
  const total = (text, value, color = C.ink) => {
    need(34)
    p.text(text, L, y + 3, 13, { font: f.bold })
    p.text(rp(value), R, y, 17, { font: f.bold, color, align: 'right' })
    y += 36
  }
  const cards = (items) => {
    const w = (W - 12 * (items.length - 1)) / items.length
    need(92)
    items.forEach((c, i) => {
      const x = L + i * (w + 12)
      p.box(x, y, w, 76, C.tint, 12)
      p.text(c.label, x + 14, y + 14, 11, { color: C.muted, maxW: w - 28, minSize: 8 })
      p.text(c.value, x + 14, y + 31, 16, { font: f.bold, color: c.color || C.ink, maxW: w - 28, minSize: 10 })
      if (c.note) p.text(c.note, x + 14, y + 54, 10.5, { color: C.muted, maxW: w - 28, minSize: 8 })
    })
    y += 98
  }
  /** Baris laba rugi atau neraca di kolom x sampai right; mengembalikan letak berikutnya. */
  const statement = (lines, x, right, top, { room } = {}) => {
    let at = top
    lines.forEach((l, i) => {
      if (room && room(at, l)) at = y
      if (l.type === 'head') {
        if (i) at += 18
        p.text(l.label, x, at + 4, 11.5, { font: f.bold, color: C.muted })
        at += 24
        return
      }
      const main = l.type !== 'row'
      const size = l.type === 'grand' ? 16 : 12.5
      const h = l.type === 'grand' ? 42 : 28
      const font = main || l.strong ? f.bold : f.reg
      const indent = main ? 0 : l.level * 18
      if (main) p.hline(x, at, right - x, C.strong, 1.5)
      const number = statementNumber(l.value)
      const mid = at + (h - size) / 2
      p.text(number, right, mid, size, { font, align: 'right', color: l.value < 0 ? C.red : l.tone ? C.green : C.ink })
      p.text(l.label, x + indent, mid, size, { font, maxW: right - x - indent - p.width(number, size, font) - 12, minSize: 9 })
      at += h
      const next = lines[i + 1]
      if (!main && next?.type === 'row') p.hline(x, at, right - x, C.line)
    })
    return at
  }
  const empty = (text) => {
    p.text(text, (L + R) / 2, y + 24, 13, { color: C.muted, align: 'center' })
    y += 60
  }

  newPage()
  const s = data.summary || {}
  const categories = data.expenses?.categories || []

  if (data.tab === 'proyek') {
    const rows = data.products || []
    if (!rows.length) empty('Tidak ada penjualan pada tanggal ini.')
    else {
      table([
        { label: 'Proyek', x: L, w: 250, bold: true, value: (r) => docText(r.productName), note: (r) => r.customerName },
        { label: 'Pendapatan', x: L + 368, w: 105, right: true, value: (r) => rp(r.netRevenue) },
        { label: 'Modal', x: L + 482, w: 105, right: true, value: (r) => rp(r.totalHpp) },
        { label: 'Margin', x: L + 556, w: 60, right: true, value: (r) => `${r.netMarginPercent}%`, color: (r) => loss(r.netMargin) },
        { label: 'Laba', x: R, w: 116, right: true, bold: true, value: (r) => rp(r.netMargin), color: (r) => loss(r.netMargin) }
      ], rows)
      const revenue = rows.reduce((a, r) => a + r.netRevenue, 0)
      total('Pendapatan', revenue)
      const profit = rows.reduce((a, r) => a + r.netMargin, 0)
      total('Laba sebelum biaya operasional', profit, loss(profit))
      if ((s.netRevenue || 0) > revenue) {
        y += p.paragraph(`Termin Proyek Sistem, langganan, dan hasil investasi ${rp(s.netRevenue - revenue)} tidak masuk daftar ini.`, L, y, 11.5, W, { color: C.muted, lh: 16 })
      }
    }
  } else if (data.tab === 'pengeluaran') {
    const rows = data.expenses?.entries || []
    if (!rows.length) empty('Tidak ada pengeluaran pada tanggal ini.')
    else {
      table([
        { label: 'Kategori', x: L, w: 330, bold: true, value: (c) => c.name },
        { label: 'Catatan', x: L + 420, w: 80, right: true, value: (c) => String(c.count) },
        { label: 'Bagian', x: L + 520, w: 80, right: true, value: (c) => `${c.percent}%` },
        { label: 'Jumlah', x: R, w: 140, right: true, bold: true, value: (c) => rp(c.amount) }
      ], categories)
      total('Total pengeluaran', data.expenses.total)
      y += 10
      need(80)
      table([
        { label: 'Pengeluaran', x: L, w: 290, bold: true, value: (e) => docText(e.description) || '-' },
        { label: 'Tanggal', x: L + 308, w: 100, value: (e) => day(e.date) },
        { label: 'Kategori', x: L + 412, w: 140, value: (e) => e.categoryName || '-' },
        { label: 'Jumlah', x: R, w: 120, right: true, value: (e) => rp(e.amount) }
      ], rows)
    }
  } else if (data.tab === 'grafik' || data.tab === 'bulanan') {
    const months = data.tab === 'grafik' ? chartMonths(data.monthly, data.printedAt) : (data.monthly || []).slice(-12)
    if (data.tab === 'grafik' && months.length) {
      // Grafik mengalah supaya kartu dan tabelnya tetap di halaman yang sama.
      const height = Math.min(262, BOTTOM - y - 98 - 98 - 22 - 36 * months.length)
      chart(p, f, months, y, height)
      y += height + 98
      const t = chartTotals(months)
      cards([
        { label: 'Rata-rata pendapatan', value: rp(t.average), note: `per bulan, ${months.length} bulan` },
        { label: 'Bulan terbaik', value: t.best ? monthName(t.best.month) : '-', note: t.best ? rp(t.best.netRevenue) : '' },
        { label: 'Laba bersih', value: rp(t.profit), note: `margin ${t.margin}%`, color: loss(t.profit) }
      ])
    }
    if (!months.length) empty('Grafik muncul setelah bulan pertama selesai.')
    else table([
      { label: 'Bulan', x: L, w: 90, bold: true, value: (m) => month(m.month) },
      { label: 'Pendapatan', x: L + 218, w: 116, right: true, value: (m) => rp(m.netRevenue) },
      { label: 'Modal', x: L + 340, w: 116, right: true, value: (m) => rp(m.cogs) },
      { label: 'Operasional', x: L + 458, w: 112, right: true, value: (m) => rp(m.operatingExpenses) },
      { label: 'Margin', x: L + 542, w: 60, right: true, value: (m) => (m.netRevenue ? `${m.netProfitPercent}%` : '-'), color: (m) => loss(m.netProfit) },
      { label: 'Laba bersih', x: R, w: 130, right: true, bold: true, value: (m) => rp(m.netProfit), color: (m) => loss(m.netProfit) }
    ], [...months].reverse())
    const profit = months.reduce((a, m) => a + m.netProfit, 0)
    if (data.tab === 'bulanan' && months.length) {
      total('Pendapatan 12 bulan', months.reduce((a, m) => a + m.netRevenue, 0))
      total('Laba bersih 12 bulan', profit, loss(profit))
    }
  } else if (data.tab === 'neraca') {
    const b = data.balance || { assets: [], claims: [], notes: [] }
    const half = (W - 40) / 2
    const ends = [statement(b.assets, L, L + half, y), statement(b.claims, R - half, R, y)]
    y = Math.max(...ends) + 24
    for (const note of b.notes) y += p.paragraph(note, L, y, 11, W, { color: C.muted, lh: 16 })
  } else {
    y = statement(profitLossLines(s, categories), L, R, y, {
      room: (at, line) => {
        y = at
        // Judul bagian tidak ditinggal sendirian di kaki halaman.
        return need(line.type === 'head' ? 90 : 44)
      }
    })
  }

  const pages = pdf.getPages()
  pages.forEach((page, i) => {
    const q = painter(page, f)
    q.hline(L, 1062, W, C.line)
    q.text(`${data.business && data.business !== 'OCN' ? `${data.business}, d` : 'D'}icetak ${day(data.printedAt)} dari aplikasi OCN`, L, 1072, 11, { color: C.muted })
    q.text(`Halaman ${i + 1} dari ${pages.length}`, R, 1072, 11, { color: C.muted, align: 'right' })
  })
  return pdf.save()
}

// Garis pendapatan (biru) dan laba bersih (putus-putus) per bulan; lingkaran berisi panah naik atau turun.
function chart(p, f, months, top, height) {
  const r = 9
  const box = { left: L + 48, right: R - 92, top: top + 44, bottom: top + 44 + height }
  const g = lineChart(months, { box, r, labelGap: 32 })
  const line = (x1, y1, x2, y2, color, w, o = {}) =>
    p.page.drawLine({ start: { x: x1 * S, y: p.Y(y1) }, end: { x: x2 * S, y: p.Y(y2) }, thickness: w * S, color, ...o })
  const point = ({ x, y, trend }, color) => {
    p.page.drawCircle({ x: x * S, y: p.Y(y), size: r * S, color: WHITE, borderColor: color, borderWidth: 2 * S })
    if (trend === 'same') return line(x - 3.5, y, x + 3.5, y, C.muted, 1.8)
    if (!trend) return
    const d = trend === 'up' ? -1 : 1
    const c = trend === 'up' ? C.green : C.red
    line(x, y - 4.5 * d, x, y + 4.5 * d, c, 1.8)
    line(x - 3.4, y + 1.1 * d, x, y + 4.5 * d, c, 1.8)
    line(x + 3.4, y + 1.1 * d, x, y + 4.5 * d, c, 1.8)
  }
  const dash = { dashArray: [5 * S, 5 * S] }

  let x = L
  const legend = (text, draw, w) => {
    draw(x)
    p.text(text, x + w + 7, top, 11.5, { color: C.soft })
    x += w + 7 + p.width(text, 11.5) + 20
  }
  legend('Pendapatan', (at) => line(at, top + 6, at + 22, top + 6, C.blue, 2.2), 22)
  legend('Laba bersih', (at) => line(at, top + 6, at + 22, top + 6, C.slate, 2.2, dash), 22)
  legend('Naik dari bulan sebelumnya', (at) => point({ x: at + r, y: top + 6, trend: 'up' }, C.muted), r * 2)
  legend('Turun dari bulan sebelumnya', (at) => point({ x: at + r, y: top + 6, trend: 'down' }, C.muted), r * 2)
  p.text('juta rupiah', R, top, 11.5, { color: C.muted, align: 'right' })

  for (const t of g.ticks) {
    line(box.left - 10, t.y, box.right + 10, t.y, t.value ? C.tint : C.strong, 1)
    p.text(t.label, box.left - 20, t.y - 5, 11, { color: C.muted, align: 'right' })
  }
  const draw = (points, color, o) => points.slice(1).forEach((b, i) => line(points[i].x, points[i].y, b.x, b.y, color, 2.2, o))
  draw(g.profit, C.slate, dash)
  draw(g.revenue, C.blue)
  g.profit.forEach((pt) => point(pt, C.slate))
  g.revenue.forEach((pt) => point(pt, C.blue))
  months.forEach((m, i) => p.text(MONTHS[Number(m.month.slice(5, 7)) - 1], g.centers[i], box.bottom + 14, 11, { color: C.muted, align: 'center' }))
  const last = months.at(-1)
  const end = (value, label, y) => {
    p.text(millions(value), box.right + 24, y - 13, 12.5, { font: f.bold })
    p.text(label, box.right + 24, y + 3, 11, { color: C.muted })
  }
  end(last.netRevenue, 'Pendapatan', g.ends.revenue)
  end(last.netProfit, 'Laba bersih', g.ends.profit)
}
