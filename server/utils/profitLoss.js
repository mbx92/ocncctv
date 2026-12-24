// Susunan laba rugi yang sama untuk halaman Laporan dan PDF-nya.
export const REPORT_TABS = [
  { key: 'laba-rugi', label: 'Laba rugi' },
  { key: 'grafik', label: 'Grafik' },
  { key: 'proyek', label: 'Per proyek' },
  { key: 'pengeluaran', label: 'Pengeluaran' },
  { key: 'bulanan', label: 'Tren bulanan' }
]

const rp = (v) => `Rp ${Math.round(Number(v) || 0).toLocaleString('id-ID')}`.replace('Rp -', '-Rp ')
const minus = (v) => (v ? `- ${rp(v)}` : rp(0))

/** summary: /api/reports/summary, categories: /api/reports/expenses → rincian dengan jumlah per bagian. */
export function profitLossGroups(summary, categories) {
  const s = summary || {}
  const services = [
    { label: 'Termin Proyek Sistem', value: s.systemRevenue },
    { label: 'Langganan', value: s.subscriptionRevenue },
    { label: 'Hasil investasi sistem', value: s.investmentRevenue }
  ].filter((r) => r.value)
  const income = [
    { label: services.length ? 'Penjualan dan proyek CCTV' : 'Penjualan kotor', value: rp(s.salesGrossRevenue) },
    ...services.map((r) => ({ ...r, value: rp(r.value) }))
  ]
  if (s.discounts) income.push({ label: 'Diskon', value: minus(s.discounts) })
  const costs = (categories || []).filter((c) => c.operating).map((c) => ({ label: c.name, value: minus(c.amount) }))
  return [
    { rows: income, label: 'Pendapatan bersih', total: s.netRevenue || 0 },
    { rows: [{ label: 'Modal barang dan jasa', value: minus(s.cogs) }], label: 'Laba kotor', total: s.grossProfit || 0, note: `${s.grossProfitPercent || 0}% dari pendapatan bersih` },
    { rows: costs.length ? costs : [{ label: 'Biaya operasional', value: rp(0) }], label: 'Laba bersih', total: s.netProfit || 0, note: `${s.netProfitPercent || 0}% dari pendapatan bersih` }
  ]
}
