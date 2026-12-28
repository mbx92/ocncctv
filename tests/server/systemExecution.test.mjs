import { test } from 'node:test'
import assert from 'node:assert/strict'
import { samePaymentSet, systemProgress, systemPaymentSummary, systemReceiptSummary } from '../../utils/systemExecution.js'
import { systemQuoteDoc, systemInvoiceDoc } from '../../server/utils/systemDocs.js'

test('systemProgress: tertimbang harga modul', () => {
  assert.equal(systemProgress([]), 0)
  assert.equal(systemProgress([{ price: 3000000, progress: 100 }, { price: 1000000, progress: 0 }]), 75)
  assert.equal(systemProgress([{ price: 0, progress: 50 }, { price: 0, progress: 100 }]), 75)
})

test('samePaymentSet: urutan harus memuat semua termin tepat sekali', () => {
  assert.equal(samePaymentSet([3, 1, 2], [1, 2, 3]), true)
  assert.equal(samePaymentSet([1, 2], [1, 2, 3]), false)
  assert.equal(samePaymentSet([1, 1, 2], [1, 2, 3]), false)
  assert.equal(samePaymentSet([1, 2, 9], [1, 2, 3]), false)
})

test('systemPaymentSummary: lunas, ditagihkan, sisa', () => {
  const s = systemPaymentSummary([
    { amount: 3000, status: 'paid' },
    { amount: 4000, status: 'invoiced', dueDate: '2000-01-01' },
    { amount: 3000, status: 'planned' }
  ], 12000)
  assert.equal(s.paid, 3000)
  assert.equal(s.invoicedOutstanding, 4000)
  assert.equal(s.overdue, 4000)
  assert.equal(s.unscheduled, 2000)
  assert.equal(s.remaining, 9000)
  assert.equal(s.paidPercent, 25)
})

test('systemQuoteDoc: hanya modul & biaya untuk klien', () => {
  const doc = systemQuoteDoc({
    number: 'PNW-2026-001', version: 2, date: '2026-12-01', validUntil: '2026-12-31',
    customerName: 'CV Maju', projectName: 'Kasir',
    modules: [{ name: 'Login', description: 'Role', price: 7200000 }],
    fixedItems: [{ name: 'Setup', amount: 2500000 }],
    subtotal: 9700000, discount: 200000, total: 9500000,
    recurringCycle: 'monthly', recurringItems: [{ name: 'Hosting', amount: 350000 }],
    terms: [{ label: 'DP', trigger: 'Kontrak', percent: 30, amount: 2850000 }],
    business: { name: 'OCN' }
  })
  assert.equal(doc.number, 'PNW-2026-001 rev.1')
  assert.deepEqual(doc.sections.map((s) => s.title), ['Modul pengembangan', 'Biaya lain'])
  assert.equal(doc.rows.length, 2)
  assert.equal(doc.totals.length, 2)
  assert.ok(doc.left.lines.some((l) => l.includes('DP 30%')))
  assert.ok(doc.left.lines.some((l) => l.includes('Hosting')))
  const json = JSON.stringify(doc)
  assert.ok(!/dayRate|dayCost|margin|Developer/.test(json))
})

test('systemInvoiceDoc: termin lunas', () => {
  const doc = systemInvoiceDoc({
    invoiceNumber: 'INVS-202612-0001', date: '2026-12-01', paid: true, paidAt: '2026-12-05',
    receiptNumber: 'KWT/2612/0001', customerName: 'CV Maju', projectName: 'Kasir',
    label: 'DP', percent: 30, amount: 2850000, business: { name: 'OCN' }
  })
  assert.equal(doc.badge.text, 'LUNAS')
  assert.equal(doc.rows[0].amount, '2.850.000')
  assert.match(doc.left.lines[0], /KWT\/2612\/0001 · DP ·/)
})

test('systemNextStep: termin ditagih yang telat paling atas', async () => {
  const { systemNextStep } = await import('../../utils/systemExecution.js')
  const payments = [
    { label: 'DP', status: 'paid', amount: 10 },
    { label: 'Termin 2', status: 'invoiced', amount: 40, dueDate: '2026-12-14' },
    { label: 'Pelunasan', status: 'planned', amount: 30 }
  ]
  const s = systemNextStep({ stage: 'development', nextAction: 'Rapat', payments }, '2026-12-17')
  assert.equal(s.title, 'Termin 2')
  assert.equal(s.tone, 'red')
  assert.equal(s.sub, 'Telat 3 hari')
  const soon = systemNextStep({ stage: 'development', payments: [{ ...payments[1], dueDate: '2026-12-19' }] }, '2026-12-17')
  assert.equal(soon.tone, 'amber')
})

test('systemNextStep: langkah manual, langganan, termin rencana, tutup', async () => {
  const { systemNextStep } = await import('../../utils/systemExecution.js')
  assert.equal(systemNextStep({ stage: 'quote', nextAction: 'Follow up', nextActionDate: '2026-12-10' }, '2026-12-17').tone, 'red')
  assert.equal(systemNextStep({ stage: 'maintenance', subscription: { nextDueDate: '2027-01-20' } }, '2026-12-17').title, 'Tagihan langganan')
  assert.equal(systemNextStep({ stage: 'deal', payments: [{ label: 'DP', status: 'planned', trigger: 'Tanda tangan kontrak' }] }, '2026-12-17').title, 'DP')
  assert.equal(systemNextStep({ stage: 'lost', nextAction: 'x' }, '2026-12-17'), null)
  assert.equal(systemNextStep({ stage: 'prospect' }, '2026-12-17'), null)
})

test('summarizeServiceRevenue & serviceRevenueByMonth', async () => {
  const { summarizeServiceRevenue, serviceRevenueByMonth } = await import('../../utils/serviceRevenue.js')
  const rows = [
    { date: '2026-11-03', source: 'system', amount: 5580000 },
    { date: '2026-12-17', source: 'system', amount: 7440000 },
    { date: '2026-12-20', source: 'subscription', amount: 350000 },
    { date: '2026-12-21', source: 'subscription', amount: 0 },
    { date: '2026-12-22', source: 'other', amount: 100 },
    { date: '2026-12-23', source: 'investment', amount: 1000000 }
  ]
  assert.deepEqual(summarizeServiceRevenue(rows), { system: 13020000, subscription: 350000, investment: 1000000, total: 14370000, count: 4 })
  const byMonth = serviceRevenueByMonth(rows)
  assert.equal(byMonth.get('2026-11').total, 5580000)
  assert.equal(byMonth.get('2026-12').total, 8790000)
  assert.equal(byMonth.get('2026-12').count, 3)
})

test('kwitansi termin: tanpa penawaran disetujui tidak menulis nilai kontrak Rp 0 atau pelunasan', () => {
  const none = systemReceiptSummary(0, 6000000)
  assert.equal(none.last, false)
  assert.deepEqual(none.summary.rows, [{ label: 'Dibayar s/d kwitansi ini', value: 6000000 }])

  const first = systemReceiptSummary(20000000, 6000000)
  assert.equal(first.last, false)
  assert.equal(first.summary.remaining, 14000000)

  const final = systemReceiptSummary(20000000, 20000000)
  assert.equal(final.last, true)
  assert.equal(final.summary.remaining, 0)
})
