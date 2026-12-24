import test from 'node:test'
import assert from 'node:assert/strict'
import { monthName, reportRange, rangeText } from '../../utils/period.js'
import { capitalPosition } from '../../server/utils/capitalPosition.js'

test('rentang laporan mengikuti hari ini', () => {
  assert.deepEqual(reportRange('month', '2026-12-23'), { dateFrom: '2026-12-01', dateTo: '2026-12-23' })
  assert.deepEqual(reportRange('30', '2026-03-10'), { dateFrom: '2026-02-09', dateTo: '2026-03-10' })
  assert.deepEqual(reportRange('year', '2026-12-23'), { dateFrom: '2026-01-01', dateTo: '2026-12-23' })
})

test('teks rentang menulis bulan dan tahun seperlunya', () => {
  assert.equal(rangeText('2026-12-01', '2026-12-23'), '1 sampai 23 Desember 2026')
  assert.equal(rangeText('2026-11-24', '2026-12-23'), '24 November sampai 23 Desember 2026')
  assert.equal(rangeText('2025-12-24', '2026-01-05'), '24 Desember 2025 sampai 5 Januari 2026')
  assert.equal(rangeText('2026-12-23', '2026-12-23'), '23 Desember 2026')
  assert.equal(rangeText('', '2026-12-23'), 'Sampai 23 Desember 2026')
  assert.equal(rangeText('', ''), 'Semua tanggal')
  assert.equal(monthName('2026-05'), 'Mei 2026')
})

test('baris posisi kas berjumlah sama dengan estimasi kas', () => {
  const s = capitalPosition({
    capitalRows: [
      { type: 'deposit', amount: 1000 },
      { type: 'withdrawal', amount: 100 },
      { type: 'withdrawal', amount: 50, expenseId: 7 }
    ],
    salesRows: [],
    expenseRows: [{ category: 'pribadi', amount: 50 }, { category: 'other', amount: 200 }],
    serviceRevenue: 300
  })
  assert.equal(s.netCapital + s.salesRevenue + s.serviceRevenue - s.totalExpenses + s.personalDraw, s.estimatedCash)
  assert.equal(s.estimatedCash, 950)
  assert.deepEqual([s.depositCount, s.withdrawalCount], [1, 2])
})
