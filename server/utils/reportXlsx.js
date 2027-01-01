import { chartMonths } from '../../utils/reportChart.js'
import { longDate, monthName } from '../../utils/period.js'
import { docText } from './docModel.js'
import { OCN_MARK_PNG } from './ocnMarkPng.js'
import { REPORT_TABS, profitLossLines } from './profitLoss.js'
import { reportSubtitle } from './reportHead.js'
import { writeXlsx } from './xlsx.js'

// Excel Laporan: susunannya sama dengan halaman dan PDF-nya, angkanya angka asli supaya bisa dihitung lagi.

const MUTED = '5C6873'

/** Dua sel (label, angka) untuk satu baris laba rugi atau neraca. */
function statementCells(line) {
  if (!line) return [null, null]
  if (line.type === 'head') return [{ v: line.label, s: { bold: true, color: MUTED } }, null]
  const bold = line.type !== 'row' || line.strong
  const size = line.type === 'grand' ? 13 : 11
  const edge = line.type === 'row' ? { bottom: 'thin' } : { top: 'medium' }
  const color = line.tone ? (line.value < 0 ? 'CF2A1C' : '0B8562') : undefined
  return [
    { v: line.label, s: { bold, size, indent: line.type === 'row' ? line.level : 0, ...edge } },
    { v: line.value, s: { bold, size, num: 'number', color, ...edge } }
  ]
}

/** Sisipkan baris kosong sebelum tiap bagian baru. */
const spaced = (lines) => lines.flatMap((l, i) => (l.type === 'head' && i ? [null, l] : [l]))

function tableRows(cols, rows) {
  const align = (c) => (c.num ? 'right' : undefined)
  return [
    { cells: cols.map((c) => ({ v: c.label, s: { bold: true, color: MUTED, align: align(c), bottom: 'medium' } })) },
    ...rows.map((r) => ({ cells: cols.map((c) => ({ v: c.value(r), s: { num: c.num, align: align(c), bottom: 'thin', wrap: !c.num } })) }))
  ]
}
const totalRow = (cols, label, values) => ({
  cells: cols.map((c, i) => ({ v: i ? values[c.key] : label, s: { bold: true, num: c.num, top: 'medium' } }))
})
const sumOf = (rows, get) => rows.reduce((a, r) => a + (get(r) || 0), 0)

function body(data) {
  const s = data.summary || {}
  if (data.tab === 'neraca') {
    const b = data.balance
    const left = spaced(b.assets)
    const right = spaced(b.claims)
    // Total kedua sisi sejajar di baris terakhir.
    const grand = left.pop()
    while (left.length < right.length - 1) left.push(null)
    left.push(grand)
    return {
      widths: [34, 18, 4, 38, 18],
      landscape: true,
      rows: [...left.map((l, i) => ({ cells: [...statementCells(l), null, ...statementCells(right[i])] })), {}, ...b.notes.map((v) => ({ cells: [{ v, s: { color: MUTED, size: 10 } }] }))]
    }
  }
  if (data.tab === 'proyek') {
    const rows = data.products || []
    const cols = [
      { label: 'Proyek', value: (r) => docText(r.productName) },
      { label: 'Pelanggan', value: (r) => r.customerName || '' },
      { key: 'revenue', label: 'Pendapatan', num: 'number', value: (r) => r.netRevenue },
      { key: 'cogs', label: 'Modal', num: 'number', value: (r) => r.totalHpp },
      { label: 'Margin', num: 'percent', value: (r) => r.netMarginPercent },
      { key: 'profit', label: 'Laba', num: 'number', value: (r) => r.netMargin }
    ]
    return { widths: [42, 28, 17, 17, 10, 17], landscape: true, rows: [...tableRows(cols, rows), totalRow(cols, 'Total sebelum biaya operasional', { revenue: sumOf(rows, (r) => r.netRevenue), cogs: sumOf(rows, (r) => r.totalHpp), profit: sumOf(rows, (r) => r.netMargin) })] }
  }
  if (data.tab === 'pengeluaran') {
    const rows = data.expenses?.entries || []
    const cols = [
      { label: 'Tanggal', value: (e) => longDate(e.date) },
      { label: 'Pengeluaran', value: (e) => docText(e.description) || '-' },
      { label: 'Kategori', value: (e) => e.categoryName || '-' },
      { key: 'amount', label: 'Jumlah', num: 'number', value: (e) => e.amount }
    ]
    return { widths: [20, 54, 22, 18], rows: [...tableRows(cols, rows), totalRow(cols, 'Total', { amount: data.expenses?.total || 0 })] }
  }
  if (data.tab === 'grafik' || data.tab === 'bulanan') {
    const rows = data.tab === 'grafik' ? chartMonths(data.monthly, data.printedAt) : [...(data.monthly || [])].slice(-12).reverse()
    const cols = [
      { label: 'Bulan', value: (m) => monthName(m.month) },
      { key: 'netRevenue', label: 'Pendapatan', num: 'number', value: (m) => m.netRevenue },
      { key: 'cogs', label: 'Modal', num: 'number', value: (m) => m.cogs },
      { key: 'operatingExpenses', label: 'Operasional', num: 'number', value: (m) => m.operatingExpenses },
      { label: 'Margin', num: 'percent', value: (m) => m.netProfitPercent },
      { key: 'netProfit', label: 'Laba bersih', num: 'number', value: (m) => m.netProfit }
    ]
    const totals = Object.fromEntries(cols.filter((c) => c.key).map((c) => [c.key, sumOf(rows, (m) => m[c.key])]))
    return { widths: [22, 17, 17, 17, 10, 17], rows: [...tableRows(cols, rows), totalRow(cols, 'Total', totals)] }
  }
  return { widths: [56, 22], rows: spaced(profitLossLines(s, data.expenses?.categories)).map((l) => ({ cells: statementCells(l) })) }
}

/** data: sama dengan renderReportPdf. */
export function renderReportXlsx(data) {
  const tab = REPORT_TABS.find((t) => t.key === data.tab) || REPORT_TABS[0]
  const { widths, landscape, rows } = body(data)
  const center = (v, s) => ({ cells: [{ v, span: widths.length, s: { align: 'center', ...s } }] })
  return writeXlsx({
    name: tab.label,
    widths,
    landscape,
    image: { png: Buffer.from(OCN_MARK_PNG, 'base64'), size: 44 },
    rows: [{ height: 42 }, { height: 22, ...center(tab.title, { bold: true, size: 15 }) }, center(reportSubtitle(data), { color: MUTED }), {}, ...rows]
  })
}
