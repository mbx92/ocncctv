import { and, desc, eq, inArray, or } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { getSettings } from '../../utils/settings.js'
import { getProjectOr404, idParam, loadQuoteChildren, systemQuoteTotals } from '../../utils/systemProjects.js'
import { loadExecution } from '../../utils/systemExecution.js'
import { loadItemsBySub, presentSubscription } from '../../utils/subscriptionBilling.js'
import { localDateStr } from '../../utils/dates.js'
import { investmentSummary } from '../../../utils/systemInvestment.js'
import { revenueShareSummary } from '../../../utils/revenueShare.js'

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const db = useDb()
  const project = await getProjectOr404(db, id)
  const quotes = await db
    .select()
    .from(schema.systemQuotes)
    .where(eq(schema.systemQuotes.projectId, id))
    .orderBy(desc(schema.systemQuotes.version), desc(schema.systemQuotes.id))
  const children = await loadQuoteChildren(db, quotes.map((q) => q.id))
  const { systemSubtotalRounding: rounding } = await getSettings()
  const execution = await loadExecution(db, id, rounding)
  const subRows = await db.select().from(schema.subscriptions).where(eq(schema.subscriptions.projectId, id))
  const subItems = await loadItemsBySub(db, subRows.map((s) => s.id))
  const subscriptions = subRows.map((s) => {
    const { items, ...rest } = presentSubscription(s, subItems.get(s.id) || [])
    return { ...rest, itemCount: items.length }
  })

  // Proyek investasi: hasil dari partner + ringkasan balik modal.
  let investment = null
  if (project.businessModel === 'investment') {
    const returns = await db.select().from(schema.systemInvestmentReturns)
      .where(eq(schema.systemInvestmentReturns.projectId, id))
      .orderBy(desc(schema.systemInvestmentReturns.date), desc(schema.systemInvestmentReturns.id))
    investment = {
      returns,
      summary: investmentSummary({
        cashInvested: execution.summary.expenseTotal,
        laborValue: project.laborValue,
        returns,
        today: localDateStr()
      })
    }
  }

  // Bagi hasil dengan rekan kerja (proyek dijual).
  const revenueShare = project.businessModel !== 'investment' && project.revenueShare
    ? revenueShareSummary({
      config: project.revenueShare,
      contractValue: execution.summary.contractValue,
      received: execution.summary.paid,
      expenses: execution.expenses
    })
    : null

  // Aktivitas terbaru: log audit proyek + termin, CR, dokumen, penawaran, hasil investasi.
  const scoped = [
    ['system_payment', execution.payments.map((p) => p.id)],
    ['system_change_request', execution.changeRequests.map((c) => c.id)],
    ['system_project_document', execution.documents.map((d) => d.id)],
    ['system_quote', quotes.map((q) => q.id)],
    ['system_investment_return', (investment?.returns || []).map((r) => r.id)]
  ].filter(([, ids]) => ids.length)
  const activity = await db.select({
    id: schema.auditLogs.id,
    username: schema.auditLogs.username,
    entity: schema.auditLogs.entity,
    summary: schema.auditLogs.summary,
    createdAt: schema.auditLogs.createdAt
  })
    .from(schema.auditLogs)
    .where(or(
      and(eq(schema.auditLogs.entity, 'system_project'), eq(schema.auditLogs.entityId, id)),
      ...scoped.map(([entity, ids]) => and(eq(schema.auditLogs.entity, entity), inArray(schema.auditLogs.entityId, ids)))
    ))
    .orderBy(desc(schema.auditLogs.createdAt), desc(schema.auditLogs.id))
    .limit(6)

  return {
    ...project,
    execution,
    investment,
    revenueShare,
    subscriptions,
    activity,
    quotes: quotes.map((q) => {
      const c = children.get(q.id)
      const t = systemQuoteTotals({ ...q, ...c }, { rounding })
      return {
        ...q,
        moduleCount: c.modules.length,
        total: t.total,
        totalDays: t.totalDays,
        recurringTotal: t.recurringTotal
      }
    })
  }
})
