import test from 'node:test'
import assert from 'node:assert/strict'
import { chartMonths, chartSpanText, chartTotals, lineChart } from '../../utils/reportChart.js'

const m = (month, netRevenue, netProfit) => ({ month, netRevenue, netProfit, cogs: 0, operatingExpenses: 0 })
const monthly = [m('2026-07', 0, 0), m('2026-08', 8.8e6, 2e6), m('2026-09', 27e6, 6e6), m('2026-10', 2.7e6, -1e6), m('2026-11', 2.7e6, 26e6), m('2026-12', 1e6, 1e6), m('2027-01', 5e6, 5e6)]
const opts = { box: { left: 40, right: 440, top: 10, bottom: 310 }, r: 10, labelGap: 30 }

test('grafik: mulai dari catatan pertama, bulan berjalan tidak ikut', () => {
  const months = chartMonths(monthly, '2027-01-01')
  assert.deepEqual([months[0].month, months.at(-1).month], ['2026-08', '2026-12'])
  assert.equal(chartSpanText(months), 'Agustus sampai Desember 2026, sejak catatan pertama')
  assert.equal(chartTotals(months).best.month, '2026-09')
  assert.deepEqual(chartMonths([m('2027-01', 5, 5)], '2027-01-01'), [])
})

test('grafik: arah panah dibanding bulan sebelumnya', () => {
  const g = lineChart(chartMonths(monthly, '2027-01-01'), opts)
  assert.deepEqual(g.revenue.map((p) => p.trend), [null, 'up', 'down', 'same', 'down'])
  assert.deepEqual(g.profit.map((p) => p.trend), [null, 'up', 'down', 'up', 'down'])
  assert.deepEqual(g.ticks.map((t) => t.label), ['0', '10', '20', '30'])
  // Nilai sama di satu bulan: lingkaran bersebelahan, tidak bertumpuk, dan tingginya tetap.
  const [a, b] = [g.revenue.at(-1), g.profit.at(-1)]
  assert.equal(a.y, b.y)
  assert.ok(Math.abs(b.x - a.x - 20) < 0.01)
  assert.ok(Math.abs(g.ends.revenue - g.ends.profit) >= 30)
})

test('grafik: satu bulan, semua nol, dan semua rugi tetap terhitung', () => {
  for (const list of [[], [m('2026-08', 0, 0)], [m('2026-08', 0, -5e5), m('2026-09', 0, -2e6)]]) {
    const g = lineChart(list, opts)
    for (const p of [...g.revenue, ...g.profit, ...g.ticks]) assert.ok(Number.isFinite(p.y) && p.y >= 10 && p.y <= 310)
  }
})
