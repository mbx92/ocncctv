import { and, asc, desc, eq, inArray } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { loadServiceStates } from '../../utils/subscriptionService.js'
import { loadItemsBySub, presentSubscription } from '../../utils/subscriptionBilling.js'

export default defineEventHandler(async () => {
  const db = useDb()
  const subs = await db.select({ sub: schema.subscriptions, projectName: schema.systemProjects.name })
    .from(schema.subscriptions)
    .leftJoin(schema.systemProjects, eq(schema.systemProjects.id, schema.subscriptions.projectId))
    .orderBy(desc(schema.subscriptions.createdAt))
  const items = await loadItemsBySub(db, subs.map((s) => s.sub.id))
  const ids = subs.map((s) => s.sub.id)
  const scheduled = ids.length
    ? await db.select({ subscriptionId: schema.subscriptionRateChanges.subscriptionId, effectiveFrom: schema.subscriptionRateChanges.effectiveFrom, newAmount: schema.subscriptionRateChanges.newAmount })
      .from(schema.subscriptionRateChanges)
      .where(and(inArray(schema.subscriptionRateChanges.subscriptionId, ids), eq(schema.subscriptionRateChanges.status, 'scheduled')))
    : []
  // Invoice belum dibayar per langganan (jatuh tempo terdekat) untuk status
  // "Invoice terbit" / "Terlambat" di daftar.
  const openLines = ids.length
    ? await db.select({
      subscriptionId: schema.subscriptionInvoiceLines.subscriptionId,
      amount: schema.subscriptionInvoiceLines.amount,
      invoiceId: schema.subscriptionInvoices.id,
      number: schema.subscriptionInvoices.number,
      dueDate: schema.subscriptionInvoices.dueDate
    })
      .from(schema.subscriptionInvoiceLines)
      .innerJoin(schema.subscriptionInvoices, eq(schema.subscriptionInvoices.id, schema.subscriptionInvoiceLines.invoiceId))
      .where(and(inArray(schema.subscriptionInvoiceLines.subscriptionId, ids), eq(schema.subscriptionInvoices.status, 'unpaid')))
      .orderBy(asc(schema.subscriptionInvoices.dueDate))
    : []
  const openBySub = new Map()
  for (const l of openLines) {
    const cur = openBySub.get(l.subscriptionId)
    if (!cur) openBySub.set(l.subscriptionId, { id: l.invoiceId, number: l.number, dueDate: l.dueDate, amount: l.amount, invoiceIds: new Set([l.invoiceId]) })
    else {
      if (cur.id === l.invoiceId) cur.amount += l.amount
      cur.invoiceIds.add(l.invoiceId)
    }
  }
  for (const v of openBySub.values()) {
    v.count = v.invoiceIds.size
    delete v.invoiceIds
  }
  const service = await loadServiceStates(db, subs.map((s) => s.sub))
  return subs.map(({ sub, projectName }) => ({
    ...presentSubscription(sub, items.get(sub.id)),
    projectName,
    scheduledChange: scheduled.find((c) => c.subscriptionId === sub.id) || null,
    openInvoice: openBySub.get(sub.id) || null,
    service: service.get(sub.id)
  }))
})
