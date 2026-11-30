import { test } from 'node:test'
import assert from 'node:assert/strict'
import {
  nextReceiptNumber,
  receiptPrefix,
  planDownPaymentSync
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
