import { listServers } from './traefikServers.js'
import { and, asc, desc, eq, gte, inArray, like, lte, ne, sql } from 'drizzle-orm'
import { useDb, schema } from '../db/index.js'
import { getSettings } from './settings.js'
import { localDateStr } from './dates.js'
import { terbilangRupiah } from './terbilang.js'
import { resolveOfficialInvoiceCopy } from './invoiceOfficial.js'
import { PAYMENT_METHOD_LABEL } from './systemExecution.js'
import {
  periodsToBill, periodRange, periodDueDate, customerKey, itemsTotal, reviewDueOn,
  addDays, diffDays, REMIND_BEFORE_DAYS, REMIND_AFTER_DAYS, cycleLabel
} from '../../utils/subscriptions.js'


function text(v, max = 2000) {
  const s = String(v ?? '').replace(/\r\n/g, '\n').trim()
  return s ? s.slice(0, max) : null
}
const isYmd = (v) => /^\d{4}-\d{2}-\d{2}$/.test(String(v || ''))

export function parseItems(raw) {
  const items = (Array.isArray(raw) ? raw : [])
    .map((it, i) => ({
      name: text(it.name, 200),
      description: text(it.description, 500),
      amount: Math.max(Math.round(Number(it.amount) || 0), 0),
      costAmount: Math.max(Math.round(Number(it.costAmount) || 0), 0),
      sortOrder: i
    }))
    .filter((it) => it.name)
  if (!items.length) throw createError({ statusCode: 400, statusMessage: 'Isi minimal satu item langganan' })
  return items
}

export function plainItems(items) {
  return (items || []).map(({ name, description, amount, costAmount }) => ({ name, description: description || null, amount, costAmount: costAmount || 0 }))
}

export async function getSubscriptionOr404(db, id) {
  const [row] = await db.select().from(schema.subscriptions).where(eq(schema.subscriptions.id, id))
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Langganan tidak ditemukan' })
  return row
}

export async function loadItemsBySub(db, ids) {
  const map = new Map(ids.map((id) => [id, []]))
  if (!ids.length) return map
  const rows = await db.select().from(schema.subscriptionItems)
    .where(inArray(schema.subscriptionItems.subscriptionId, ids))
    .orderBy(asc(schema.subscriptionItems.sortOrder), asc(schema.subscriptionItems.id))
  for (const r of rows) map.get(r.subscriptionId).push(r)
  return map
}

export async function replaceItems(tx, subscriptionId, items) {
  await tx.delete(schema.subscriptionItems).where(eq(schema.subscriptionItems.subscriptionId, subscriptionId))
  if (items.length) await tx.insert(schema.subscriptionItems).values(items.map((it, i) => ({ ...it, sortOrder: i, subscriptionId })))
}

// ---------- Nomor ----------

const SUB_INVOICE_LOCK = 81_2613
const BILLING_LOCK = 81_2614

export async function allocateSubInvoiceNumber(tx, dateYmd) {
  await tx.execute(sql`select pg_advisory_xact_lock(${SUB_INVOICE_LOCK})`)
  const prefix = `INVL-${String(dateYmd).slice(0, 7).replace('-', '')}-`
  const rows = await tx.select({ n: schema.subscriptionInvoices.number }).from(schema.subscriptionInvoices)
    .where(like(schema.subscriptionInvoices.number, `${prefix}%`))
  let max = 0
  for (const r of rows) {
    const n = Number(String(r.n).slice(prefix.length))
    if (Number.isFinite(n) && n > max) max = n
  }
  return `${prefix}${String(max + 1).padStart(4, '0')}`
}

// ---------- Penagihan ----------

