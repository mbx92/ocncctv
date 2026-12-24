import test from 'node:test'
import assert from 'node:assert/strict'
import { discountedTotal, saleRemaining, saleStatus } from '../../utils/saleView.js'
import { inPeriod, periodTitle } from '../../utils/period.js'

const today = '2026-01-15'

test('status penjualan: lunas, terlambat, DP, belum dibayar', () => {
  assert.equal(saleStatus({ paymentStatus: 'paid', paymentMethod: 'cash', paidAt: '2026-01-02' }, today).note, 'Tunai, 2 Jan')
  const late = saleStatus({ paymentStatus: 'unpaid', dueDate: '2026-01-11', downPaymentAmount: 100 }, today)
  assert.deepEqual([late.label, late.due, late.bad], ['Terlambat', 'telat 4 hari', true])
  assert.equal(saleStatus({ paymentStatus: 'unpaid', dueDate: '2026-01-20', downPaymentAmount: 5 }, today).due, 'tempo 20 Jan')
  assert.equal(saleStatus({ paymentStatus: 'unpaid', dueDate: today }, today).due, 'jatuh tempo hari ini')
})

test('sisa tagihan nol bila lunas, tidak pernah minus', () => {
  assert.equal(saleRemaining({ paymentStatus: 'paid', dueAmount: 500 }), 0)
  assert.equal(saleRemaining({ paymentStatus: 'unpaid', dueAmount: 500 }), 500)
  assert.equal(saleRemaining({ paymentStatus: 'unpaid', netRevenue: 100, downPaymentAmount: 300 }), 0)
})

test('diskon persen dan rupiah dibatasi nilai penjualan', () => {
  assert.deepEqual(discountedTotal(1000, { discountKind: 'percent', discountPercent: 10 }, 400), { gross: 1000, discount: 100, net: 900, downPayment: 400, due: 500 })
  assert.equal(discountedTotal(1000, { discountKind: 'amount', discountAmount: 5000 }, 400).due, 0)
})

test('periode: bulan lalu melewati pergantian tahun', () => {
  assert.equal(inPeriod('2025-12-31', 'last', { today }), true)
  assert.equal(inPeriod('2026-01-01', 'last', { today }), false)
  assert.equal(inPeriod('2026-01-01', 'month', { today }), true)
  assert.equal(inPeriod('2026-01-16', '30', { today }), false)
  assert.equal(inPeriod('2026-01-05', 'range', { today, from: '2026-01-05', to: '2026-01-05' }), true)
  assert.equal(periodTitle('last', today), 'Desember 2025')
})
