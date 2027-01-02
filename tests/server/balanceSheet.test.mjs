import test from 'node:test'
import assert from 'node:assert/strict'
import { balanceSheet } from '../../server/utils/balanceSheet.js'
import { nearestStockValue, stockValueOf } from '../../server/utils/stockValue.js'
import { renderReportPdf } from '../../server/utils/reportPdf.js'
import { renderReportXlsx } from '../../server/utils/reportXlsx.js'

const sale = (o) => ({ date: '2026-11-10', productId: 1, quantity: 1, discountAmount: 0, downPaymentAmount: 0, paymentStatus: 'paid', ...o, salePricePerUnit: o.netRevenue })
const base = {
  date: '2026-12-31',
  capital: [
    { date: '2026-08-01', type: 'deposit', amount: 1000 },
    { date: '2026-12-02', type: 'withdrawal', amount: 200, expenseId: 3 }
  ],
  sales: [
    sale({ netRevenue: 5000, totalHpp: 3000 }),
    sale({ date: '2026-12-20', productId: 2, netRevenue: 2000, totalHpp: 1000, downPaymentAmount: 500, paidAt: '2027-01-05' }),
    sale({ date: '2027-01-08', productId: 3, netRevenue: 900, totalHpp: 400, downPaymentAmount: 300 })
  ],
  downPayments: [
    { date: '2026-12-15', productId: 2, amount: 500 },
    { date: '2026-12-28', productId: 3, amount: 300 },
    { date: '2027-01-02', productId: 4, amount: 50 }
  ],
  services: [{ date: '2026-12-01', amount: 700 }],
  expenses: [
    { date: '2026-11-01', category: 'packaging', amount: 4100 },
    { date: '2026-11-02', category: 'operasional', amount: 600 },
    // 200 jadi penarikan modal, 150 ditutup upah Pande.
    { date: '2026-12-02', category: 'pribadi', amount: 350 },
    { date: '2026-12-03', category: 'machine', amount: 400 },
    // Dicatat langsung di Pengeluaran, tidak ada di daftar Peralatan.
    { date: '2026-12-04', category: 'machine', amount: 250 },
    { date: '2027-01-03', category: 'operasional', amount: 9999 }
  ],
  machines: [
    { acquisition: 'owned', purchasePrice: 250, quantity: 2 },
    { acquisition: 'purchased', purchasePrice: 400, quantity: 1, purchaseDate: '2026-12-03' },
    { acquisition: 'purchased', purchasePrice: 777, quantity: 1, purchaseDate: '2027-01-03' }
  ],
  stock: { date: '2026-12-31', goods: 100, supplies: 30 }
}
const values = (lines) => Object.fromEntries(lines.filter((l) => l.type !== 'head').map((l) => [l.label, l.value]))

test('neraca: dua sisi sama, catatan setelah tanggalnya tidak ikut', () => {
  const b = balanceSheet(base)
  const a = values(b.assets)
  const c = values(b.claims)
  // 1000 + 5000 + DP 500 + DP 300 + 700 - 5700
  assert.equal(a['Kas dan bank'], 1800)
  assert.equal(a['Piutang penjualan'], 1500)
  assert.equal(a['Peralatan, harga beli'], 1150)
  assert.equal(a['Total aset'], 4580)
  assert.equal(c['DP proyek yang belum selesai'], 300)
  assert.equal(c['Laba tahun berjalan'], 3000 + 700 - 600)
  assert.equal(c['Penarikan pribadi'], -200)
  assert.equal(c['Upah Pande yang sudah diambil'], -150)
  // Modal barang 4000, dibeli 4100, sisa di gudang 130.
  assert.equal(c['Selisih stok dan harga modal'], 4000 - 4100 + 130)
  assert.equal(c['Total kewajiban dan modal'], a['Total aset'])
  assert.ok(!('Laba tahun-tahun sebelumnya' in c))
})

test('neraca: ganti tahun memindahkan laba lama, piutang yang lunas masuk kas', () => {
  const b = balanceSheet({ ...base, date: '2027-01-10' })
  const c = values(b.claims)
  assert.equal(c['Laba tahun-tahun sebelumnya'], 3100)
  assert.equal(c['Laba tahun berjalan'], 500 - 9999)
  assert.equal(c['DP proyek yang belum selesai'], 50)
  assert.equal(values(b.assets)['Piutang penjualan'], 0)
  assert.equal(c['Total kewajiban dan modal'], values(b.assets)['Total aset'])
  assert.match(b.notes.at(-1), /31 Desember 2026/)
})

test('nilai stok: minus dihitung nol, catatan terdekat yang dipakai', () => {
  assert.equal(stockValueOf([{ quantity: 2, price: 50 }, { quantity: -3, price: 999 }]), 100)
  const rows = [{ date: '2027-01-01' }, { date: '2027-01-31' }, { date: '2027-02-28' }]
  assert.equal(nearestStockValue(rows, '2026-12-31').date, '2027-01-01')
  assert.equal(nearestStockValue(rows, '2027-01-31').date, '2027-01-31')
  assert.equal(nearestStockValue(rows, '2027-02-20').date, '2027-02-28')
})

test('neraca bisa diunduh sebagai PDF dan Excel', async () => {
  const data = { tab: 'neraca', printedAt: '2027-01-01', balance: balanceSheet(base) }
  assert.equal(Buffer.from((await renderReportPdf(data)).slice(0, 4)).toString(), '%PDF')
  assert.equal(renderReportXlsx(data).subarray(0, 2).toString(), 'PK')
})