// Buat invoice H-7 untuk semua langganan aktif (atau yang dipilih). Periode beberapa
// langganan milik klien yang sama dengan jatuh tempo sama digabung ke satu invoice;
// kalau invoice klien itu untuk tanggal tersebut sudah ada dan belum dibayar, baris ditambahkan.
export async function runSubscriptionBilling({ today = localDateStr(), subscriptionIds = null } = {}) {
  const db = useDb()
  return db.transaction(async (tx) => {
    await tx.execute(sql`select pg_advisory_xact_lock(${BILLING_LOCK})`)
    const conds = [eq(schema.subscriptions.status, 'active')]
    if (subscriptionIds?.length) conds.push(inArray(schema.subscriptions.id, subscriptionIds))
    const subs = await tx.select().from(schema.subscriptions).where(and(...conds))
    if (!subs.length) return { today, invoices: 0, lines: 0, created: [] }
    const itemsMap = await loadItemsBySub(tx, subs.map((s) => s.id))
    const pendingChanges = await tx.select().from(schema.subscriptionRateChanges)
      .where(and(inArray(schema.subscriptionRateChanges.subscriptionId, subs.map((s) => s.id)), eq(schema.subscriptionRateChanges.status, 'scheduled')))
      .orderBy(asc(schema.subscriptionRateChanges.effectiveFrom))

    const groups = new Map() // `${key}|${due}` → { key, customerName, due, lines[] }
    for (const sub of subs) {
      const idxs = periodsToBill({ anchor: sub.anchorDate, cycle: sub.cycle, billed: sub.periodsBilled, today, until: sub.endDate })
      if (!idxs.length) continue
      let items = itemsMap.get(sub.id) || []
      for (const idx of idxs) {
        const range = periodRange(sub.anchorDate, sub.cycle, idx)
        // Terapkan perubahan tarif yang berlaku mulai periode ini.
        for (const ch of pendingChanges.filter((c) => c.subscriptionId === sub.id && c.status === 'scheduled' && c.effectiveFrom <= range.start)) {
          items = ch.newItems.map((it, i) => ({ ...it, sortOrder: i }))
          await replaceItems(tx, sub.id, items.map(({ name, description, amount, costAmount, sortOrder }) => ({ name, description, amount, costAmount: costAmount || 0, sortOrder })))
          await tx.update(schema.subscriptionRateChanges).set({ status: 'applied', appliedAt: new Date() }).where(eq(schema.subscriptionRateChanges.id, ch.id))
          ch.status = 'applied'
        }
        if (!items.length) continue
        const key = customerKey(sub.customerName)
        const gk = `${key}|${range.start}`
        if (!groups.has(gk)) groups.set(gk, { key, customerName: sub.customerName, due: range.start, lines: [] })
        const g = groups.get(gk)
        items.forEach((it) => g.lines.push({
          subscriptionId: sub.id,
          periodIndex: idx,
          periodStart: range.start,
          periodEnd: range.end,
          name: it.name,
          description: sub.name,
          amount: it.amount
        }))
      }
      await tx.update(schema.subscriptions)
        .set({ periodsBilled: idxs[idxs.length - 1] + 1, updatedAt: new Date() })
        .where(eq(schema.subscriptions.id, sub.id))
    }

    const created = []
    let lineCount = 0
    for (const g of groups.values()) {
      const [existing] = await tx.select().from(schema.subscriptionInvoices).where(and(
        eq(schema.subscriptionInvoices.customerKey, g.key),
        eq(schema.subscriptionInvoices.dueDate, g.due),
        eq(schema.subscriptionInvoices.status, 'unpaid')
      )).limit(1)
      let invoice = existing
      if (!invoice) {
        const number = await allocateSubInvoiceNumber(tx, today)
        ;[invoice] = await tx.insert(schema.subscriptionInvoices).values({
          number, customerKey: g.key, customerName: g.customerName, issueDate: today, dueDate: g.due, total: 0
        }).returning()
        created.push(invoice.number)
      }
      const [{ n }] = await tx.select({ n: sql`count(*)::int` }).from(schema.subscriptionInvoiceLines).where(eq(schema.subscriptionInvoiceLines.invoiceId, invoice.id))
      await tx.insert(schema.subscriptionInvoiceLines).values(g.lines.map((l, i) => ({ ...l, invoiceId: invoice.id, sortOrder: n + i })))
      lineCount += g.lines.length
      await tx.update(schema.subscriptionInvoices)
        .set({ total: sql`(select coalesce(sum(amount),0) from subscription_invoice_lines where invoice_id = ${invoice.id})` })
        .where(eq(schema.subscriptionInvoices.id, invoice.id))
    }
    return { today, invoices: groups.size, lines: lineCount, created }
  })
}

