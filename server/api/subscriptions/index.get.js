import { and, desc, eq, inArray } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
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
  return subs.map(({ sub, projectName }) => ({
    ...presentSubscription(sub, items.get(sub.id)),
    projectName,
    scheduledChange: scheduled.find((c) => c.subscriptionId === sub.id) || null
  }))
})
