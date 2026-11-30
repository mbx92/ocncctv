import { test } from 'node:test'
import assert from 'node:assert/strict'
import {
  nextReceiptNumber,
  receiptPrefix,
  planDownPaymentSync,
  decideSettlementAction,
  receiptSummary
} from '../../server/utils/receiptRules.js'

const ex = [
  { id: 5, date: '2026-11-01', amount: 100, method: 'transfer', notes: null },
  { id: 9, date: '2026-11-10', amount: 50, method: 'cash', notes: null }
]
const strip = ({ id, ...rest }) => rest

test('prefix dari tanggal terbit', () => {
  assert.equal(receiptPrefix('2026-11-30'), 'KWT/2611/')
  assert.equal(receiptPrefix('2027-01-02'), 'KWT/2701/')
})

test('nomor per bulan', () => {
  assert.equal(nextReceiptNumber([], '2026-11-30'), 'KWT/2611/0001')
  assert.equal(
    nextReceiptNumber(['KWT/2611/0007', 'KWT/2610/0099', 'KWT/2611/0002'], '2026-11-02'),
    'KWT/2611/0008'
  )
})

test('legacy client keeps receipts', () => {
  const p = planDownPaymentSync(ex, ex.map(strip))
  assert.deepEqual(p.deletes, [])
  assert.equal(p.inserts.length, 0)
  assert.deepEqual(p.updates.map((u) => u.id), [5, 9])
  assert.deepEqual(p.updates[1].values, { date: '2026-11-10', amount: 50, method: 'cash', notes: null })
})

test('legacy client adds one', () => {
  const p = planDownPaymentSync(ex, [...ex.map(strip), { date: '2026-11-20', amount: 10, method: 'cash', notes: null }])
  assert.deepEqual(p.updates.map((u) => u.id), [5, 9])
  assert.equal(p.inserts.length, 1)
  assert.equal(p.inserts[0].amount, 10)
  assert.deepEqual(p.deletes, [])
})

test('legacy client removes last', () => {
  const p = planDownPaymentSync(ex, [strip(ex[0])])
  assert.deepEqual(p.updates.map((u) => u.id), [5])
  assert.deepEqual(p.deletes, [9])
})

test('id-based: update, insert, delete', () => {
  const p = planDownPaymentSync(ex, [
    { id: 9, date: '2026-11-11', amount: 60, method: 'cash' },
    { date: '2026-11-12', amount: 10, method: 'cash' }
  ])
  assert.deepEqual(p.updates.map((u) => u.id), [9])
  assert.equal(p.updates[0].values.amount, 60)
  assert.equal(p.inserts.length, 1)
  assert.deepEqual(p.deletes, [5])
})

test('id tak dikenal diperlakukan sebagai insert', () => {
  const p = planDownPaymentSync(ex, [{ id: 77, date: '2026-11-01', amount: 5, method: 'cash' }, { id: 5, ...strip(ex[0]) }])
  assert.equal(p.inserts.length, 1)
  assert.deepEqual(p.updates.map((u) => u.id), [5])
  assert.deepEqual(p.deletes, [9])
})

test('tanpa DP lama: semua insert', () => {
  const p = planDownPaymentSync([], ex.map(strip))
  assert.equal(p.inserts.length, 2)
  assert.deepEqual(p.updates, [])
})

test('pelunasan: issue, void, idempoten, non-proyek', () => {
  assert.equal(decideSettlementAction({ productId: 3, paymentStatus: 'paid' }, null), 'issue')
  assert.equal(decideSettlementAction({ productId: 3, paymentStatus: 'paid' }, { id: 1 }), 'none')
  assert.equal(decideSettlementAction({ productId: 3, paymentStatus: 'unpaid' }, { id: 1 }), 'void')
  assert.equal(decideSettlementAction({ productId: 3, paymentStatus: 'unpaid' }, null), 'none')
  assert.equal(decideSettlementAction({ productId: null, paymentStatus: 'paid' }, null), 'none')
  assert.equal(decideSettlementAction({ productId: null, paymentStatus: 'paid' }, { id: 2 }), 'void')
})

test('ringkasan DP mengikuti urutan tanggal', () => {
  const dps = [
    { id: 4, date: '2026-11-05', amount: 3000 },
    { id: 9, date: '2026-11-01', amount: 2000 }
  ]
  const first = receiptSummary({ kind: 'dp', projectValue: 10000, downPayments: dps, downPaymentId: 9 })
  assert.deepEqual(first.rows.map((r) => r.label), ['Nilai proyek', 'Dibayar s/d kwitansi ini', 'Sisa tagihan'])
  assert.deepEqual(first.rows.map((r) => r.value), [10000, 2000, 8000])
  assert.equal(first.rows[2].strong, true)
  assert.equal(first.remaining, 8000)
  const second = receiptSummary({ kind: 'dp', projectValue: 10000, downPayments: dps, downPaymentId: 4 })
  assert.deepEqual(second.rows.map((r) => r.value), [10000, 5000, 5000])
})

test('DP melebihi nilai proyek → sisa 0', () => {
  const s = receiptSummary({
    kind: 'dp',
    projectValue: 0,
    downPayments: [{ id: 1, date: '2026-11-01', amount: 5000 }],
    downPaymentId: 1
  })
  assert.equal(s.remaining, 0)
  assert.equal(s.rows[2].value, 0)
})

test('ringkasan pelunasan dengan satu DP', () => {
  const s = receiptSummary({
    kind: 'settlement',
    projectValue: 10000,
    downPayments: [{ id: 1, date: '2026-11-01', amount: 5000, receiptNumber: 'KWT/2611/0007' }],
    settlementAmount: 5000
  })
  assert.deepEqual(s.rows.map((r) => r.label), [
    'Nilai proyek',
    'Uang muka (KWT/2611/0007)',
    'Dibayar dengan kwitansi ini',
    'Sisa tagihan'
  ])
  assert.deepEqual(s.rows.map((r) => r.value), [10000, 5000, 5000, 0])
  assert.equal(s.remaining, 0)
})

test('ringkasan pelunasan tanpa DP / banyak DP', () => {
  const none = receiptSummary({ kind: 'settlement', projectValue: 8000, downPayments: [], settlementAmount: 8000 })
  assert.deepEqual(none.rows.map((r) => r.label), ['Nilai proyek', 'Dibayar dengan kwitansi ini', 'Sisa tagihan'])
  const many = receiptSummary({
    kind: 'settlement',
    projectValue: 9000,
    downPayments: [
      { id: 1, date: '2026-11-01', amount: 1000, receiptNumber: 'KWT/2611/0001' },
      { id: 2, date: '2026-11-02', amount: 2000 }
    ],
    settlementAmount: 6000
  })
  assert.equal(many.rows[1].label, 'Uang muka')
  assert.equal(many.rows[1].value, 3000)
  assert.equal(many.remaining, 0)
})

test('tanggal panjang & pendek', async () => {
  const { formatLongDate } = await import('../../server/utils/receiptRules.js')
  assert.equal(formatLongDate('2026-11-30'), '30 November 2026')
  assert.equal(formatLongDate('2026-12-04', true), '4 Des 2026')
  assert.equal(formatLongDate(null), '-')
})

test('klien ber-id mengganti semua DP: yang lama dibatalkan, bukan dipakai ulang', () => {
  const p = planDownPaymentSync(ex, [{ date: '2026-11-20', amount: 70, method: 'cash' }], { matchById: true })
  assert.deepEqual(p.updates, [])
  assert.equal(p.inserts.length, 1)
  assert.deepEqual(p.deletes, [5, 9])
})
