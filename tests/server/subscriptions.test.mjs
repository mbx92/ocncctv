import { test } from 'node:test'
import assert from 'node:assert/strict'
import {
  addMonthsClamped, periodDueDate, periodRange, periodsToBill, nextAnniversary, reviewDueOn,
  validateRateChange, rateChangeOptions, customerKey, monthlyEquivalent, diffDays
} from '../../utils/subscriptions.js'

test('jatuh tempo mengikuti tanggal BAST, dijepit ke akhir bulan tanpa geser', () => {
  assert.equal(addMonthsClamped('2026-01-31', 1), '2026-02-28')
  assert.equal(addMonthsClamped('2026-01-31', 2), '2026-03-31')
  assert.equal(addMonthsClamped('2024-02-29', 12), '2025-02-28')
  assert.equal(addMonthsClamped('2026-11-15', 3), '2027-02-15')
  assert.equal(periodDueDate('2026-01-31', 'monthly', 3), '2026-04-30')
  assert.equal(periodDueDate('2026-03-10', 'yearly', 2), '2028-03-10')
})

test('periode dibayar di muka: rentang sampai sehari sebelum jatuh tempo berikutnya', () => {
  assert.deepEqual(periodRange('2026-01-31', 'monthly', 0), { start: '2026-01-31', end: '2026-02-27' })
  assert.deepEqual(periodRange('2026-03-10', 'yearly', 0), { start: '2026-03-10', end: '2027-03-09' })
})

test('invoice dibuat H-7, mengejar periode yang terlewat', () => {
  const base = { anchor: '2026-12-20', cycle: 'monthly' }
  assert.deepEqual(periodsToBill({ ...base, billed: 0, today: '2026-12-12' }), [])
  assert.deepEqual(periodsToBill({ ...base, billed: 0, today: '2026-12-13' }), [0])
  assert.deepEqual(periodsToBill({ ...base, billed: 1, today: '2026-12-13' }), [])
  assert.deepEqual(periodsToBill({ ...base, billed: 0, today: '2027-02-13' }), [0, 1, 2])
  assert.deepEqual(periodsToBill({ ...base, billed: 0, today: '2027-02-13', until: '2027-01-31' }), [0, 1])
})

test('review tarif H-45 sebelum ulang tahun kontrak', () => {
  assert.equal(nextAnniversary('2026-03-10', '2026-12-17'), '2027-03-10')
  const r = reviewDueOn('2026-03-10', '2026-12-17')
  assert.equal(r.reviewDate, '2027-01-24')
  assert.equal(diffDays(r.reviewDate, r.anniversary), 45)
})

test('perubahan tarif: periode belum ditagih & pemberitahuan ≥ 30 hari', () => {
  const base = { anchor: '2026-01-15', cycle: 'monthly', billed: 12 } // periode berikutnya 2027-01-15
  assert.deepEqual(validateRateChange({ ...base, effectiveFrom: '2027-02-15', noticeDate: '2027-01-10' }), [])
  assert.equal(validateRateChange({ ...base, effectiveFrom: '2027-01-15', noticeDate: '2027-01-01' }).length, 1)
  assert.equal(validateRateChange({ ...base, effectiveFrom: '2026-12-15', noticeDate: '2026-10-01' }).length, 1)
  assert.equal(validateRateChange({ ...base, effectiveFrom: '2027-02-16', noticeDate: '2026-12-01' }).length, 1)
  assert.deepEqual(rateChangeOptions({ ...base, noticeDate: '2026-12-10', count: 2 }), ['2027-01-15', '2027-02-15'])
  assert.deepEqual(rateChangeOptions({ ...base, noticeDate: '2026-12-17', count: 1 }), ['2027-02-15'])
})

test('kunci klien & setara bulanan', () => {
  assert.equal(customerKey('  CV  Maju Jaya '), 'cv maju jaya')
  assert.equal(monthlyEquivalent(1200000, 'yearly'), 100000)
  assert.equal(monthlyEquivalent(350000, 'monthly'), 350000)
})
