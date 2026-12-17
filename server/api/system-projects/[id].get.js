import { desc, eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { getSettings } from '../../utils/settings.js'
import { getProjectOr404, idParam, loadQuoteChildren, systemQuoteTotals } from '../../utils/systemProjects.js'
import { loadExecution } from '../../utils/systemExecution.js'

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
  const subscriptions = await db.select({ id: schema.subscriptions.id, name: schema.subscriptions.name, status: schema.subscriptions.status, anchorDate: schema.subscriptions.anchorDate, cycle: schema.subscriptions.cycle })
    .from(schema.subscriptions).where(eq(schema.subscriptions.projectId, id))
  return {
    ...project,
    execution,
    subscriptions,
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
