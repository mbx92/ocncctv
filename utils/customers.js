// Aturan pelanggan yang dipakai server dan halaman (dites di tests/server/customers.test.mjs).
import { rabStatusBadge, rabStatusLabel } from './rab.js'
import { normalizeProductStatus, productStatusClass, productStatusLabel } from './productStatus.js'
import { SUB_INVOICE_STATUSES, SUBSCRIPTION_STATUSES } from './subscriptions.js'
import { systemStageLabel } from './systemQuote.js'
import { accessKindLabel, handoverStatusClass, handoverStatusLabel } from './deviceAccess.js'

export const CUSTOMER_HISTORY_TABS = [
  { id: 'all', label: 'Semua' },
  { id: 'rab', label: 'RAB' },
  { id: 'project', label: 'Proyek' },
  { id: 'bill', label: 'Tagihan' },
  { id: 'subscription', label: 'Langganan' },
  { id: 'device', label: 'Perangkat' }
]
export const historyTypeLabel = Object.fromEntries(CUSTOMER_HISTORY_TABS.slice(1).map((t) => [t.id, t.label]))

/** "  Klinik  Sehat " dan "klinik sehat" adalah nama yang sama. */
export function customerNameKey(name) {
  return String(name || '').trim().toLowerCase().replace(/\s+/g, ' ')
}

/** Hanya angka, 08… dan +62 8… disamakan. */
export function phoneDigits(phone) {
  const digits = String(phone || '').replace(/\D/g, '')
  return digits.startsWith('62') ? `0${digits.slice(2)}` : digits
}

// Sapaan dan bentuk usaha tidak membedakan pelanggan.
const TITLES = new Set(['bli', 'pak', 'bapak', 'bu', 'ibu', 'mbk', 'mbak', 'mba', 'mas', 'bpk', 'ipar', 'cv', 'pt', 'ud', 'toko'])
const words = (name) => {
  const all = customerNameKey(name).replace(/[^\p{L}\p{N} ]/gu, ' ').split(/\s+/).filter(Boolean)
  const main = all.filter((w) => !TITLES.has(w))
  return main.length ? main : all
}

/** Beda paling banyak satu huruf (salah ketik). */
function nearlySame(a, b) {
  if (a === b) return true
  if (Math.min(a.length, b.length) < 5 || Math.abs(a.length - b.length) > 1) return false
  // Angka di nama adalah pembeda ("Vila Blok 1" dan "Vila Blok 2"), bukan salah ketik.
  if (/\d/.test(a + b)) return false
  let i = 0
  while (i < a.length && a[i] === b[i]) i++
  const rest = (s, n) => s.slice(i + n)
  return rest(a, 1) === rest(b, 1) || rest(a, 1) === rest(b, 0) || rest(a, 0) === rest(b, 1)
}

/** Dua data mungkin pelanggan yang sama: nama mirip, atau nomor WhatsApp sama. */
export function looksSame(a, b) {
  const pa = phoneDigits(a.phone)
  if (pa.length >= 9 && pa === phoneDigits(b.phone)) return true
  const [short, long] = [words(a.name), words(b.name)].sort((x, y) => x.length - y.length)
  if (nearlySame(short.join(' '), long.join(' '))) return true
  return short.join('').length >= 4 && short.every((w) => long.includes(w))
}

export function findDuplicates(customers, distinct = []) {
  const known = new Set(distinct.map((d) => `${d.aId}-${d.bId}`))
  const rows = [...customers].filter((c) => !c.archivedAt).sort((a, b) => a.id - b.id)
  const pairs = []
  rows.forEach((a, i) => {
    for (const b of rows.slice(i + 1)) {
      if (!known.has(`${a.id}-${b.id}`) && looksSame(a, b)) pairs.push([a.id, b.id])
    }
  })
  return pairs
}

/** Cocok dengan nama, kontak, alamat, nomor, atau nama pengirim transfer. */
export function matchesCustomer(c, query) {
  const q = customerNameKey(query)
  if (!q) return true
  const text = [c.name, c.contactName, c.address, ...(c.payerNames || [])].join(' ').toLowerCase()
  if (q.split(' ').every((w) => text.includes(w))) return true
  const digits = /^[\d\s+().-]+$/.test(q) ? phoneDigits(q) : ''
  return digits.length >= 3 && phoneDigits(c.phone).includes(digits)
}

const ongoingProject = (p) => normalizeProductStatus(p.status) !== 'done'
const ongoingSystem = (p) => ['deal', 'development', 'uat', 'handover'].includes(p.stage)
const openRab = (r) => ['sent', 'ready'].includes(r.status)
const draftRab = (r) => ['draft', 'open'].includes(r.status)
const sum = (rows, fn) => rows.reduce((total, r) => total + (fn(r) || 0), 0)
const paidBadge = 'bg-emerald-100 text-emerald-700'
const unpaidBadge = 'bg-amber-100 text-amber-700'

/**
 * Semua baris riwayat satu pelanggan, terbaru dulu.
 * records: { rabs, projects, systemProjects, sales, downPayments, payments, subscriptions, invoices, devices }
 */
