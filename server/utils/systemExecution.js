import { and, asc, desc, eq, gt, isNotNull, like, sql } from 'drizzle-orm'
import { useDb, schema } from '../db/index.js'
import { getSettings } from './settings.js'
import { terbilangRupiah } from './terbilang.js'
import { resolveOfficialQuoteCopy } from './quoteOfficial.js'
import { resolveOfficialInvoiceCopy } from './invoiceOfficial.js'
import { allocateReceiptNumber } from './receipts.js'
import { clampShareTtlDays, newShareToken } from './invoice.js'
import { getProjectOr404, loadQuoteFull, systemQuoteTotals, loadQuoteChildren } from './systemProjects.js'
import { systemProgress, systemPaymentSummary, systemReceiptSummary } from '../../utils/systemExecution.js'

export const PAYMENT_METHOD_LABEL = { transfer: 'Transfer', cash: 'Tunai', other: 'Lainnya' }

export function todayYmd() {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

export function ymdOrToday(value) {
  const s = String(value || '').trim()
  return /^\d{4}-\d{2}-\d{2}$/.test(s) ? s : todayYmd()
}

// ---------- Nomor invoice: INVS-YYYYMM-NNNN (terpisah dari invoice penjualan) ----------

const SYSTEM_INVOICE_LOCK = 81_2612

export async function allocateSystemInvoiceNumber(tx, dateYmd) {
  await tx.execute(sql`select pg_advisory_xact_lock(${SYSTEM_INVOICE_LOCK})`)
  const ym = String(dateYmd).slice(0, 7).replace('-', '')
  const prefix = `INVS-${ym}-`
  const rows = await tx
    .select({ n: schema.systemProjectPayments.invoiceNumber })
    .from(schema.systemProjectPayments)
    .where(like(schema.systemProjectPayments.invoiceNumber, `${prefix}%`))
  // Nomor invoice yang dibatalkan tidak dipakai lagi.
  const voided = await tx
    .select({ n: schema.systemVoidedInvoices.invoiceNumber })
    .from(schema.systemVoidedInvoices)
    .where(like(schema.systemVoidedInvoices.invoiceNumber, `${prefix}%`))
  let max = 0
  for (const r of [...rows, ...voided]) {
    const n = Number(String(r.n).slice(prefix.length))
    if (Number.isFinite(n) && n > max) max = n
  }
  return `${prefix}${String(max + 1).padStart(4, '0')}`
}

// ---------- Kontrak ----------

export async function approvedQuoteFor(db, projectId) {
  const [quote] = await db
    .select()
    .from(schema.systemQuotes)
    .where(and(eq(schema.systemQuotes.projectId, projectId), eq(schema.systemQuotes.status, 'approved')))
    .orderBy(desc(schema.systemQuotes.version))
    .limit(1)
  return quote || null
}

// Buat kontrak dari penawaran disetujui: salin modul (untuk progres) & termin (untuk tagihan).
export async function createContract(tx, project, body, rounding) {
  const quote = await approvedQuoteFor(tx, project.id)
  if (!quote) throw createError({ statusCode: 400, statusMessage: 'Belum ada penawaran yang disetujui' })
  const [existing] = await tx
    .select({ id: schema.systemProjectPayments.id })
    .from(schema.systemProjectPayments)
    .where(and(eq(schema.systemProjectPayments.projectId, project.id), isNotNull(schema.systemProjectPayments.quoteId)))
    .limit(1)
  if (existing) throw createError({ statusCode: 409, statusMessage: 'Kontrak sudah dibuat untuk proyek ini' })

  const full = await loadQuoteFull(tx, quote, rounding)
  const { totals } = full
  if (full.terms.length) {
    await tx.insert(schema.systemProjectPayments).values(full.terms.map((t, i) => ({
      projectId: project.id,
      quoteId: quote.id,
      label: t.label,
      trigger: t.trigger,
      percent: t.percent,
      amount: totals.termAmounts[i],
      sortOrder: i
    })))
  } else {
    await tx.insert(schema.systemProjectPayments).values({
      projectId: project.id, quoteId: quote.id, label: 'Pembayaran penuh', amount: totals.total, percent: 100, sortOrder: 0
    })
  }
  if (full.modules.length) {
    await tx.insert(schema.systemProjectModules).values(full.modules.map((m, i) => ({
      projectId: project.id,
      name: m.name,
      description: m.description,
      price: totals.modules[i].price,
      days: totals.modules[i].days,
      sortOrder: i
    })))
  }
  const contractNumber = String(body.contractNumber || '').trim() || project.contractNumber || `KTR/${quote.number}`
  const patch = {
    contractNumber,
    startedAt: /^\d{4}-\d{2}-\d{2}$/.test(body.startedAt || '') ? body.startedAt : project.startedAt || todayYmd(),
    targetHandoverAt: /^\d{4}-\d{2}-\d{2}$/.test(body.targetHandoverAt || '') ? body.targetHandoverAt : project.targetHandoverAt,
    updatedAt: new Date()
  }
  if (['prospect', 'quote', 'deal'].includes(project.stage)) patch.stage = 'development'
  await tx.update(schema.systemProjects).set(patch).where(eq(schema.systemProjects.id, project.id))
  return { quote, contractNumber }
}

// ---------- Pelaksanaan: termin, modul, CR, biaya, dokumen ----------

export async function loadExecution(db, projectId, rounding = 0) {
  const [payments, modules, changeRequests, documents, expenses, approved] = await Promise.all([
    db.select().from(schema.systemProjectPayments).where(eq(schema.systemProjectPayments.projectId, projectId))
      .orderBy(asc(schema.systemProjectPayments.sortOrder), asc(schema.systemProjectPayments.id)),
    db.select().from(schema.systemProjectModules).where(eq(schema.systemProjectModules.projectId, projectId))
      .orderBy(asc(schema.systemProjectModules.sortOrder), asc(schema.systemProjectModules.id)),
    db.select().from(schema.systemChangeRequests).where(eq(schema.systemChangeRequests.projectId, projectId))
      .orderBy(asc(schema.systemChangeRequests.seq)),
    db.select().from(schema.systemProjectDocuments).where(eq(schema.systemProjectDocuments.projectId, projectId))
      .orderBy(desc(schema.systemProjectDocuments.createdAt)),
    db.select({
      id: schema.expenses.id,
      date: schema.expenses.date,
      description: schema.expenses.description,
      amount: schema.expenses.amount,
      category: schema.expenses.category,
      systemCostKind: schema.expenses.systemCostKind,
      categoryName: schema.expenseCategories.name
    })
      .from(schema.expenses)
      .leftJoin(schema.expenseCategories, eq(schema.expenses.category, schema.expenseCategories.key))
      .where(eq(schema.expenses.systemProjectId, projectId))
      .orderBy(desc(schema.expenses.date), desc(schema.expenses.id)),
    approvedQuoteFor(db, projectId)
  ])
  let quoteTotals = null
  let recurringItems = []
  if (approved) {
    const children = (await loadQuoteChildren(db, [approved.id])).get(approved.id)
    quoteTotals = systemQuoteTotals({ ...approved, ...children }, { rounding })
    recurringItems = children.recurringItems.map((r) => ({ name: r.name, description: r.description, amount: r.amount, costAmount: r.costAmount || 0 }))
  }
  const approvedCrTotal = changeRequests.filter((c) => ['approved', 'done'].includes(c.status)).reduce((s, c) => s + c.amount, 0)
  const contractValue = (quoteTotals?.total || 0) + approvedCrTotal
  const expenseTotal = expenses.reduce((s, e) => s + (e.amount || 0), 0)
  return {
    approvedQuote: approved
      ? { id: approved.id, number: approved.number, version: approved.version, recurringCycle: approved.recurringCycle, recurringItems }
      : null,
    contractCreated: payments.some((p) => p.quoteId),
    payments,
    modules,
    changeRequests,
    documents,
    expenses,
    summary: {
      ...systemPaymentSummary(payments, contractValue),
      quoteValue: quoteTotals?.total || 0,
      approvedCrTotal,
      contractValue,
      estimatedCost: quoteTotals?.internalCost || 0,
      expenseTotal,
      grossProfit: contractValue - expenseTotal,
      recurringTotal: quoteTotals?.recurringTotal || 0,
      recurringCost: quoteTotals?.recurringCost || 0,
      progress: systemProgress(modules)
    }
  }
}

export async function getPaymentOr404(db, id) {
  const [row] = await db.select().from(schema.systemProjectPayments).where(eq(schema.systemProjectPayments.id, id))
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Termin tidak ditemukan' })
  return row
}

// ---------- Payload dokumen klien ----------

function businessOf(settings, footer) {
  return {
    name: settings.invoiceBusinessName || 'OCN',
    address: settings.invoiceAddress || null,
    phone: settings.invoicePhone || null,
    design: settings.docDesign,
    footer: footer || null
  }
}

export async function systemQuotePayload(db, quoteId) {
  const [quote] = await db.select().from(schema.systemQuotes).where(eq(schema.systemQuotes.id, quoteId))
  if (!quote) throw createError({ statusCode: 404, statusMessage: 'Penawaran tidak ditemukan' })
  const settings = await getSettings()
  const full = await loadQuoteFull(db, quote, settings.systemSubtotalRounding)
  const project = await getProjectOr404(db, quote.projectId)
  const t = full.totals
  const businessName = settings.invoiceBusinessName || 'OCN'
  // Sengaja hanya field untuk klien: tanpa peran, tarif, biaya internal, margin.
  return {
    number: quote.number,
    version: quote.version,
    date: String(quote.sentAt ? quote.sentAt.toISOString() : quote.createdAt.toISOString()).slice(0, 10),
    validUntil: quote.validUntil,
    customerName: project.customerName,
    projectName: project.name,
    modules: full.modules.map((m, i) => ({ name: m.name, description: m.description, price: t.modules[i].price })),
    fixedItems: full.fixedItems.map((f) => ({ name: f.name, amount: f.amount })),
    subtotal: t.subtotal,
    discount: t.discount,
    total: t.total,
    recurringCycle: quote.recurringCycle,
    recurringItems: full.recurringItems.map((r) => ({ name: r.name, amount: r.amount })),
    terms: full.terms.map((term, i) => ({ label: term.label, trigger: term.trigger, percent: term.percent, amount: t.termAmounts[i] })),
    termsText: full.termsText,
    official: resolveOfficialQuoteCopy(settings, {
      title: project.name, customerName: project.customerName, businessName, jobTypeLabel: '', quoteNumber: quote.number
    }),
    city: String(settings.receiptCity || '').trim() || 'Denpasar',
    business: businessOf(settings, settings.rabFooter)
  }
}

async function paymentContext(db, paymentId) {
  const payment = await getPaymentOr404(db, paymentId)
  const project = await getProjectOr404(db, payment.projectId)
  const settings = await getSettings()
  const all = await db.select().from(schema.systemProjectPayments).where(eq(schema.systemProjectPayments.projectId, project.id))
    .orderBy(asc(schema.systemProjectPayments.sortOrder), asc(schema.systemProjectPayments.id))
  const exec = await loadExecution(db, project.id, settings.systemSubtotalRounding)
  return { payment, project, settings, all, contractValue: exec.summary.contractValue }
}

export async function systemInvoicePayload(db, paymentId) {
  const { payment, project, settings, contractValue } = await paymentContext(db, paymentId)
  if (!payment.invoiceNumber) throw createError({ statusCode: 400, statusMessage: 'Termin belum ditagihkan' })
  const businessName = settings.invoiceBusinessName || 'OCN'
  return {
    invoiceNumber: payment.invoiceNumber,
    date: payment.invoicedAt,
    dueDate: payment.dueDate,
    paid: payment.status === 'paid',
    paidAt: payment.paidAt,
    methodLabel: PAYMENT_METHOD_LABEL[payment.paidMethod] || null,
    receiptNumber: payment.receiptNumber,
    customerName: project.customerName,
    projectName: project.name,
    contractNumber: project.contractNumber,
    contractValue,
    label: payment.label,
    trigger: payment.trigger,
    percent: payment.percent,
    amount: payment.amount,
    official: resolveOfficialInvoiceCopy(settings, {
      title: project.name, customerName: project.customerName, businessName, jobTypeLabel: '', quoteNumber: payment.invoiceNumber
    }),
    city: String(settings.receiptCity || '').trim() || 'Denpasar',
    business: businessOf(settings, settings.invoiceFooter)
  }
}

// Bentuk sama dengan buildReceiptPayload agar ReceiptSheet & renderReceiptPdf bisa dipakai ulang.
export async function systemReceiptPayload(db, paymentId) {
  const { payment, project, settings, all, contractValue } = await paymentContext(db, paymentId)
  if (payment.status !== 'paid' || !payment.receiptNumber) throw createError({ statusCode: 400, statusMessage: 'Termin belum dibayar' })
  const businessName = settings.invoiceBusinessName || 'OCN'
  const paidBefore = all
    .filter((p) => p.status === 'paid' && p.id !== payment.id && (String(p.paidAt) < String(payment.paidAt) || (p.paidAt === payment.paidAt && p.id < payment.id)))
    .reduce((s, p) => s + p.amount, 0)
  const paidUpTo = paidBefore + payment.amount
  const { last, summary } = systemReceiptSummary(contractValue, paidUpTo)
  return {
    id: payment.id,
    number: payment.receiptNumber,
    kind: last ? 'settlement' : 'dp',
    kindLabel: last ? 'PELUNASAN' : 'PEMBAYARAN TERMIN',
    issuedAt: payment.paidAt,
    voided: false,
    stamp: last ? { text: 'LUNAS', color: '#B42318' } : { text: 'TERMIN', color: '#B45309' },
    productId: null,
    projectName: project.name,
    business: { name: businessName, address: settings.invoiceAddress || null, phone: settings.invoicePhone || null, design: settings.docDesign },
    from: project.customerName,
    amount: payment.amount,
    amountWords: terbilangRupiah(payment.amount),
    purpose: `${payment.label} · ${project.name}${payment.invoiceNumber ? ` (invoice ${payment.invoiceNumber})` : ''}`,
    method: PAYMENT_METHOD_LABEL[payment.paidMethod] || '-',
    summaryTitle: 'RINGKASAN KONTRAK',
    summary,
    city: String(settings.receiptCity || '').trim() || 'Denpasar',
    signer: String(settings.invoiceOfficialSigner || settings.quoteOfficialSigner || '').trim() || businessName,
    footer: 'Kwitansi ini sah sebagai bukti pembayaran dan diterbitkan oleh sistem OCN.'
  }
}

// ---------- Tautan publik ----------

export async function createSystemShareLink(db, kind, refId, { rotate = false } = {}) {
  const settings = await getSettings()
  const ttlDays = clampShareTtlDays(settings.invoiceShareTtlDays)
  return db.transaction(async (tx) => {
    const where = and(eq(schema.systemShareLinks.kind, kind), eq(schema.systemShareLinks.refId, refId))
    if (!rotate) {
      const [existing] = await tx.select().from(schema.systemShareLinks)
        .where(and(where, gt(schema.systemShareLinks.expiresAt, new Date()))).limit(1)
      if (existing) return { path: `/s/${existing.token}`, expiresAt: existing.expiresAt, ttlDays, reused: true }
    } else {
      await tx.delete(schema.systemShareLinks).where(where)
    }
    const token = newShareToken()
    const expiresAt = new Date(Date.now() + ttlDays * 24 * 60 * 60 * 1000)
    await tx.insert(schema.systemShareLinks).values({ kind, refId, token, expiresAt })
    return { path: `/s/${token}`, expiresAt, ttlDays, reused: false }
  })
}

export async function loadSystemShare(token) {
  const raw = String(token || '').trim()
  if (!raw) throw createError({ statusCode: 404, statusMessage: 'Tautan tidak valid' })
  const db = useDb()
  const [link] = await db.select().from(schema.systemShareLinks)
    .where(and(eq(schema.systemShareLinks.token, raw), gt(schema.systemShareLinks.expiresAt, new Date()))).limit(1)
  if (!link) throw createError({ statusCode: 404, statusMessage: 'Tautan tidak valid atau sudah kedaluwarsa' })
  let payload
  if (link.kind === 'quote') payload = await systemQuotePayload(db, link.refId)
  else if (link.kind === 'invoice') payload = await systemInvoicePayload(db, link.refId)
  else if (link.kind === 'receipt') payload = await systemReceiptPayload(db, link.refId)
  else if (['sub_invoice', 'sub_receipt', 'notice'].includes(link.kind)) {
    const sb = await import('./subscriptionBilling.js')
    if (link.kind === 'sub_invoice') payload = await sb.subInvoicePayload(db, link.refId)
    else if (link.kind === 'sub_receipt') payload = await sb.subReceiptPayload(db, link.refId)
    else payload = await sb.noticePayload(db, link.refId)
  } else throw createError({ statusCode: 404, statusMessage: 'Tautan tidak valid' })
  return { kind: link.kind, payload, expiresAt: link.expiresAt }
}
