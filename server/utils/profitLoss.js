// Susunan laporan yang sama untuk halaman Laporan, PDF, dan Excel-nya.
export const REPORT_TABS = [
  { key: 'laba-rugi', label: 'Laba rugi', title: 'Laporan Laba Rugi' },
  { key: 'neraca', label: 'Neraca', title: 'Neraca' },
  { key: 'grafik', label: 'Grafik', title: 'Grafik Pendapatan dan Laba' },
  { key: 'proyek', label: 'Per proyek', title: 'Laporan Per Proyek' },
  { key: 'pengeluaran', label: 'Pengeluaran', title: 'Laporan Pengeluaran' },
  { key: 'bulanan', label: 'Tren bulanan', title: 'Tren Bulanan' }
]

/** Angka akuntansi: 1.234.567, minus dalam kurung. */
export function statementNumber(value) {
  const n = Math.round(Number(value) || 0)
  const text = String(Math.abs(n)).replace(/\B(?=(\d{3})+$)/g, '.')
  return n < 0 ? `(${text})` : text
}

/**
 * summary: /api/reports/summary, categories: /api/reports/expenses.
 * Baris: { type: 'head' | 'row' | 'total' | 'grand', label, value, level }.
 */
export function profitLossLines(summary, categories) {
  const s = summary || {}
  const row = (label, value) => ({ type: 'row', label, value: value || 0, level: 1 })
  const services = [
    ['Termin Proyek Sistem', s.systemRevenue],
    ['Langganan', s.subscriptionRevenue],
    ['Hasil investasi sistem', s.investmentRevenue]
  ].filter(([, v]) => v)
  const costs = (categories || []).filter((c) => c.operating)
  return [
    { type: 'head', label: 'Pendapatan' },
    row('Penjualan dan proyek CCTV', s.salesGrossRevenue),
    ...services.map(([label, v]) => row(label, v)),
    ...(s.discounts ? [row('Diskon', -s.discounts)] : []),
    { type: 'total', label: 'Total pendapatan', value: s.netRevenue || 0 },
    { type: 'head', label: 'Modal penjualan' },
    row('Modal barang dan jasa', s.cogs),
    { type: 'total', label: 'Laba kotor', value: s.grossProfit || 0 },
    { type: 'head', label: 'Biaya operasional' },
    ...costs.map((c) => row(c.name, c.amount)),
    { type: 'total', label: 'Total biaya operasional', value: costs.reduce((a, c) => a + c.amount, 0) },
    { type: 'grand', label: (s.netProfit || 0) < 0 ? 'Rugi bersih' : 'Laba bersih', value: s.netProfit || 0, tone: true }
  ]
}
