import { test } from 'node:test'
import assert from 'node:assert/strict'
import { revenueShareSummary, normalizeRevenueShare, normalizeSystemCostKind } from '../../utils/revenueShare.js'

const config = { partnerName: 'Budi', sharePercent: 50, reserve: 5000000 }
const cost = (amount, systemCostKind = null) => ({ amount, systemCostKind })

test('bagian rekan per termin: cadangan proporsional & biaya dikurangkan dulu', () => {
  const s = revenueShareSummary({ config, contractValue: 50000000, received: 20000000, expenses: [cost(2000000)] })
  assert.equal(s.reserveAccrued, 2000000)
  assert.equal(s.distributable, 16000000)
  assert.equal(s.partnerEarned, 8000000)
  assert.equal(s.ownEarned, 8000000)
  assert.equal(s.partnerOwed, 8000000)
  assert.equal(s.partnerFinal, 21500000)
  assert.equal(s.ownFinal, 21500000)
})

test('lunas: pembayaran ke rekan mengurangi sisa, surplus cadangan dibagi saat ditutup', () => {
  const expenses = [cost(2000000), cost(1000000, 'maintenance'), cost(8000000, 'partner_payout')]
  const open = revenueShareSummary({ config, contractValue: 50000000, received: 50000000, expenses })
  assert.equal(open.reserveBalance, 4000000)
  assert.equal(open.partnerEarned, 21500000)
  assert.equal(open.paidOut, 8000000)
  assert.equal(open.partnerOwed, 13500000)
  const closed = revenueShareSummary({ config: { ...config, reserveClosedAt: '2027-12-31' }, contractValue: 50000000, received: 50000000, expenses })
  assert.equal(closed.partnerEarned, 23500000)
  assert.equal(closed.partnerOwed, 15500000)
})

test('defisit cadangan langsung ditanggung bersama', () => {
  const s = revenueShareSummary({ config, contractValue: 50000000, received: 50000000, expenses: [cost(2000000), cost(7000000, 'maintenance')] })
  assert.equal(s.reserveBalance, -2000000)
  assert.equal(s.partnerEarned, 20500000)
})

test('normalisasi', () => {
  assert.equal(normalizeRevenueShare(null), null)
  assert.equal(normalizeRevenueShare({ sharePercent: 150, reserve: -1 }).sharePercent, 100)
  assert.equal(normalizeRevenueShare({ sharePercent: 'x' }).sharePercent, 50)
  assert.equal(normalizeRevenueShare({ reserve: -1 }).reserve, 0)
  assert.equal(normalizeSystemCostKind('weird'), null)
  assert.equal(normalizeSystemCostKind('maintenance'), 'maintenance')
})
