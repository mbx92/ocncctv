import { PDFDocument, StandardFonts } from 'pdf-lib'
import { docText } from './docModel.js'
import { hex } from './pdfText.js'
import { painter } from './pdfPainter.js'
import { REPORT_TABS, profitLossGroups } from './profitLoss.js'

// PDF Laporan (A4 tegak). Isinya sama dengan tab yang dibuka di halaman Laporan, dengan semua barisnya.
const PAGE_W = 595.28
const PAGE_H = 841.89
const L = 54
const R = 740
const W = R - L
const BOTTOM = 1040
const C = { ink: hex('#181D20'), soft: hex('#48545E'), muted: hex('#5D6973'), line: hex('#DDE2E6'), blue: hex('#0A6EBD'), green: hex('#1D9E6C'), red: hex('#C02A1F'), tint: hex('#EDF0F2') }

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

export function reportPeriodText(tab, dateFrom, dateTo) {
  if (tab === 'grafik' || tab === 'bulanan') return '12 bulan terakhir'
  if (dateFrom && dateTo) return dateFrom === dateTo ? day(dateFrom) : `${day(dateFrom)} sampai ${day(dateTo)}`
  if (dateFrom) return `Sejak ${day(dateFrom)}`
  return dateTo ? `Sampai ${day(dateTo)}` : 'Semua tanggal'
}

