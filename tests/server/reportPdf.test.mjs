import test from 'node:test'
import assert from 'node:assert/strict'
import { crc32, inflateRawSync } from 'node:zlib'
import { PDFDocument } from 'pdf-lib'
import { renderReportPdf } from '../../server/utils/reportPdf.js'
import { renderReportXlsx } from '../../server/utils/reportXlsx.js'
import { reportSubtitle } from '../../server/utils/reportHead.js'
import { profitLossLines, statementNumber } from '../../server/utils/profitLoss.js'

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
  const lines = profitLossLines(summary, categories)
  assert.deepEqual(lines.map((l) => l.label), [
    'Pendapatan', 'Penjualan dan proyek CCTV', 'Langganan', 'Diskon', 'Total pendapatan',
    'Modal penjualan', 'Modal barang dan jasa', 'Laba kotor',
    'Biaya operasional', 'Bensin', 'Total biaya operasional', 'Rugi bersih'
  ])
  assert.deepEqual(lines.slice(-2).map((l) => l.value), [8500000, -500000])
  assert.deepEqual([1234567, -650000, 0, -0].map(statementNumber), ['1.234.567', '(650.000)', '0', '0'])
})

test('baris tanggal laporan', () => {
  assert.equal(reportSubtitle({ tab: 'proyek', dateFrom: '2026-12-01', dateTo: '2026-12-23' }), 'Periode 1 Desember 2026 s/d 23 Desember 2026')
  assert.equal(reportSubtitle({ tab: 'bulanan' }), '12 bulan terakhir')
  assert.equal(reportSubtitle({ tab: 'neraca', balance: { date: '2026-12-31' } }), 'Per 31 Desember 2026')
})

/** Isi berkas zip, dibaca dari direktori pusatnya. */
function unzip(buf) {
  const files = {}
  let at = buf.readUInt32LE(buf.length - 6)
  for (let n = buf.readUInt16LE(buf.length - 12); n > 0; n--) {
    const [size, len] = [buf.readUInt32LE(at + 20), buf.readUInt16LE(at + 28)]
    const name = buf.toString('utf8', at + 46, at + 46 + len)
    const start = buf.readUInt32LE(at + 42) + 30 + len
    const raw = inflateRawSync(buf.subarray(start, start + size))
    assert.equal(crc32(raw), buf.readUInt32LE(at + 16))
    files[name] = raw.toString('utf8')
    at += 46 + len
  }
  return files
}

test('excel: angka tetap angka, teks tidak jadi rumus', () => {
  const sheet = unzip(renderReportXlsx({ ...base, tab: 'pengeluaran', expenses: { total: 5, entries: [{ date: '2026-12-05', description: '=1+1 <b> & \u0001', categoryName: 'Bensin', amount: 5 }] } }))['xl/worksheets/sheet1.xml']
  assert.match(sheet, /t="inlineStr"><is><t xml:space="preserve">=1\+1 &lt;b&gt; &amp; <\/t>/)
  assert.match(sheet, /<v>5<\/v>/)
  for (const tab of ['laba-rugi', 'grafik', 'proyek', 'pengeluaran', 'bulanan']) assert.ok(unzip(renderReportXlsx({ tab, printedAt: '2026-12-23' }))['xl/workbook.xml'])
})