export function customerHistory(records) {
  const rows = []
  const add = (type, id, row) => rows.push({ key: `${type}-${id}`, type, ...row })
  for (const r of records.rabs) {
    add('rab', r.id, { date: r.date, title: r.title, tag: rabStatusLabel[r.status] || r.status, badge: rabStatusBadge[r.status], amount: r.totalSale, to: `/rab/${r.id}` })
  }
  for (const p of records.projects) {
    const status = normalizeProductStatus(p.status)
    add('project', p.id, { date: p.date, title: p.name, tag: productStatusLabel[status], badge: productStatusClass(status), amount: p.revenue, to: `/projects/${p.id}` })
  }
  for (const p of records.systemProjects) {
    add('project', `system-${p.id}`, { date: p.date, title: p.name, tag: systemStageLabel(p.stage), badge: p.stage === 'maintenance' ? paidBadge : ongoingSystem(p) ? 'bg-sky-100 text-sky-800' : 'bg-ink-200 text-ink-700', amount: p.value, to: `/system-projects/${p.id}` })
  }
  for (const s of records.sales) {
    const paid = s.paymentStatus !== 'unpaid'
    // DP punya baris sendiri, jadi invoice hanya menampilkan sisanya.
    add('bill', `sale-${s.id}`, { date: (paid && s.paidAt) || s.date, title: `${s.downPayment ? 'Pelunasan' : 'Invoice'} ${s.title}`, tag: paid ? 'Lunas' : 'Belum dibayar', badge: paid ? paidBadge : unpaidBadge, amount: s.due, to: `/sales/${s.id}/invoice` })
  }
  for (const d of records.downPayments) {
    add('bill', `dp-${d.id}`, { date: d.date, title: `Uang muka ${d.title}`, tag: 'Diterima', badge: paidBadge, amount: d.amount, to: `/projects/${d.projectId}` })
  }
  for (const p of records.payments) {
    const paid = p.status === 'paid'
    add('bill', `term-${p.id}`, { date: (paid && p.paidAt) || p.invoicedAt || p.dueDate, title: `${p.label}, ${p.title}`, tag: paid ? 'Lunas' : 'Belum dibayar', badge: paid ? paidBadge : unpaidBadge, amount: p.amount, to: `/system-projects/${p.projectId}?tab=termin` })
  }
  for (const i of records.invoices) {
    const meta = SUB_INVOICE_STATUSES[i.status]
    add('bill', `sub-${i.id}`, { date: i.paidAt || i.issueDate, title: `Invoice ${i.title}`, tag: meta?.label || i.status, badge: meta?.badge, amount: i.amount, to: `/subscriptions/${i.subscriptionId}` })
  }
  for (const s of records.subscriptions) {
    const meta = SUBSCRIPTION_STATUSES[s.status]
    add('subscription', s.id, { date: s.date, title: `${s.name}, tiap ${s.cycle === 'yearly' ? 'tahun' : 'bulan'}`, tag: meta?.label || s.status, badge: meta?.badge, amount: s.amount, to: `/subscriptions/${s.id}` })
  }
  for (const d of records.devices) {
    const kinds = [...new Set(d.kinds.map((k) => accessKindLabel[k] || k))].join(', ')
    add('device', d.projectId, { date: d.date, title: `${d.kinds.length} akses ${d.title}: ${kinds}`, tag: handoverStatusLabel[d.status], badge: handoverStatusClass[d.status], amount: null, to: `/projects/${d.projectId}?tab=access` })
  }
  return rows.sort((a, b) => String(b.date || '').localeCompare(String(a.date || '')))
}

/** Uang, jumlah pekerjaan, dan keadaan terakhir satu pelanggan. */
export function summarizeCustomer(records) {
  const { rabs, projects, systemProjects, sales, downPayments, payments, invoices } = records
  const invoiced = new Set(sales.map((s) => s.projectId).filter(Boolean))
  const isPaid = (s) => s.paymentStatus !== 'unpaid'
  const paid =
    sum(sales, (s) => s.downPayment + (isPaid(s) ? s.due : 0)) +
    // DP yang belum dipotong di invoice.
    sum(downPayments.filter((d) => !invoiced.has(d.projectId)), (d) => d.amount) +
    sum(payments.filter((p) => p.status === 'paid'), (p) => p.amount) +
    sum(invoices.filter((i) => i.status === 'paid'), (i) => i.amount)
  const unpaid =
    sum(sales.filter((s) => !isPaid(s)), (s) => s.due) +
    sum(payments.filter((p) => p.status === 'invoiced'), (p) => p.amount) +
    sum(invoices.filter((i) => i.status === 'unpaid'), (i) => i.amount)
  const activeSubs = records.subscriptions.filter((s) => s.status !== 'ended')
  const parts = [
    projects.length && `${projects.length} proyek`,
    systemProjects.length && `${systemProjects.length} proyek sistem`,
    activeSubs.length && `${activeSubs.length} langganan`
  ].filter(Boolean)
  if (!parts.length && rabs.length) parts.push(`${rabs.length} RAB${rabs.every(draftRab) ? ' draf' : ''}`)
  const dates = customerHistory(records).map((r) => r.date).filter(Boolean)
  return {
    paid,
    unpaid,
    waiting: sum(rabs.filter(openRab), (r) => r.totalSale),
    work: parts.join(', '),
    ongoing: projects.some(ongoingProject) || systemProjects.some(ongoingSystem),
    waitingRab: rabs.some(openRab),
    firstDate: dates.at(-1) || null,
    lastDate: dates[0] || null,
    recordCount: rabs.length + projects.length + systemProjects.length + records.subscriptions.length + (records.eventCount || 0)
  }
}