/** data: { tab, dateFrom, dateTo, printedAt, business, summary, products, expenses, monthly } */
export async function renderReportPdf(data) {
  const label = REPORT_TABS.find((t) => t.key === data.tab)?.label || REPORT_TABS[0].label
  const pdf = await PDFDocument.create()
  pdf.setTitle(`Laporan ${label.toLowerCase()}`)
  const f = { reg: await pdf.embedFont(StandardFonts.Helvetica), bold: await pdf.embedFont(StandardFonts.HelveticaBold) }
  let p
  let y
  const newPage = () => {
    const first = !p
    p = painter(pdf.addPage([PAGE_W, PAGE_H]), f)
    if (first) {
      p.mark(L, 50, 46, C.ink)
      p.text(data.business || 'OCN', L + 60, 56, 15, { font: f.bold, maxW: 280, minSize: 10 })
      p.text(`Dicetak ${day(data.printedAt)}`, L + 60, 77, 11.5, { color: C.muted })
      p.text(`Laporan ${label.toLowerCase()}`, R, 52, 24, { font: f.bold, align: 'right', maxW: 360, minSize: 16 })
      p.text(reportPeriodText(data.tab, data.dateFrom, data.dateTo), R, 83, 11.5, { color: C.muted, align: 'right' })
      p.rect(L, 118, W, 3, C.blue)
      y = 149
    } else {
      p.text(`Laporan ${label.toLowerCase()}, lanjutan`, L, 40, 13, { font: f.bold })
      p.rect(L, 64, W, 2, C.blue)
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
    const months = data.monthly || []
    if (data.tab === 'grafik') {
      chart(p, f, months, y)
      y += 300
    }
    table([
      { label: 'Bulan', x: L, w: 90, bold: true, value: (m) => month(m.month) },
      { label: 'Pendapatan', x: L + 218, w: 116, right: true, value: (m) => rp(m.netRevenue) },
      { label: 'Modal', x: L + 340, w: 116, right: true, value: (m) => rp(m.cogs) },
      { label: 'Operasional', x: L + 458, w: 112, right: true, value: (m) => rp(m.operatingExpenses) },
      { label: 'Margin', x: L + 542, w: 60, right: true, value: (m) => (m.netRevenue ? `${m.netProfitPercent}%` : '-'), color: (m) => loss(m.netProfit) },
      { label: 'Laba bersih', x: R, w: 130, right: true, bold: true, value: (m) => rp(m.netProfit), color: (m) => loss(m.netProfit) }
    ], [...months].reverse())
    const profit = months.reduce((a, m) => a + m.netProfit, 0)
    total('Pendapatan 12 bulan', months.reduce((a, m) => a + m.netRevenue, 0))
    total('Laba bersih 12 bulan', profit, loss(profit))
  } else {
    const received = s.netRevenue ? Math.round((s.received / s.netRevenue) * 100) : 0
    cards([
      { label: 'Pendapatan bersih', value: rp(s.netRevenue), note: `${s.orderCount || 0} transaksi` },
      { label: 'Sudah diterima', value: rp(s.received), note: `${received}% dari pendapatan` },
      { label: 'Laba bersih', value: rp(s.netProfit), note: `margin ${s.netProfitPercent || 0}%`, color: loss(s.netProfit) }
    ])
    for (const g of profitLossGroups(s, categories)) {
      need(g.rows.length > 6 ? 200 : g.rows.length * 23 + 60)
      for (const r of g.rows) {
        need(23)
        p.text(r.label, L, y, 13, { color: C.soft, maxW: 440 })
        p.text(r.value, R, y, 13, { align: 'right' })
        y += 23
      }
      y += 4
      p.text(g.label, L, y + 2, 13.5, { font: f.bold })
      if (g.note) p.text(g.note, L, y + 20, 11, { color: C.muted })
      p.text(rp(g.total), R, y, 17, { font: f.bold, color: loss(g.total), align: 'right' })
      y += g.note ? 44 : 30
      p.hline(L, y, W, C.line)
      y += 16
    }
    if (categories.length) {
      y += 12
      need(110)
      p.text('Kas keluar', L, y, 14, { font: f.bold })
      y += 26
      table([
        { label: 'Kategori', x: L, w: 330, value: (c) => c.name },
        { label: 'Di laba rugi', x: L + 520, w: 120, right: true, value: (c) => (c.operating ? 'Ya' : 'Tidak') },
        { label: 'Jumlah', x: R, w: 140, right: true, bold: true, value: (c) => rp(c.amount) }
      ], categories)
      total('Total kas keluar', data.expenses.total)
    }
  }

  const pages = pdf.getPages()
  pages.forEach((page, i) => {
    const q = painter(page, f)
    q.hline(L, 1062, W, C.line)
    q.text('Dibuat dari catatan di aplikasi OCN', L, 1072, 11, { color: C.muted })
    q.text(`Halaman ${i + 1} dari ${pages.length}`, R, 1072, 11, { color: C.muted, align: 'right' })
  })
  return pdf.save()
}

// Batang pendapatan (biru) dan laba bersih (hijau, merah bila rugi) per bulan.
function chart(p, f, months, top) {
  const values = months.flatMap((m) => [m.netRevenue, m.netProfit])
  const max = Math.max(1, ...values)
  const min = Math.min(0, ...values)
  const plotTop = top + 40
  const h = 190
  const at = (v) => plotTop + ((max - v) / (max - min)) * h
  p.rect(L, top + 2, 10, 10, C.blue)
  p.text('Pendapatan', L + 16, top, 11.5, { color: C.soft })
  p.rect(L + 98, top + 2, 10, 10, C.green)
  p.text('Laba bersih', L + 114, top, 11.5, { color: C.soft })
  p.text(`Tertinggi ${rp(max)}`, R, top, 11.5, { color: C.muted, align: 'right' })
  const slot = W / Math.max(months.length, 1)
  const bar = Math.min(18, slot * 0.32)
  const draw = (v, x, color) => {
    if (!v) return
    const a = at(Math.max(v, 0))
    p.rect(x, a, bar, Math.max(1.5, at(Math.min(v, 0)) - a), color)
  }
  months.forEach((m, i) => {
    const cx = L + slot * i + slot / 2
    draw(m.netRevenue, cx - bar - 1, C.blue)
    draw(m.netProfit, cx + 1, m.netProfit < 0 ? C.red : C.green)
    p.text(MONTHS[Number(m.month.slice(5, 7)) - 1], cx, plotTop + h + 12, 11, { color: C.muted, align: 'center' })
  })
  p.hline(L, at(0), W, C.muted)
}