export async function runSubscriptionBillingQuietly(reason) {
  try {
    const r = await runSubscriptionBilling()
    if (r.invoices) console.log(`[OCN] Tagihan langganan (${reason}): ${r.invoices} invoice, ${r.lines} baris`)
    return r
  } catch (e) {
    console.error(`[OCN] Tagihan langganan gagal (${reason}):`, e.statusMessage || e.message || e)
    return null
  }
}

// ---------- Dari proyek (BAST) ----------

export async function createSubscriptionFromProject(tx, project, { anchorDate, items }) {
  const [quote] = await tx.select().from(schema.systemQuotes)
    .where(and(eq(schema.systemQuotes.projectId, project.id), eq(schema.systemQuotes.status, 'approved')))
    .orderBy(desc(schema.systemQuotes.version)).limit(1)
  let list = items
  if (!list) {
    if (!quote) return null
    list = (await tx.select().from(schema.systemQuoteRecurringItems).where(eq(schema.systemQuoteRecurringItems.quoteId, quote.id))
      .orderBy(asc(schema.systemQuoteRecurringItems.sortOrder)))
      .map((r, i) => ({ name: r.name, description: r.description, amount: r.amount, costAmount: r.costAmount, sortOrder: i }))
  }
  if (!list.length) return null
  const [sub] = await tx.insert(schema.subscriptions).values({
    projectId: project.id,
    name: `Pemeliharaan ${project.name}`.slice(0, 200),
    customerName: project.customerName,
    customerId: project.customerId,
    customerContact: project.customerContact,
    cycle: quote?.recurringCycle || 'monthly',
    anchorDate
  }).returning()
  await replaceItems(tx, sub.id, list)
  return sub
}

// ---------- Ringkasan & detail ----------

export function presentSubscription(sub, items, today = localDateStr()) {
  const amount = itemsTotal(items)
  const next = sub.status === 'ended' ? null : periodDueDate(sub.anchorDate, sub.cycle, sub.periodsBilled)
  return {
    ...sub,
    items,
    amount,
    cost: items.reduce((s, i) => s + (i.costAmount || 0), 0),
    nextDueDate: next && (!sub.endDate || next <= sub.endDate) ? next : null,
    review: sub.status === 'active' ? reviewDueOn(sub.anchorDate, today) : null
  }
}

export async function loadSubscriptionDetail(db, id) {
  const sub = await getSubscriptionOr404(db, id)
  const items = (await loadItemsBySub(db, [id])).get(id)
  const [changes, lines, project] = await Promise.all([
    db.select().from(schema.subscriptionRateChanges).where(eq(schema.subscriptionRateChanges.subscriptionId, id))
      .orderBy(desc(schema.subscriptionRateChanges.effectiveFrom), desc(schema.subscriptionRateChanges.id)),
    db.select({
      id: schema.subscriptionInvoiceLines.id,
      periodIndex: schema.subscriptionInvoiceLines.periodIndex,
      periodStart: schema.subscriptionInvoiceLines.periodStart,
      periodEnd: schema.subscriptionInvoiceLines.periodEnd,
      name: schema.subscriptionInvoiceLines.name,
      amount: schema.subscriptionInvoiceLines.amount,
      invoiceId: schema.subscriptionInvoices.id,
      invoiceNumber: schema.subscriptionInvoices.number,
      invoiceStatus: schema.subscriptionInvoices.status,
      invoiceTotal: schema.subscriptionInvoices.total,
      receiptNumber: schema.subscriptionInvoices.receiptNumber,
      dueDate: schema.subscriptionInvoices.dueDate,
      paidAt: schema.subscriptionInvoices.paidAt
    })
      .from(schema.subscriptionInvoiceLines)
      .innerJoin(schema.subscriptionInvoices, eq(schema.subscriptionInvoices.id, schema.subscriptionInvoiceLines.invoiceId))
      .where(eq(schema.subscriptionInvoiceLines.subscriptionId, id))
      .orderBy(desc(schema.subscriptionInvoiceLines.periodIndex), asc(schema.subscriptionInvoiceLines.sortOrder)),
    sub.projectId
      ? db.select({ id: schema.systemProjects.id, name: schema.systemProjects.name, handoverAt: schema.systemProjects.handoverAt }).from(schema.systemProjects).where(eq(schema.systemProjects.id, sub.projectId)).then((r) => r[0] || null)
      : null
  ])
  // Satukan baris per periode.
  const periods = []
  for (const l of lines) {
    let p = periods.find((x) => x.periodIndex === l.periodIndex && x.invoiceId === l.invoiceId)
    if (!p) {
      p = { periodIndex: l.periodIndex, periodStart: l.periodStart, periodEnd: l.periodEnd, invoiceId: l.invoiceId, invoiceNumber: l.invoiceNumber, invoiceStatus: l.invoiceStatus, invoiceTotal: l.invoiceTotal, receiptNumber: l.receiptNumber, dueDate: l.dueDate, paidAt: l.paidAt, amount: 0 }
      periods.push(p)
    }
    p.amount += l.amount
  }
  return { ...presentSubscription(sub, items), project, rateChanges: changes, periods }
}

