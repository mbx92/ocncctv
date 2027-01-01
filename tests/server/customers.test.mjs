import { test } from 'node:test'
import assert from 'node:assert/strict'
import { customerHistory, findDuplicates, looksSame, matchesCustomer, summarizeCustomer } from '../../utils/customers.js'
import { parseCustomerBody } from '../../server/utils/customers.js'

const same = (a, b) => looksSame({ name: a }, { name: b })

test('nama mirip ditandai, nama berbeda tidak', () => {
  for (const [a, b] of [['Klinik Sehat', 'Klinik Sehat Denpasar'], ['Pak Budi', 'budi'], ['Vila Senja', 'Villa Senja'], ['CV Maju Jaya', 'Maju Jaya']]) assert.ok(same(a, b), `${a} / ${b}`)
  for (const [a, b] of [['Toko Utara Kuta', 'Toko Utara Sanur'], ['Vila Blok 1', 'Vila Blok 2']]) assert.ok(!same(a, b), `${a} / ${b}`)
  assert.ok(!same('Tono', 'Toni'), 'nama pendek harus persis')
  assert.ok(looksSame({ name: 'A', phone: '0812 0000 0001' }, { name: 'B', phone: '+62 812-0000-0001' }))
})

test('pasangan yang sudah dipastikan berbeda dan arsip tidak ditanyakan lagi', () => {
  const rows = [{ id: 2, name: 'Klinik Sehat Denpasar' }, { id: 1, name: 'Klinik Sehat' }]
  assert.deepEqual(findDuplicates(rows), [[1, 2]])
  assert.deepEqual(findDuplicates(rows, [{ aId: 1, bId: 2 }]), [])
  assert.deepEqual(findDuplicates([{ ...rows[0], archivedAt: 'x' }, rows[1]]), [])
})

test('pencarian lewat nama, nomor, dan pengirim transfer', () => {
  const c = { name: 'Klinik Sehat', contactName: 'dr. Ayu', phone: '0812 0000 0001', address: null, payerNames: ['NI PUTU CONTOH A'] }
  for (const q of ['', 'sehat', 'ayu', '081200', '+62 812', 'putu contoh']) assert.ok(matchesCustomer(c, q), q)
  for (const q of ['bengkel', '0899']) assert.ok(!matchesCustomer(c, q), q)
})

const empty = { rabs: [], projects: [], systemProjects: [], sales: [], downPayments: [], payments: [], subscriptions: [], invoices: [], devices: [] }

test('ringkasan: DP tidak dihitung dua kali, baris tagihan sama dengan jumlahnya', () => {
  const records = {
    ...empty,
    rabs: [{ id: 1, date: '2026-12-12', title: 'Kamera parkir', status: 'sent', totalSale: 2350000 }],
    projects: [{ id: 7, name: 'CCTV', status: 'done', date: '2026-10-05', revenue: 10000000 }, { id: 8, name: 'WiFi', status: 'waiting', date: '2026-12-02', revenue: 4000000 }],
    sales: [{ id: 3, projectId: 7, title: 'CCTV', date: '2026-10-06', paidAt: '2026-10-18', paymentStatus: 'paid', downPayment: 3000000, due: 7000000 }],
    downPayments: [{ id: 1, projectId: 7, date: '2026-10-01', amount: 3000000, title: 'CCTV' }, { id: 2, projectId: 8, date: '2026-12-03', amount: 1000000, title: 'WiFi' }],
    payments: [{ id: 5, projectId: 1, label: 'DP', title: 'Kasir', status: 'invoiced', amount: 500000, invoicedAt: '2026-11-01' }],
    subscriptions: [{ id: 4, name: 'Hosting', cycle: 'monthly', status: 'active', date: '2026-10-28', amount: 450000 }],
    invoices: [{ id: 9, subscriptionId: 4, status: 'unpaid', issueDate: '2026-12-10', title: 'Hosting', amount: 450000 }]
  }
  const s = summarizeCustomer(records)
  assert.equal(s.paid, 11000000)
  assert.equal(s.unpaid, 950000)
  assert.equal(s.waiting, 2350000)
  assert.equal(s.work, '2 proyek, 1 langganan')
  assert.ok(s.ongoing && s.waitingRab)
  assert.deepEqual([s.firstDate, s.lastDate], ['2026-10-01', '2026-12-12'])
  const bills = customerHistory(records).filter((r) => r.type === 'bill')
  const total = (tags) => bills.filter((r) => tags.includes(r.tag)).reduce((a, r) => a + r.amount, 0)
  assert.equal(total(['Lunas', 'Diterima']), s.paid)
  assert.equal(total(['Belum dibayar']), s.unpaid)
})

test('pelanggan dengan RAB draf saja, dan tanpa pekerjaan', () => {
  assert.equal(summarizeCustomer({ ...empty, rabs: [{ id: 1, date: '2026-11-01', title: 'x', status: 'draft', totalSale: 1 }] }).work, '1 RAB draf')
  const none = summarizeCustomer({ ...empty, eventCount: 1 })
  assert.deepEqual([none.work, none.paid, none.lastDate, none.recordCount], ['', 0, null, 1])
})

test('isian: nama wajib, pengirim ganda dibuang, ubah sebagian tidak mengosongkan', () => {
  assert.throws(() => parseCustomerBody({ name: '  ' }), /wajib/)
  const v = parseCustomerBody({ name: ' Klinik  Sehat ', payerNames: ['NI PUTU A', 'ni putu  a', ''] })
  assert.equal(v.nameKey, 'klinik sehat')
  assert.equal(v.payerNames.length, 1)
  assert.equal(v.contactName, null)
  assert.deepEqual(parseCustomerBody({ phone: '' }, { partial: true }), { phone: null })
})
