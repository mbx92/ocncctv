import { and, eq, gte, inArray, lte, ne, notInArray } from 'drizzle-orm'
import { schema } from '../db/index.js'
import { addDaysYmd, diffDaysYmd, toDateStr } from './dates.js'
import { calendarEventKindLabel } from './calendarEvent.js'
import { normalizeProductStatus } from './projectStatus.js'
import { saleSettled } from './salePayment.js'
import { loadRabLines, withRabTotals } from './customOrders.js'
import { systemProgress } from '../../utils/systemExecution.js'
import { monthlyEquivalent, reviewDueOn } from '../../utils/subscriptions.js'

// Bagian Dashboard v2 yang berorientasi tindakan: perlu tindakan, jadwal hari ini & besok,
// proyek berjalan (CCTV + Sistem), penawaran bulan ini, piutang & pendapatan berulang.

const RAB_STATUS = { open: 'draft', draft: 'draft', ready: 'sent', sent: 'sent', delivered: 'deal', deal: 'deal', cancelled: 'lost', lost: 'lost' }
const FOLLOW_UP_DAYS = 7
const DUE_SOON_DAYS = 3
const RUNNING_SYSTEM_STAGES = ['deal', 'development', 'uat', 'handover']

const ymd = (v) => toDateStr(v)

