import { and, desc, eq, inArray } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { localDateStr } from '../../utils/dates.js'

// ?status=unpaid|paid|void|all
export default defineEventHandler(async (event) => {
  const q = getQuery(event)
  const db = useDb()
  const conds = []
  if (['unpaid', 'paid', 'void'].includes(q.status)) conds.push(eq(schema.subscriptionInvoices.status, q.status))
  const rows = await db.select().from(schema.subscriptionInvoices)
    .where(conds.length ? and(...conds) : undefined)
    .orderBy(desc(schema.subscriptionInvoices.dueDate), desc(schema.subscriptionInvoices.id))
  const ids = rows.map((r) => r.id)
  const lines = ids.length
    ? await db.select({ invoiceId: schema.subscriptionInvoiceLines.invoiceId, subscriptionId: schema.subscriptionInvoiceLines.subscriptionId, description: schema.subscriptionInvoiceLines.description, periodStart: schema.subscriptionInvoiceLines.periodStart, periodEnd: schema.subscriptionInvoiceLines.periodEnd })
      .from(schema.subscriptionInvoiceLines).where(inArray(schema.subscriptionInvoiceLines.invoiceId, ids))
    : []
  const today = localDateStr()
  return rows.map((r) => {
    const mine = lines.filter((l) => l.invoiceId === r.id)
    const subs = []
    for (const l of mine) if (!subs.some((s) => s.id === l.subscriptionId)) subs.push({ id: l.subscriptionId, name: l.description })
    return {
      ...r,
      subscriptions: subs,
      periodStart: mine[0]?.periodStart || null,
      periodEnd: mine[0]?.periodEnd || null,
      overdue: r.status === 'unpaid' && r.dueDate < today
    }
  })
})
