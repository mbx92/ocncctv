import { and, asc, eq, inArray, isNull, ne, or, sql } from 'drizzle-orm'
import { schema } from '../db/index.js'
import { localDateStr, toDateStr } from './dates.js'
import { sanitizeText } from './sanitizeText.js'
import { loadRabLines, withRabTotals } from './customOrders.js'
import { loadProjectFinanceMap } from './projectRevenue.js'
import { saleSettled } from './salePayment.js'
import { loadItemsBySub } from './subscriptionBilling.js'
import { itemsTotal } from '../../utils/subscriptions.js'
import { handoverState } from '../../utils/deviceAccess.js'
import { customerNameKey, findDuplicates } from '../../utils/customers.js'

const fail = (statusCode, statusMessage) => createError({ statusCode, statusMessage })
const clean = (value, max = 200) => sanitizeText(String(value ?? '')).slice(0, max).trim() || null

// Tabel yang menunjuk ke pelanggan. Invoice, kwitansi, dan akses ikut proyek atau RAB-nya.
const LINKED = {
  rab: schema.customOrders,
  proyek: schema.products,
  proyek_sistem: schema.systemProjects,
  langganan: schema.subscriptions,
  jadwal: schema.calendarEvents
}
export const CUSTOMER_LINK_TYPES = Object.keys(LINKED)

export function parseCustomerBody(body = {}, { partial = false } = {}) {
  const out = {}
  const has = (k) => !partial || body[k] !== undefined
  if (has('name')) {
    out.name = clean(body.name)
    if (!out.name) throw fail(400, 'Nama pelanggan wajib diisi')
    out.nameKey = customerNameKey(out.name)
  }
  if (has('contactName')) out.contactName = clean(body.contactName)
  if (has('phone')) out.phone = clean(body.phone, 50)
  if (has('address')) out.address = clean(body.address, 500)
  if (has('notes')) out.notes = clean(body.notes, 5000)
  if (has('payerNames')) {
    const names = (Array.isArray(body.payerNames) ? body.payerNames : []).map((n) => clean(n)).filter(Boolean)
    out.payerNames = [...new Map(names.map((n) => [customerNameKey(n), n])).values()].slice(0, 20)
  }
  if (body.archived !== undefined) out.archivedAt = body.archived ? new Date() : null
  return out
}

export async function getCustomerOr404(db, id) {
  const [row] = Number.isInteger(id) && id > 0 ? await db.select().from(schema.customers).where(eq(schema.customers.id, id)) : []
  if (!row) throw fail(404, 'Pelanggan tidak ditemukan')
  return row
}

export async function assertNameFree(db, nameKey, exceptId = 0) {
  const [row] = await db.select().from(schema.customers).where(and(eq(schema.customers.nameKey, nameKey), ne(schema.customers.id, exceptId)))
  if (row) throw fail(409, `Pelanggan "${row.name}" sudah ada${row.archivedAt ? ' di arsip' : ''}. Kalau orangnya berbeda, tambahkan pembeda di namanya, misalnya lokasinya.`)
}

/** Buat pelanggan baru, lalu hubungkan pekerjaan lama yang namanya sama persis. */
export async function insertCustomer(tx, values) {
  // onConflict: dua orang bisa menyimpan nama yang sama bersamaan.
  const [row] = await tx.insert(schema.customers).values(values).onConflictDoNothing().returning()
  if (!row) {
    const [same] = await tx.select().from(schema.customers).where(eq(schema.customers.nameKey, values.nameKey))
    return same
  }
  for (const table of Object.values(LINKED)) {
    await tx.update(table).set({ customerId: row.id }).where(and(
      isNull(table.customerId),
      sql`lower(regexp_replace(btrim(${table.customerName}), '\\s+', ' ', 'g')) = ${row.nameKey}`
    ))
  }
  return row
}

/**
 * Pelanggan untuk satu pekerjaan, dari { customerId, customerName }.
 * - customerId dipilih: nama dokumen mengikuti pelanggan, kecuali pelanggannya tidak berganti
 *   (nama di dokumen lama dipertahankan).
 * - hanya nama (tablet, form lama): dicocokkan dengan nama yang sama, atau dibuat baru.
 * - nama tidak berubah dan customerId tidak dikirim: hubungan lama dibiarkan.
 */
export async function resolveCustomer(tx, { customerId, customerName }, existing = null, { create = true } = {}) {
  const name = clean(customerName)
  const id = Number(customerId) || 0
  if (id) {
    const customer = await getCustomerOr404(tx, id)
    await unarchive(tx, customer)
    return { customerId: id, customerName: (existing?.customerId === id && existing.customerName) || customer.name }
  }
  if (!name) return { customerId: null, customerName: null }
  const nameKey = customerNameKey(name)
  if (customerId === undefined && existing && customerNameKey(existing.customerName) === nameKey) {
    return { customerId: existing.customerId ?? null, customerName: name }
  }
  const [same] = await tx.select().from(schema.customers).where(eq(schema.customers.nameKey, nameKey))
  if (same) await unarchive(tx, same)
  const customer = same || (create ? await insertCustomer(tx, { name, nameKey }) : null)
  return { customerId: customer?.id ?? null, customerName: name }
}