// ---------- Dokumen klien ----------

function businessOf(settings, footer) {
  return {
    name: settings.invoiceBusinessName || 'OCN',
    address: settings.invoiceAddress || null,
    phone: settings.invoicePhone || null,
    design: settings.docDesign,
    footer: footer || null
  }
}

export async function getSubInvoiceOr404(db, id) {
  const [row] = await db.select().from(schema.subscriptionInvoices).where(eq(schema.subscriptionInvoices.id, id))
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Invoice langganan tidak ditemukan' })
  return row
}

export async function subInvoicePayload(db, invoiceId) {
  const inv = await getSubInvoiceOr404(db, invoiceId)
  if (inv.status === 'void') throw createError({ statusCode: 404, statusMessage: 'Invoice ini sudah dibatalkan' })
  const lines = await db.select().from(schema.subscriptionInvoiceLines).where(eq(schema.subscriptionInvoiceLines.invoiceId, invoiceId))
    .orderBy(asc(schema.subscriptionInvoiceLines.sortOrder), asc(schema.subscriptionInvoiceLines.id))
  const settings = await getSettings()
  const businessName = settings.invoiceBusinessName || 'OCN'
  const sections = []
  for (const l of lines) {
    const title = `${l.description || 'Langganan'} · periode ${l.periodStart} s/d ${l.periodEnd}`
    let s = sections.find((x) => x.key === `${l.subscriptionId}|${l.periodIndex}`)
    if (!s) {
      s = { key: `${l.subscriptionId}|${l.periodIndex}`, title, periodStart: l.periodStart, periodEnd: l.periodEnd, subscription: l.description, items: [] }
      sections.push(s)
    }
    s.items.push({ name: l.name, amount: l.amount })
  }
  return {
    invoiceNumber: inv.number,
    date: inv.issueDate,
    dueDate: inv.dueDate,
    paid: inv.status === 'paid',
    paidAt: inv.paidAt,
    methodLabel: PAYMENT_METHOD_LABEL[inv.paidMethod] || null,
    receiptNumber: inv.receiptNumber,
    customerName: inv.customerName,
    total: inv.total,
    sections: sections.map(({ key: _k, ...s }) => s),
    official: resolveOfficialInvoiceCopy(settings, {
      title: 'layanan berlangganan', customerName: inv.customerName, businessName, jobTypeLabel: '', quoteNumber: inv.number
    }),
    city: String(settings.receiptCity || '').trim() || 'Denpasar',
    business: businessOf(settings, settings.invoiceFooter)
  }
}

