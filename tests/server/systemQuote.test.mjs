import { test } from 'node:test'
import assert from 'node:assert/strict'
import { systemQuoteTotals, roundUpTo, formatSystemQuoteNumber } from '../../utils/systemQuote.js'

const dev = { roleId: 1, roleName: 'Developer', dayRate: 1000000, dayCost: 500000 }
const ui = { roleId: 2, roleName: 'UI/UX Designer', dayRate: 800000, dayCost: 400000 }

test('systemQuoteTotals: modul × peran, biaya tetap, diskon, termin', () => {
  const q = {
    discount: 0,
    modules: [
      { roles: [{ ...dev, days: 10 }, { ...ui, days: 3 }] },
      { roles: [{ ...dev, days: 14 }, { ...ui, days: 3 }] }
    ],
    fixedItems: [{ amount: 2500000 }],
    recurringItems: [{ amount: 350000, costAmount: 150000 }],
    terms: [{ percent: 30 }, { percent: 40 }, { percent: 30 }]
  }
  const t = systemQuoteTotals(q)
  assert.equal(t.modulesTotal, 24000000 + 4800000)
  assert.equal(t.totalDays, 30)
  assert.equal(t.subtotal, 28800000 + 2500000)
  assert.equal(t.total, 31300000)
  assert.deepEqual(t.termAmounts, [9390000, 12520000, 9390000])
  assert.equal(t.termAmounts.reduce((a, b) => a + b, 0), t.total)
  assert.equal(t.internalCost, 14400000)
  assert.equal(t.margin, 31300000 - 14400000)
  assert.equal(t.recurringMargin, 200000)
  assert.equal(t.byRole.find((r) => r.roleId === 1).days, 24)
  assert.ok(t.termsValid)
})

test('systemQuoteTotals: termin terakhir menyerap sisa pembulatan', () => {
  const t = systemQuoteTotals({
    modules: [{ roles: [{ ...dev, dayRate: 1000001, days: 1 }] }],
    terms: [{ percent: 33.33 }, { percent: 33.33 }, { percent: 33.34 }]
  })
  assert.equal(t.termAmounts.reduce((a, b) => a + b, 0), t.total)
})

test('systemQuoteTotals: diskon tak melebihi subtotal, persen ≠ 100 ditandai', () => {
  const t = systemQuoteTotals({ modules: [{ roles: [{ ...ui, days: 1 }] }], discount: 9e9, terms: [{ percent: 50 }] })
  assert.equal(t.total, 0)
  assert.equal(t.termsValid, false)
})

test('roundUpTo & nomor penawaran', () => {
  assert.equal(roundUpTo(1234567, 100000), 1300000)
  assert.equal(roundUpTo(1234567, 0), 1234567)
  assert.equal(formatSystemQuoteNumber(2026, 22), 'PNW-2026-022')
})
