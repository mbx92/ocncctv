import { test } from 'node:test'
import assert from 'node:assert/strict'
import { investmentSummary, returnKindLabel, isInvestment } from '../../utils/systemInvestment.js'

test('investmentSummary: belum ada hasil', () => {
  const s = investmentSummary({ cashInvested: 10_000_000, laborValue: 5_000_000, returns: [], today: '2026-12-17' })
  assert.equal(s.cashInvested, 10_000_000)
  assert.equal(s.totalInvested, 15_000_000)
  assert.equal(s.returned, 0)
  assert.equal(s.net, -10_000_000)
  assert.equal(s.paybackPercent, 0)
  assert.equal(s.paidBack, false)
  assert.equal(s.monthsToPayback, null)
})

test('investmentSummary: rata-rata 3 bulan penuh terakhir & perkiraan balik modal', () => {
  const returns = [
    { date: '2026-09-05', amount: 1_000_000, kind: 'profit_share' },
    { date: '2026-10-05', amount: 1_000_000, kind: 'profit_share' },
    { date: '2026-11-05', amount: 2_000_000, kind: 'profit_share' },
    // bulan berjalan tidak ikut rata-rata
    { date: '2026-12-05', amount: 9_000_000, kind: 'profit_share' }
  ]
  const s = investmentSummary({ cashInvested: 20_000_000, returns, today: '2026-12-17' })
  assert.equal(s.returned, 13_000_000)
  assert.equal(s.net, -7_000_000)
  assert.equal(s.paybackPercent, 65)
  assert.equal(s.avgMonthly, 1_333_333)
  assert.equal(s.monthsToPayback, 6)
  assert.equal(s.lastReturn.date, '2026-12-05')
})

test('investmentSummary: sudah balik modal; beli putus tidak ikut rata-rata', () => {
  const s = investmentSummary({
    cashInvested: 5_000_000,
    returns: [{ date: '2026-11-10', amount: 8_000_000, kind: 'buyout' }],
    today: '2026-12-01'
  })
  assert.equal(s.paidBack, true)
  assert.equal(s.net, 3_000_000)
  assert.equal(s.avgMonthly, 0)
  assert.equal(s.monthsToPayback, 0)
})

test('label & penanda jenis proyek', () => {
  assert.equal(returnKindLabel('fixed'), 'Setoran tetap')
  assert.equal(returnKindLabel('x'), 'Lainnya')
  assert.equal(isInvestment({ businessModel: 'investment' }), true)
  assert.equal(isInvestment({ businessModel: 'sale' }), false)
})

test('schemePayment memakai yang lebih besar antara minimum dan bagi hasil', async () => {
  const { schemePayment } = await import('../../utils/systemInvestment.js')
  const scheme = { minMonthly: 1000000, sharePercent: 4, shareBase: 'revenue' }
  const low = schemePayment(scheme, 20000000)
  assert.equal(low.amount, 1000000)
  assert.equal(low.kind, 'fixed')
  assert.equal(low.share, 800000)
  const high = schemePayment(scheme, 60000000)
  assert.equal(high.amount, 2400000)
  assert.equal(high.kind, 'profit_share')
  const onlyShare = schemePayment({ minMonthly: 0, sharePercent: 5 }, 10000000)
  assert.equal(onlyShare.amount, 500000)
  assert.equal(onlyShare.kind, 'profit_share')
})

test('buyoutPrice & schemeText mengikuti isian', async () => {
  const { buyoutPrice, schemeText, normalizeScheme } = await import('../../utils/systemInvestment.js')
  const scheme = { minMonthly: 1000000, sharePercent: 4, buyoutMultiplier: 2, buyoutDeductReturns: true, dueDay: 10, contractYears: 3 }
  assert.equal(buyoutPrice(scheme, { totalInvested: 21500000, returned: 2100000 }), 40900000)
  assert.equal(buyoutPrice({ ...scheme, buyoutDeductReturns: false }, { totalInvested: 10000000, returned: 5000000 }), 20000000)
  assert.equal(buyoutPrice({ ...scheme, buyoutMultiplier: 0 }, { totalInvested: 10000000 }), 0)
  const text = schemeText(scheme)
  assert.match(text, /^1\. Setoran bulanan: Rp 1\.000\.000 atau 4% dari omzet/)
  assert.match(text, /tanggal 10/)
  assert.match(text, /2× total modal/)
  assert.match(text, /3 tahun/)
  assert.equal(normalizeScheme(null), null)
  assert.equal(normalizeScheme({ dueDay: 40, sharePercent: 150 }).dueDay, 28)
  assert.equal(normalizeScheme({ sharePercent: 150 }).sharePercent, 100)
})
