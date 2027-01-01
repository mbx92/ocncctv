import { monthSpan } from './period.js'

// Ukuran dan letak grafik garis pendapatan dan laba bersih, dipakai halaman Laporan dan PDF-nya.

/** Bulan yang sudah selesai sejak catatan pertama, paling banyak 12. monthly: /api/reports/monthly. */
export function chartMonths(monthly, today) {
  const done = (monthly || []).filter((m) => m.month < today.slice(0, 7)).slice(-12)
  const first = done.findIndex((m) => m.netRevenue || m.cogs || m.operatingExpenses)
  return first < 0 ? [] : done.slice(first)
}

export function chartSpanText(months) {
  if (!months.length) return 'Belum ada bulan yang selesai'
  const text = monthSpan(months[0].month, months.at(-1).month)
  return months.length < 12 ? `${text}, sejak catatan pertama` : text
}

/** Ringkasan di bawah grafik. */
export function chartTotals(months) {
  const revenue = months.reduce((a, m) => a + m.netRevenue, 0)
  const profit = months.reduce((a, m) => a + m.netProfit, 0)
  const best = months.reduce((a, m) => (m.netRevenue > (a?.netRevenue || 0) ? m : a), null)
  return { average: months.length ? Math.round(revenue / months.length) : 0, best, profit, margin: revenue ? Math.round((profit / revenue) * 100) : 0 }
}

export const millions = (v) => `${(v / 1e6).toLocaleString('id-ID', { minimumFractionDigits: 1, maximumFractionDigits: 1 })} jt`

function tickStep(span) {
  const raw = span / 4
  const unit = 10 ** Math.floor(Math.log10(raw))
  return [1, 2, 5, 10].map((n) => n * unit).find((n) => n >= raw)
}

/** Jarak tulisan di ujung dua garis supaya tidak bertumpuk. */
function spread(a, b, gap) {
  const d = b - a
  if (Math.abs(d) >= gap) return [a, b]
  const push = (gap - Math.abs(d)) / 2
  return d >= 0 ? [a - push, b + push] : [a + push, b - push]
}

/**
 * box: { left, right, top, bottom } = bidang gambar, r = jari-jari lingkaran, labelGap = jarak tulisan ujung.
 * trend: 'up' | 'down' dibanding bulan sebelumnya; 'same' bila sama, null di bulan pertama.
 */
export function lineChart(months, { box, r, labelGap }) {
  const values = months.flatMap((m) => [m.netRevenue, m.netProfit])
  const high = Math.max(0, ...values)
  const low = Math.min(0, ...values)
  const step = tickStep(high - low || 1e6)
  const max = Math.ceil(high / step) * step
  const height = box.bottom - box.top
  // Lingkaran di titik terendah tidak boleh memotong nama bulan.
  const scale = (height - r) / (max - low || step)
  const y = (v) => box.top + (max - v) * scale
  const ticks = []
  for (let n = Math.ceil(low / step) + 0; n * step <= max; n++) ticks.push({ value: n * step, y: y(n * step), label: ((n * step) / 1e6).toLocaleString('id-ID', { maximumFractionDigits: 2 }) })

  const gap = months.length > 1 ? (box.right - box.left) / (months.length - 1) : 0
  const points = months.map((m, i) => {
    const x = months.length > 1 ? box.left + gap * i : (box.left + box.right) / 2
    const [a, b] = [y(m.netRevenue), y(m.netProfit)]
    // Dua lingkaran yang hampir sama tinggi digeser ke samping, bukan ke atas, supaya nilainya tetap benar.
    const near = Math.abs(a - b) < 2 * r
    const shift = near ? Math.min(Math.sqrt((2 * r) ** 2 - (a - b) ** 2) / 2, gap / 4 || r) : 0
    return { x, revenue: { x: x - shift, y: a }, profit: { x: x + shift, y: b } }
  })
  const line = (key, field) =>
    points.map((p, i) => {
      const before = i ? months[i - 1][field] : null
      const now = months[i][field]
      return { ...p[key], trend: before === null ? null : now > before ? 'up' : now < before ? 'down' : 'same' }
    })
  const series = { revenue: line('revenue', 'netRevenue'), profit: line('profit', 'netProfit') }
  const last = months.length - 1
  const ends = last < 0 ? [0, 0] : spread(series.revenue[last].y, series.profit[last].y, labelGap)
  return { ticks, centers: points.map((p) => p.x), slot: gap || box.right - box.left, ...series, ends: { revenue: ends[0], profit: ends[1] } }
}