// Pelanggan arsip yang dapat pekerjaan baru kembali aktif.
async function unarchive(tx, customer) {
  if (customer.archivedAt) await tx.update(schema.customers).set({ archivedAt: null }).where(eq(schema.customers.id, customer.id))
}

/** Hubungkan pekerjaan lama ke pelanggan, termasuk pasangannya (RAB dan proyeknya). Nama di dokumen tidak berubah. */
export async function linkRecords(tx, customerId, records) {
  const ids = Object.fromEntries(CUSTOMER_LINK_TYPES.map((t) => [t, new Set()]))
  for (const r of records) {
    const id = Number(r?.id)
    if (!ids[r?.type] || !Number.isInteger(id) || id < 1) throw fail(400, 'Jenis atau ID pekerjaan tidak valid')
    ids[r.type].add(id)
  }
  for (const type of CUSTOMER_LINK_TYPES) {
    if (!ids[type].size) continue
    const found = await tx.select({ id: LINKED[type].id }).from(LINKED[type]).where(inArray(LINKED[type].id, [...ids[type]]))
    const missing = [...ids[type]].filter((id) => !found.some((f) => f.id === id))
    if (missing.length) throw fail(404, `Tidak ditemukan: ${type} ${missing.join(', ')}`)
  }
  const { customOrders: rab, calendarEvents: events, subscriptions: subs } = schema
  const pairs = ids.rab.size || ids.proyek.size
    ? await tx.select({ id: rab.id, projectId: rab.projectId }).from(rab).where(or(
      ids.rab.size ? inArray(rab.id, [...ids.rab]) : undefined,
      ids.proyek.size ? inArray(rab.projectId, [...ids.proyek]) : undefined
    ))
    : []
  for (const p of pairs) {
    ids.rab.add(p.id)
    if (p.projectId) ids.proyek.add(p.projectId)
  }
  const followers = async (table, column, source, target) => {
    if (!source.size) return
    for (const r of await tx.select({ id: table.id }).from(table).where(inArray(column, [...source]))) target.add(r.id)
  }
  await followers(events, events.customOrderId, ids.rab, ids.jadwal)
  await followers(events, events.productId, ids.proyek, ids.jadwal)
  await followers(subs, subs.projectId, ids.proyek_sistem, ids.langganan)
  const out = {}
  for (const type of CUSTOMER_LINK_TYPES) {
    if (ids[type].size) await tx.update(LINKED[type]).set({ customerId }).where(inArray(LINKED[type].id, [...ids[type]]))
    out[type] = [...ids[type]].sort((a, b) => a - b)
  }
  return out
}

/** Pindahkan semua pekerjaan `from` ke `keep`, lengkapi data yang kosong, lalu hapus `from`. */
export async function mergeCustomers(tx, keepId, fromId) {
  if (keepId === fromId) throw fail(400, 'Pilih dua pelanggan yang berbeda')
  // Urutan kunci tetap, supaya dua penggabungan bersamaan tidak saling menunggu.
  await tx.select({ id: schema.customers.id }).from(schema.customers).where(inArray(schema.customers.id, [keepId, fromId])).orderBy(asc(schema.customers.id)).for('update')
  const keep = await getCustomerOr404(tx, keepId)
  const from = await getCustomerOr404(tx, fromId)
  for (const table of Object.values(LINKED)) {
    await tx.update(table).set({ customerId: keepId }).where(eq(table.customerId, fromId))
  }
  const { payerNames } = parseCustomerBody({ payerNames: [...keep.payerNames, ...from.payerNames] }, { partial: true })
  const [row] = await tx.update(schema.customers).set({
    contactName: keep.contactName || from.contactName,
    phone: keep.phone || from.phone,
    address: keep.address || from.address,
    notes: [keep.notes, from.notes].filter(Boolean).join('\n') || null,
    payerNames,
    archivedAt: keep.archivedAt && from.archivedAt ? keep.archivedAt : null
  }).where(eq(schema.customers.id, keepId)).returning()
  await tx.delete(schema.customers).where(eq(schema.customers.id, fromId))
  return { customer: row, merged: from }
}

const day = (value) => (value instanceof Date ? localDateStr(value) : toDateStr(value) || null)

