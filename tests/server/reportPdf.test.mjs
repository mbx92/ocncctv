import test from 'node:test'
import assert from 'node:assert/strict'
import { PDFDocument } from 'pdf-lib'
import { renderReportPdf, reportPeriodText } from '../../server/utils/reportPdf.js'
import { profitLossGroups } from '../../server/utils/profitLoss.js'

const summary = { salesGrossRevenue: 20000000, subscriptionRevenue: 650000, discounts: 650000, netRevenue: 20000000, received: 15000000, cogs: 12000000, grossProfit: 8000000, grossProfitPercent: 40, netProfit: -500000, netProfitPercent: -3, orderCount: 4 }
const categories = [{ name: 'Bensin', operating: true, amount: 8500000, count: 60, percent: 85 }, { name: 'Pembelian barang', operating: false, amount: 1500000, count: 1, percent: 15 }]
const entries = Array.from({ length: 61 }, (_, i) => ({ id: i, date: '2026-12-05', description: `Bensin ke lokasi ${i} → ✓`, categoryName: 'Bensin', amount: 100000 }))
const base = { dateFrom: '2026-12-01', dateTo: '2026-12-23', printedAt: '2026-12-23', business: 'OCN', summary, expenses: { total: 10000000, categories, entries } }
const pages = async (data) => (await PDFDocument.load(await renderReportPdf(data))).getPageCount()

test('laporan: laba rugi satu halaman, rincian panjang pindah halaman', async () => {
  assert.equal(await pages({ ...base, tab: 'laba-rugi' }), 1)
  assert.ok((await pages({ ...base, tab: 'pengeluaran' })) >= 3)
})

test('laporan: per proyek, grafik, dan data kosong tetap jadi PDF', async () => {
  const products = [{ productName: 'Pasang 8 kamera', customerName: 'Villa Sari', netRevenue: 100, totalHpp: 120, netMargin: -20, netMarginPercent: -20 }]
  const monthly = Array.from({ length: 12 }, (_, i) => ({ month: `2026-${String(i + 1).padStart(2, '0')}`, netRevenue: i * 1e6, cogs: 0, operatingExpenses: 5e5, netProfit: i * 1e6 - 5e5, netProfitPercent: 10 }))
  assert.equal(await pages({ ...base, tab: 'proyek', products }), 1)
  assert.equal(await pages({ ...base, tab: 'grafik', monthly }), 1)
  for (const tab of ['laba-rugi', 'grafik', 'proyek', 'pengeluaran', 'bulanan']) assert.equal(await pages({ tab, printedAt: '2026-12-23' }), 1)
})

test('laba rugi: hanya biaya operasional yang mengurangi laba, diskon ditulis sendiri', () => {
  const [income, , costs] = profitLossGroups(summary, categories)
  assert.deepEqual(income.rows.map((r) => r.label), ['Penjualan dan proyek CCTV', 'Langganan', 'Diskon'])
  assert.deepEqual(costs.rows, [{ label: 'Bensin', value: '- Rp 8.500.000' }])
  assert.equal(costs.total, -500000)
})

test('periode laporan ditulis lengkap', () => {
  assert.equal(reportPeriodText('proyek', '2026-12-01', '2026-12-23'), '1 Des 2026 sampai 23 Des 2026')
  assert.equal(reportPeriodText('bulanan', '2026-12-01', '2026-12-23'), '12 bulan terakhir')
  assert.equal(reportPeriodText('proyek', undefined, undefined), 'Semua tanggal')
})
