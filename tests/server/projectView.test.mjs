import { test } from 'node:test'
import assert from 'node:assert/strict'
import { groupProjects, projectPaymentView, projectSchedule, projectSteps } from '../../utils/projectView.js'
import { rabAge, rabSummary } from '../../utils/rabView.js'
import { relativeDay, shortDate } from '../../utils/dateText.js'

const today = '2026-12-22'
const states = (steps) => steps.map((s) => s.state).join(' ')

test('tanggal pendek dan relatif', () => {
  assert.equal(shortDate('2026-12-05', today), '5 Des')
  assert.equal(shortDate('2025-12-05', today), '5 Des 2025')
  assert.equal(shortDate(null, today), '')
  assert.deepEqual(['2026-12-22', '2026-12-21', '2026-12-17', '2026-12-23', '2026-12-25'].map((d) => relativeDay(d, today)), ['hari ini', 'kemarin', '5 hari lalu', 'besok', '3 hari lagi'])
})

test('jadwal proyek mengikuti status', () => {
  const dates = { plannedStartDate: '2026-12-01', startedAt: '2026-12-02', completedAt: '2026-12-10' }
  assert.deepEqual(projectSchedule({ status: 'waiting', ...dates }), { date: '2026-12-01', kind: 'Rencana' })
  assert.deepEqual(projectSchedule({ status: 'in_progress', ...dates }), { date: '2026-12-02', kind: 'Mulai' })
  assert.deepEqual(projectSchedule({ status: 'done', ...dates }), { date: '2026-12-10', kind: 'Selesai' })
  assert.deepEqual(projectSchedule({ status: 'pending' }), { date: '', kind: '' })
})

test('pembayaran di daftar proyek', () => {
  const dp = projectPaymentView({ revenue: 18400000, downPaymentTotal: 9200000, payment: { status: 'dp' } }, today)
  assert.deepEqual([dp.percent, dp.remaining, dp.title, dp.note], [50, 9200000, 'DP 50%', 'sisa Rp 9.200.000'])
  const late = projectPaymentView({ revenue: 100, downPaymentTotal: 25, payment: { status: 'overdue', due: 75, dueDate: '2026-12-13' } }, today)
  assert.deepEqual([late.percent, late.title, late.note, late.bad], [25, 'Jatuh tempo', 'lewat 9 hari, sisa Rp 75', true])
  assert.equal(projectPaymentView({ revenue: 100, payment: { status: 'paid', paidAt: '2026-12-05' } }, today).percent, 100)
  // DP masuk tetapi nilai proyek belum diisi: jangan mengaku lunas.
  assert.equal(projectPaymentView({ revenue: 0, downPaymentTotal: 500, payment: { status: 'dp' } }, today).percent, 0)
  assert.equal(projectPaymentView({ revenue: 100 }, today).title, 'Belum ditagih')
})

test('kelompok proyek menghitung seluruh hasil filter, bukan halaman ini saja', () => {
  const p = (status, remaining = 0, extra = {}) => ({ status, pay: { remaining }, ...extra })
  const all = [p('in_progress', 100), p('in_progress', 50), p('waiting'), p('pending', 0, { erpProjectId: 7 })]
  const groups = groupProjects([all[0], all[3]], all)
  assert.deepEqual(groups.map((g) => [g.status, g.rows.length, g.text]), [
    ['in_progress', 1, '1 dari 2 proyek, sisa tagihan Rp 150'],
    ['pending', 1, '1 proyek, masuk dari ERP']
  ])
})

test('tahap proyek', () => {
  const rab = { status: 'deal' }
  const dp = [{ amount: 100, date: '2026-12-14' }]
  assert.equal(states(projectSteps({ project: { status: 'waiting', rab }, today })), 'done current todo todo todo')
  const run = projectSteps({ project: { status: 'in_progress', rab, startedAt: '2026-12-14', downPayments: dp }, today })
  assert.equal(states(run), 'done done current todo todo')
  assert.deepEqual([run[1].note, run[2].note], ['14 Des', 'Hari ke-9'])
  // Pekerjaan jalan tanpa DP: DP belum ditandai selesai.
  assert.equal(states(projectSteps({ project: { status: 'in_progress', startedAt: today }, today })), 'done todo current todo todo')
  const sale = { paymentStatus: 'unpaid', dueDate: '2026-12-20', invoiceNumber: 'INV-1' }
  const billed = projectSteps({ project: { status: 'done', completedAt: '2026-12-18' }, sale, today })
  assert.equal(states(billed), 'done done done done current')
  assert.equal(billed[4].note, 'Lewat 2 hari')
  assert.equal(states(projectSteps({ project: { status: 'done' }, sale: { paymentStatus: 'paid', paidAt: today }, today })), 'done done done done done')
})

test('ringkasan RAB', () => {
  const rows = [
    { status: 'sent', date: '2026-12-17', totalSale: 100 },
    { status: 'sent', date: '2026-12-20', totalSale: 50 },
    { status: 'deal', date: '2026-11-28', dealDate: '2026-12-02', totalSale: 70 },
    { status: 'deal', date: '2026-10-01', dealDate: '2026-10-05', totalSale: 900 },
    { status: 'lost', date: '2026-12-01', totalSale: 5 },
    { status: 'draft', date: '2026-12-01', totalSale: 9 }
  ]
  const s = rabSummary(rows, today)
  assert.deepEqual(s, { waiting: { amount: 150, count: 2 }, dealMonth: { amount: 70, count: 1 }, rate: { percent: 67, deal: 2, answered: 3 }, stale: 1 })
  assert.equal(rabSummary([], today).rate.percent, null)
  assert.deepEqual(rabAge(rows[0], today), { text: '5 hari lalu', bad: true })
  assert.equal(rabAge(rows[5], today).bad, false)
})
