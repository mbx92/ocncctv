import { test } from 'node:test'
import assert from 'node:assert/strict'
import { projectPaymentStatus } from '../../utils/projectPayment.js'

const today = '2026-12-19'

test('status pembayaran proyek', () => {
  assert.equal(projectPaymentStatus({ today }).status, 'none')
  assert.equal(projectPaymentStatus({ downPaymentTotal: 2000000, today }).status, 'dp')
  const unpaid = projectPaymentStatus({ sales: [{ paymentStatus: 'unpaid', due: 3762000, dueDate: '2026-12-25' }], today })
  assert.deepEqual([unpaid.status, unpaid.due, unpaid.dueDate], ['unpaid', 3762000, '2026-12-25'])
  assert.equal(projectPaymentStatus({ sales: [{ paymentStatus: 'unpaid', due: 1, dueDate: '2026-12-01' }], today }).status, 'overdue')
  const paid = projectPaymentStatus({ sales: [{ paymentStatus: 'paid', due: 5000, paidAt: '2026-12-05' }], downPaymentTotal: 100, today })
  assert.deepEqual([paid.status, paid.due, paid.paidAt], ['paid', 0, '2026-12-05'])
})