export async function subReceiptPayload(db, invoiceId) {
  const inv = await getSubInvoiceOr404(db, invoiceId)
  if (inv.status !== 'paid' || !inv.receiptNumber) throw createError({ statusCode: 400, statusMessage: 'Invoice belum dibayar' })
  const lines = await db.select({ description: schema.subscriptionInvoiceLines.description, periodStart: schema.subscriptionInvoiceLines.periodStart, periodEnd: schema.subscriptionInvoiceLines.periodEnd })
    .from(schema.subscriptionInvoiceLines).where(eq(schema.subscriptionInvoiceLines.invoiceId, invoiceId))
  const settings = await getSettings()
  const businessName = settings.invoiceBusinessName || 'OCN'
  const names = [...new Set(lines.map((l) => l.description).filter(Boolean))]
  const first = lines[0]
  return {
    id: inv.id,
    number: inv.receiptNumber,
    kind: 'settlement',
    kindLabel: 'LANGGANAN',
    issuedAt: inv.paidAt,
    voided: false,
    stamp: { text: 'LUNAS', color: '#B42318' },
    productId: null,
    projectName: names.join(', '),
    business: { name: businessName, address: settings.invoiceAddress || null, phone: settings.invoicePhone || null, design: settings.docDesign },
    from: inv.customerName,
    amount: inv.total,
    amountWords: terbilangRupiah(inv.total),
    purpose: `${names.join(', ') || 'Langganan'}${first ? ` · periode ${first.periodStart} s/d ${first.periodEnd}` : ''} (invoice ${inv.number})`,
    method: PAYMENT_METHOD_LABEL[inv.paidMethod] || '-',
    summaryTitle: 'RINGKASAN INVOICE',
    summary: {
      rows: [
        { label: 'Total invoice', value: inv.total },
        { label: 'Dibayar', value: inv.total },
        { label: 'Sisa tagihan', value: 0, strong: true }
      ],
      remaining: 0
    },
    city: String(settings.receiptCity || '').trim() || 'Denpasar',
    signer: String(settings.invoiceOfficialSigner || settings.quoteOfficialSigner || '').trim() || businessName,
    footer: 'Kwitansi ini sah sebagai bukti pembayaran dan diterbitkan oleh sistem OCN.'
  }
}

export async function noticePayload(db, changeId) {
  const [ch] = await db.select().from(schema.subscriptionRateChanges).where(eq(schema.subscriptionRateChanges.id, changeId))
  if (!ch || ch.status === 'cancelled') throw createError({ statusCode: 404, statusMessage: 'Pemberitahuan tidak ditemukan' })
  const sub = await getSubscriptionOr404(db, ch.subscriptionId)
  const settings = await getSettings()
  return {
    number: `PTF/${String(ch.noticeDate).slice(0, 7).replace('-', '')}/${String(ch.id).padStart(4, '0')}`,
    date: ch.noticeDate,
    effectiveFrom: ch.effectiveFrom,
    customerName: sub.customerName,
    subscriptionName: sub.name,
    cycle: sub.cycle,
    oldItems: plainItems(ch.oldItems).map(({ name, amount }) => ({ name, amount })),
    newItems: plainItems(ch.newItems).map(({ name, amount }) => ({ name, amount })),
    oldAmount: ch.oldAmount,
    newAmount: ch.newAmount,
    reason: ch.reason,
    city: String(settings.receiptCity || '').trim() || 'Denpasar',
    official: { signOff: settings.quoteOfficialSignOff, signer: settings.quoteOfficialSigner || settings.invoiceOfficialSigner, signHint: settings.quoteOfficialSignHint },
    business: businessOf(settings, settings.invoiceFooter)
  }
}

// ---------- Pengingat ----------