/** Map id pelanggan → bahan untuk customerHistory dan summarizeCustomer di utils/customers.js. */
export async function loadCustomerRecords(db, ids) {
  const map = new Map(ids.map((id) => [id, {
    rabs: [], projects: [], systemProjects: [], sales: [], downPayments: [], payments: [], subscriptions: [], invoices: [], devices: [], eventCount: 0
  }]))
  if (!ids.length) return map
  const of = (table) => db.select().from(table).where(inArray(table.customerId, ids))
  const [rabs, projects, systems, subs, events] = await Promise.all([
    of(schema.customOrders), of(schema.products), of(schema.systemProjects), of(schema.subscriptions), of(schema.calendarEvents)
  ])
  const byRab = new Map(rabs.map((r) => [r.id, r]))
  const byProject = new Map(projects.map((p) => [p.id, p]))
  const bySystem = new Map(systems.map((p) => [p.id, p]))
  const bySub = new Map(subs.map((s) => [s.id, s]))
  const within = (table, column, parents) => (parents.size ? db.select().from(table).where(inArray(column, [...parents.keys()])) : [])
  const { sales, projectDownPayments: dp, systemProjectPayments: terms, projectAccesses: acc, projectHandovers: ho, subscriptionInvoiceLines: il, subscriptionInvoices: inv } = schema

  const [lineMap, finance, directSales, rabSales, dps, termRows, accesses, handovers, itemMap, invoiceRows] = await Promise.all([
    loadRabLines(db, [...byRab.keys()]),
    loadProjectFinanceMap(db, schema, [...byProject.keys()]),
    within(sales, sales.productId, byProject),
    within(sales, sales.customOrderId, byRab),
    within(dp, dp.productId, byProject),
    within(terms, terms.projectId, bySystem),
    within(acc, acc.productId, byProject),
    within(ho, ho.productId, byProject),
    loadItemsBySub(db, [...bySub.keys()]),
    bySub.size
      ? db.select({ invoice: inv, subscriptionId: il.subscriptionId, amount: il.amount }).from(il).innerJoin(inv, eq(inv.id, il.invoiceId)).where(and(inArray(il.subscriptionId, [...bySub.keys()]), ne(inv.status, 'void')))
      : []
  ])

  for (const e of events) map.get(e.customerId).eventCount++
  for (const r of rabs) map.get(r.customerId).rabs.push({ id: r.id, date: r.date, title: r.title, status: r.status, totalSale: withRabTotals(r, lineMap.get(r.id) || []).totalSale })
  for (const p of projects) {
    map.get(p.customerId).projects.push({
      id: p.id, name: p.name, status: p.status,
      date: p.completedAt || p.startedAt || p.plannedStartDate || day(p.createdAt),
      revenue: finance.get(p.id)?.summary?.revenue || Math.max(Number(p.erpTotalValue) || 0, 0)
    })
  }
  for (const p of systems) {
    const total = termRows.filter((t) => t.projectId === p.id).reduce((a, t) => a + t.amount, 0)
    map.get(p.customerId).systemProjects.push({ id: p.id, name: p.name, stage: p.stage, date: p.handoverAt || p.startedAt || day(p.createdAt), value: total || p.estimatedValue || 0 })
  }
  // Invoice proyek ikut pelanggan proyeknya; invoice RAB lama tanpa proyek ikut pelanggan RAB.
  for (const s of new Map([...rabSales, ...directSales].map((row) => [row.id, row])).values()) {
    const project = byProject.get(s.productId)
    const owner = project || (s.productId ? null : byRab.get(s.customOrderId))
    if (!owner) continue
    const { downPayment, due } = saleSettled(s)
    map.get(owner.customerId).sales.push({ id: s.id, projectId: s.productId, date: s.date, paidAt: s.paidAt, paymentStatus: s.paymentStatus, title: project?.name || owner.title, downPayment, due })
  }
  for (const d of dps) {
    const p = byProject.get(d.productId)
    map.get(p.customerId).downPayments.push({ id: d.id, projectId: p.id, date: d.date, amount: d.amount, title: p.name })
  }
  for (const t of termRows) {
    if (!['invoiced', 'paid'].includes(t.status)) continue
    const p = bySystem.get(t.projectId)
    map.get(p.customerId).payments.push({ id: t.id, projectId: p.id, label: t.label, title: p.name, status: t.status, amount: t.amount, invoicedAt: t.invoicedAt, paidAt: t.paidAt, dueDate: t.dueDate })
  }
  for (const s of subs) {
    map.get(s.customerId).subscriptions.push({ id: s.id, name: s.name, cycle: s.cycle, status: s.status, date: s.anchorDate, amount: itemsTotal(itemMap.get(s.id)) })
  }
  // Satu invoice bisa memuat beberapa langganan: jumlahkan hanya milik pelanggan ini.
  for (const row of invoiceRows) {
    const sub = bySub.get(row.subscriptionId)
    const list = map.get(sub.customerId).invoices
    const found = list.find((i) => i.id === row.invoice.id)
    if (found) found.amount += row.amount
    else list.push({ id: row.invoice.id, status: row.invoice.status, issueDate: row.invoice.issueDate, paidAt: row.invoice.paidAt, title: sub.name, subscriptionId: sub.id, amount: row.amount })
  }
  for (const p of projects) {
    const mine = accesses.filter((a) => a.productId === p.id)
    if (!mine.length) continue
    const state = handoverState(mine, handovers.filter((h) => h.productId === p.id))
    map.get(p.customerId).devices.push({
      projectId: p.id, title: p.name, kinds: mine.map((a) => a.kind), status: state.status,
      date: day(state.latest?.signedAt || mine.map((a) => a.createdAt).sort((a, b) => b - a)[0])
    })
  }
  return map
}

export async function listDuplicates(db, customers) {
  return findDuplicates(customers, await db.select().from(schema.customerDistinct))
}