export async function loadDashboardOps(db, { today, monthStart }) {
  const tomorrow = addDaysYmd(today, 1)
  const soon = addDaysYmd(today, DUE_SOON_DAYS)

  const [
    unpaidSales, subInvoices, subs, subItems, sysPayments, sysProjects, sysModules, sysQuotes,
    rabs, events, projects, wages, downPayments, emptyMaterials
  ] = await Promise.all([
    db.select({
      id: schema.sales.id,
      invoiceNumber: schema.sales.invoiceNumber,
      customerName: schema.sales.customerName,
      productName: schema.products.name,
      dueDate: schema.sales.dueDate,
      quantity: schema.sales.quantity,
      salePricePerUnit: schema.sales.salePricePerUnit,
      discountAmount: schema.sales.discountAmount,
      downPaymentAmount: schema.sales.downPaymentAmount
    }).from(schema.sales)
      .leftJoin(schema.products, eq(schema.sales.productId, schema.products.id))
      .where(eq(schema.sales.paymentStatus, 'unpaid')),
    db.select().from(schema.subscriptionInvoices).where(eq(schema.subscriptionInvoices.status, 'unpaid')),
    db.select().from(schema.subscriptions).where(eq(schema.subscriptions.status, 'active')),
    db.select({ subscriptionId: schema.subscriptionItems.subscriptionId, amount: schema.subscriptionItems.amount }).from(schema.subscriptionItems),
    db.select().from(schema.systemProjectPayments),
    db.select().from(schema.systemProjects).where(notInArray(schema.systemProjects.stage, ['lost', 'cancelled'])),
    db.select({ projectId: schema.systemProjectModules.projectId, price: schema.systemProjectModules.price, progress: schema.systemProjectModules.progress }).from(schema.systemProjectModules),
    db.select({ id: schema.systemQuotes.id, projectId: schema.systemQuotes.projectId, number: schema.systemQuotes.number, version: schema.systemQuotes.version, status: schema.systemQuotes.status, sentAt: schema.systemQuotes.sentAt, createdAt: schema.systemQuotes.createdAt })
      .from(schema.systemQuotes).where(ne(schema.systemQuotes.status, 'replaced')),
    db.select().from(schema.customOrders),
    db.select().from(schema.calendarEvents).where(and(gte(schema.calendarEvents.date, today), lte(schema.calendarEvents.date, tomorrow))),
    db.select({
      id: schema.products.id, name: schema.products.name, status: schema.products.status, customerName: schema.products.customerName,
      plannedStartDate: schema.products.plannedStartDate, startedAt: schema.products.startedAt, erpTotalValue: schema.products.erpTotalValue
    }).from(schema.products),
    db.select({ productId: schema.projectTechnicianWages.productId, name: schema.projectTechnicianWages.name }).from(schema.projectTechnicianWages),
    db.select({ productId: schema.projectDownPayments.productId, amount: schema.projectDownPayments.amount }).from(schema.projectDownPayments),
    db.select({ id: schema.materials.id, name: schema.materials.name }).from(schema.materials).where(eq(schema.materials.stockStatus, 'empty'))
  ])

  const sysProjectById = new Map(sysProjects.map((p) => [p.id, p]))
  const techByProject = new Map()
  for (const w of wages) {
    if (!techByProject.has(w.productId)) techByProject.set(w.productId, [])
    const list = techByProject.get(w.productId)
    if (!list.includes(w.name)) list.push(w.name)
  }

  // ---------- Piutang & MRR ----------
  let salesDue = 0
  for (const s of unpaidSales) salesDue += saleSettled(s).due
  const subDue = subInvoices.reduce((a, i) => a + i.total, 0)
  const sysDue = sysPayments.filter((p) => p.status === 'invoiced').reduce((a, p) => a + p.amount, 0)
  const overdueCount =
    unpaidSales.filter((s) => s.dueDate && ymd(s.dueDate) < today).length +
    subInvoices.filter((i) => i.dueDate < today).length +
    sysPayments.filter((p) => p.status === 'invoiced' && p.dueDate && p.dueDate < today).length
  const amountBySub = new Map()
  for (const it of subItems) amountBySub.set(it.subscriptionId, (amountBySub.get(it.subscriptionId) || 0) + it.amount)
  const mrr = subs.reduce((a, s) => a + monthlyEquivalent(amountBySub.get(s.id) || 0, s.cycle), 0)

  // ---------- Perlu tindakan ----------
  const actions = []
  for (const inv of subInvoices) {
    if (inv.dueDate > soon) continue
    const late = diffDaysYmd(inv.dueDate, today)
    actions.push({
      key: `subinv:${inv.id}`, tone: late > 0 ? 'red' : 'amber', group: 'Langganan',
      title: late > 0 ? `Langganan terlambat ${late} hari` : late === 0 ? 'Langganan jatuh tempo hari ini' : `Langganan jatuh tempo ${-late} hari lagi`,
      body: `${inv.customerName} · ${inv.number}`, amount: inv.total, to: '/subscriptions?tab=tagihan', cta: 'Tagih', sort: late
    })
  }
  for (const s of unpaidSales) {
    const due = ymd(s.dueDate)
    if (!due || due > soon) continue
    const late = diffDaysYmd(due, today)
    actions.push({
      key: `sale:${s.id}`, tone: late > 0 ? 'red' : 'amber', group: 'Invoice',
      title: late > 0 ? `Invoice terlambat ${late} hari` : late === 0 ? 'Invoice jatuh tempo hari ini' : `Invoice jatuh tempo ${-late} hari lagi`,
      body: [s.invoiceNumber || `Penjualan #${s.id}`, s.customerName || s.productName].filter(Boolean).join(' · '),
      amount: saleSettled(s).due, to: `/sales/${s.id}/invoice`, cta: 'Lihat', sort: late
    })
  }
  for (const p of sysPayments) {
    if (p.status !== 'invoiced' || !p.dueDate || p.dueDate > soon) continue
    const proj = sysProjectById.get(p.projectId)
    const late = diffDaysYmd(p.dueDate, today)
    actions.push({
      key: `systerm:${p.id}`, tone: late > 0 ? 'red' : 'amber', group: 'Termin',
      title: late > 0 ? `Termin terlambat ${late} hari` : `Termin jatuh tempo ${late === 0 ? 'hari ini' : `${-late} hari lagi`}`,
      body: [p.label, proj?.name, p.invoiceNumber].filter(Boolean).join(' · '),
      amount: p.amount, to: `/system-projects/${p.projectId}?tab=termin`, cta: 'Tagih', sort: late
    })
  }
  if (emptyMaterials.length) {
    actions.push({
      key: 'stock-empty', tone: 'amber', group: 'Stok',
      title: `${emptyMaterials.length} perlengkapan habis`,
      body: emptyMaterials.slice(0, 3).map((m) => m.name).join(', ') + (emptyMaterials.length > 3 ? ', …' : ''),
      to: '/materials', cta: 'Beli', sort: -100
    })
  }
  for (const r of rabs) {
    if (RAB_STATUS[r.status] !== 'sent') continue
    const age = diffDaysYmd(ymd(r.date), today)
    if (age < FOLLOW_UP_DAYS) continue
    actions.push({
      key: `rab:${r.id}`, tone: 'ink', group: 'Penawaran',
      title: `Penawaran belum dibalas ${age} hari`, body: `${r.title} · ${r.customerName}`,
      to: `/rab/${r.id}`, cta: 'Follow up', sort: -200
    })
  }
  for (const q of sysQuotes) {
    if (q.status !== 'sent') continue
    const sent = ymd(q.sentAt || q.createdAt)
    const age = diffDaysYmd(sent, today)
    if (age < FOLLOW_UP_DAYS) continue
    const proj = sysProjectById.get(q.projectId)
    if (!proj) continue
    actions.push({
      key: `sysq:${q.id}`, tone: 'ink', group: 'Penawaran',
      title: `Penawaran sistem belum dibalas ${age} hari`, body: `${q.number} v${q.version} · ${proj.name}`,
      to: `/system-projects/quotes/${q.id}`, cta: 'Follow up', sort: -200
    })
  }
  for (const s of subs) {
    const r = reviewDueOn(s.anchorDate, today)
    if (!r || r.reviewDate > today) continue
    actions.push({
      key: `subrev:${s.id}`, tone: 'ink', group: 'Langganan',
      title: 'Review tarif langganan', body: `${s.name} · ulang tahun kontrak ${r.anniversary}`,
      to: `/subscriptions/${s.id}`, cta: 'Review', sort: -300
    })
  }
  const drafts = rabs.filter((r) => RAB_STATUS[r.status] === 'draft')
  if (drafts.length) {
    actions.push({
      key: 'rab-draft', tone: 'ink', group: 'RAB',
      title: `${drafts.length} RAB masih draft`, body: drafts.slice(0, 3).map((r) => r.title).join(', ') + (drafts.length > 3 ? ', …' : ''),
      to: '/rab?status=draft', cta: 'Buka', sort: -400
    })
  }
  const toneRank = { red: 0, amber: 1, ink: 2 }
  actions.sort((a, b) => toneRank[a.tone] - toneRank[b.tone] || b.sort - a.sort)

  // ---------- Jadwal hari ini & besok ----------
  const schedule = []
  for (const e of events) {
    const date = ymd(e.date)
    schedule.push({
      key: `ev:${e.id}`, date, time: e.time || null, kind: calendarEventKindLabel[e.kind] || 'Jadwal',
      title: e.title, customer: e.customerName, technicians: e.productId ? techByProject.get(e.productId) || [] : [],
      to: e.productId ? `/projects/${e.productId}` : '/calendar'
    })
  }
  for (const p of projects) {
    const date = ymd(p.plannedStartDate)
    if (normalizeProductStatus(p.status) !== 'waiting' || (date !== today && date !== tomorrow)) continue
    schedule.push({
      key: `pj:${p.id}`, date, time: null, kind: 'Mulai proyek', title: p.name, customer: p.customerName,
      technicians: techByProject.get(p.id) || [], to: `/projects/${p.id}`
    })
  }
  for (const p of sysProjects) {
    if (!p.nextActionDate || (p.nextActionDate !== today && p.nextActionDate !== tomorrow) || !p.nextAction) continue
    schedule.push({
      key: `sp:${p.id}`, date: p.nextActionDate, time: null, kind: 'Proyek sistem', title: p.nextAction, customer: `${p.name} · ${p.customerName}`,
      technicians: [], to: `/system-projects/${p.id}`
    })
  }
  schedule.sort((a, b) => a.date.localeCompare(b.date) || String(a.time || '99').localeCompare(String(b.time || '99')))

  // ---------- Proyek berjalan ----------
  const running = []
  const activeProjects = projects.filter((p) => normalizeProductStatus(p.status) === 'in_progress')
  const rabByProject = new Map()
  const projectRabs = rabs.filter((r) => r.projectId && activeProjects.some((p) => p.id === r.projectId))
  const rabLines = await loadRabLines(db, projectRabs.map((r) => r.id))
  for (const r of projectRabs) rabByProject.set(r.projectId, withRabTotals(r, rabLines.get(r.id) || []).totalSale)
  const dpByProject = new Map()
  for (const d of downPayments) dpByProject.set(d.productId, (dpByProject.get(d.productId) || 0) + d.amount)
  // Proyek yang invoice penjualannya sudah lunas tidak punya sisa tagihan lagi.
  const paidSaleProjects = new Set(activeProjects.length
    ? (await db.select({ productId: schema.sales.productId }).from(schema.sales)
      .where(and(eq(schema.sales.paymentStatus, 'paid'), inArray(schema.sales.productId, activeProjects.map((p) => p.id)))))
      .map((r) => r.productId)
    : [])
  for (const p of activeProjects) {
    const value = rabByProject.get(p.id) || p.erpTotalValue || 0
    const settled = paidSaleProjects.has(p.id)
    const paid = settled ? value : dpByProject.get(p.id) || 0
    running.push({
      key: `cctv:${p.id}`, type: 'CCTV', name: p.name, customer: p.customerName, to: `/projects/${p.id}`,
      since: ymd(p.startedAt), technicians: techByProject.get(p.id) || [],
      value, paid, remaining: Math.max(value - paid, 0), progress: null
    })
  }
  for (const p of sysProjects) {
    if (!RUNNING_SYSTEM_STAGES.includes(p.stage)) continue
    const pays = sysPayments.filter((x) => x.projectId === p.id)
    const value = pays.reduce((a, x) => a + x.amount, 0)
    const paid = pays.filter((x) => x.status === 'paid').reduce((a, x) => a + x.amount, 0)
    running.push({
      key: `sys:${p.id}`, type: 'Sistem', name: p.name, customer: p.customerName, to: `/system-projects/${p.id}`,
      since: p.startedAt, technicians: [], value, paid, remaining: Math.max(value - paid, 0),
      progress: systemProgress(sysModules.filter((m) => m.projectId === p.id))
    })
  }

  // ---------- Penawaran bulan ini ----------
  const monthRabs = rabs.filter((r) => ymd(r.date) >= monthStart)
  const monthRabLines = await loadRabLines(db, monthRabs.map((r) => r.id))
  let quoteValue = 0
  let dealValue = 0
  const counts = { draft: 0, sent: 0, deal: 0, lost: 0 }
  for (const r of monthRabs) {
    const st = RAB_STATUS[r.status] || 'draft'
    const total = withRabTotals(r, monthRabLines.get(r.id) || []).totalSale
    counts[st] += 1
    quoteValue += total
    if (st === 'deal') dealValue += total
  }
  const monthSysQuotes = sysQuotes.filter((q) => ymd(q.createdAt) >= monthStart)
  for (const q of monthSysQuotes) {
    const st = q.status === 'approved' ? 'deal' : q.status === 'rejected' ? 'lost' : q.status === 'sent' ? 'sent' : 'draft'
    counts[st] += 1
  }
  const decided = counts.deal + counts.lost
  const quotes = {
    count: monthRabs.length + monthSysQuotes.length,
    rabValue: quoteValue,
    dealValue,
    ...counts,
    dealRate: decided ? Math.round((counts.deal / decided) * 100) : null
  }

  return {
    receivables: { total: salesDue + subDue + sysDue, sales: salesDue, subscriptions: subDue, system: sysDue, overdueCount },
    mrr: { amount: mrr, count: subs.length },
    actions,
    schedule,
    running,
    quotes
  }
}