export async function subscriptionReminderItems(db, today = localDateStr()) {
  const items = []
  const unpaid = await db.select().from(schema.subscriptionInvoices)
    .where(and(eq(schema.subscriptionInvoices.status, 'unpaid'), lte(schema.subscriptionInvoices.dueDate, addDays(today, REMIND_BEFORE_DAYS))))
  for (const inv of unpaid) {
    const d = diffDays(today, inv.dueDate)
    const body = [inv.number, inv.customerName, `Rp ${String(inv.total).replace(/\B(?=(\d{3})+(?!\d))/g, '.')}`].join(' · ')
    if (d === REMIND_BEFORE_DAYS) {
      items.push({ id: `subinv-due:${inv.id}`, kind: 'sub_invoice_due', entityId: inv.id, tag: `subinv:${inv.id}:due`, title: `Langganan jatuh tempo ${REMIND_BEFORE_DAYS} hari lagi`, body, url: '/subscriptions?tab=tagihan', day: today, urgent: false })
    } else if (d === -REMIND_AFTER_DAYS) {
      items.push({ id: `subinv-late:${inv.id}`, kind: 'sub_invoice_late', entityId: inv.id, tag: `subinv:${inv.id}:late`, title: 'Tagihan langganan lewat jatuh tempo', body, url: '/subscriptions?tab=tagihan', day: today, urgent: true })
    }
  }
  const fresh = await db.select().from(schema.subscriptionInvoices)
    .where(and(eq(schema.subscriptionInvoices.issueDate, today), ne(schema.subscriptionInvoices.status, 'void')))
  for (const inv of fresh) {
    items.push({ id: `subinv-new:${inv.id}`, kind: 'sub_invoice_new', entityId: inv.id, tag: `subinv:${inv.id}:new`, title: 'Invoice langganan dibuat — kirim ke klien', body: `${inv.number} · ${inv.customerName} · jatuh tempo ${inv.dueDate}`, url: '/subscriptions?tab=tagihan', day: today, urgent: false })
  }
  const subs = await db.select().from(schema.subscriptions).where(eq(schema.subscriptions.status, 'active'))
  for (const s of subs) {
    const r = reviewDueOn(s.anchorDate, today)
    if (r && r.reviewDate === today) {
      items.push({ id: `sub-review:${s.id}`, kind: 'sub_review', entityId: s.id, tag: `sub:${s.id}:review`, title: 'Review tarif langganan (H-45)', body: `${s.name} · ${s.customerName} · ulang tahun kontrak ${r.anniversary}. Kirim surat pemberitahuan ≥ 30 hari sebelum berlaku.`, url: `/subscriptions/${s.id}`, day: today, urgent: false })
    }
  }
  // Kejadian blokir otomatis hari ini (Coolify). Tindakan manual tidak perlu push.
  const SERVICE_TITLES = {
    warn: 'Peringatan: layanan klien akan ditangguhkan',
    suspend: 'Layanan klien ditangguhkan otomatis',
    resume: 'Layanan klien aktif lagi',
    simulate: 'Mode uji: layanan ini seharusnya ditangguhkan',
    error: 'Coolify gagal — perlu dicek'
  }
  const events = await db.select({
    action: schema.subscriptionServiceLogs.action,
    detail: schema.subscriptionServiceLogs.detail,
    subscriptionId: schema.subscriptionServiceLogs.subscriptionId,
    customerName: schema.subscriptions.customerName
  })
    .from(schema.subscriptionServiceLogs)
    .innerJoin(schema.subscriptions, eq(schema.subscriptions.id, schema.subscriptionServiceLogs.subscriptionId))
    .where(and(eq(schema.subscriptionServiceLogs.actor, 'Sistem'), gte(schema.subscriptionServiceLogs.createdAt, new Date(`${today}T00:00:00`))))
  const seen = new Set()
  for (const e of events) {
    const key = `${e.action}:${e.subscriptionId}`
    if (seen.has(key)) continue
    seen.add(key)
    items.push({ id: `sub-service-${key}`, kind: `sub_service_${e.action}`, entityId: e.subscriptionId, tag: `sub:${e.subscriptionId}:${e.action}`, title: SERVICE_TITLES[e.action] || 'Layanan langganan', body: `${e.customerName} · ${e.detail}`, url: `/subscriptions/${e.subscriptionId}?tab=server`, day: today, urgent: e.action !== 'resume' })
  }
  for (const s of await listServers(db)) {
    if (s.status !== 'down') continue
    items.push({ id: `coolify-server-${s.id}`, kind: 'coolify_server_down', entityId: s.id, tag: `coolify-server:${s.id}`, title: `Traefik di ${s.name} terputus`, body: 'Penangguhan dan pengaktifan kembali belum berlaku di server ini.', url: '/settings?tab=integrasi', day: today, urgent: true })
  }
  return items
}

export { cycleLabel }
