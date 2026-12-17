import { asc, desc, inArray } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { getSettings } from '../../utils/settings.js'
import { localDateStr } from '../../utils/dates.js'
import { latestQuotesByProject, loadQuoteChildren, systemQuoteTotals } from '../../utils/systemProjects.js'
import { loadItemsBySub, presentSubscription } from '../../utils/subscriptionBilling.js'
import { systemNextStep, systemPaymentSummary } from '../../../utils/systemExecution.js'
import { monthlyEquivalent } from '../../../utils/subscriptions.js'
import { investmentSummary } from '../../../utils/systemInvestment.js'

// Daftar proyek sistem + nilai penawaran terakhir (disetujui, atau versi
// terbaru yang belum diganti), ringkasan termin, langkah berikutnya, dan
// tarif berulang dari langganan aktif proyek.
export default defineEventHandler(async () => {
  const db = useDb()
  const projects = await db.select().from(schema.systemProjects).orderBy(desc(schema.systemProjects.updatedAt))
  const ids = projects.map((p) => p.id)
  const latest = await latestQuotesByProject(db, ids)
  const children = await loadQuoteChildren(db, [...latest.values()].map((q) => q.id))
  const { systemSubtotalRounding: rounding } = await getSettings()
  const invIds = projects.filter((p) => p.businessModel === 'investment').map((p) => p.id)
  const [invReturns, invExpenses] = invIds.length
    ? await Promise.all([
      db.select().from(schema.systemInvestmentReturns).where(inArray(schema.systemInvestmentReturns.projectId, invIds)),
      db.select({ projectId: schema.expenses.systemProjectId, amount: schema.expenses.amount })
        .from(schema.expenses).where(inArray(schema.expenses.systemProjectId, invIds))
    ])
    : [[], []]
  const [payments, crs, subs] = ids.length
    ? await Promise.all([
      db.select().from(schema.systemProjectPayments).where(inArray(schema.systemProjectPayments.projectId, ids))
        .orderBy(asc(schema.systemProjectPayments.sortOrder), asc(schema.systemProjectPayments.id)),
      db.select({ projectId: schema.systemChangeRequests.projectId, amount: schema.systemChangeRequests.amount, status: schema.systemChangeRequests.status })
        .from(schema.systemChangeRequests).where(inArray(schema.systemChangeRequests.projectId, ids)),
      db.select().from(schema.subscriptions).where(inArray(schema.subscriptions.projectId, ids))
    ])
    : [[], [], []]
  const subItems = await loadItemsBySub(db, subs.map((s) => s.id))
  const today = localDateStr()

  return projects.map((p) => {
    const q = latest.get(p.id)
    let latestQuote = null
    if (q) {
      const t = systemQuoteTotals({ ...q, ...children.get(q.id) }, { rounding })
      latestQuote = {
        id: q.id,
        number: q.number,
        version: q.version,
        status: q.status,
        total: t.total,
        recurringTotal: t.recurringTotal,
        recurringCycle: q.recurringCycle
      }
    }
    const projectPayments = payments.filter((x) => x.projectId === p.id)
    const hasContract = projectPayments.some((x) => x.quoteId)
    const crTotal = crs.filter((c) => c.projectId === p.id && ['approved', 'done'].includes(c.status)).reduce((s, c) => s + c.amount, 0)
    const contractValue = hasContract ? (q?.status === 'approved' ? latestQuote.total : 0) + crTotal : 0
    const activeSubs = subs
      .filter((s) => s.projectId === p.id && s.status !== 'ended')
      .map((s) => presentSubscription(s, subItems.get(s.id) || [], today))
    const monthlyRecurring = activeSubs
      .filter((s) => s.status === 'active')
      .reduce((sum, s) => sum + monthlyEquivalent(s.amount, s.cycle), 0)
    const nextSub = activeSubs.filter((s) => s.nextDueDate).sort((a, b) => a.nextDueDate.localeCompare(b.nextDueDate))[0] || null
    const investment = p.businessModel === 'investment'
      ? investmentSummary({
        cashInvested: invExpenses.filter((e) => e.projectId === p.id).reduce((s, e) => s + (e.amount || 0), 0),
        laborValue: p.laborValue,
        returns: invReturns.filter((r) => r.projectId === p.id),
        today
      })
      : null
    return {
      ...p,
      investment,
      latestQuote,
      contract: hasContract
        ? { value: contractValue, crTotal, ...systemPaymentSummary(projectPayments, contractValue) }
        : null,
      subscription: activeSubs.length ? { count: activeSubs.length, monthlyRecurring, nextDueDate: nextSub?.nextDueDate || null } : null,
      next: systemNextStep({ ...p, payments: projectPayments, subscription: nextSub }, today)
    }
  })
})
