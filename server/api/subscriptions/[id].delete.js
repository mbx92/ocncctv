import { and, eq, isNotNull } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { requireAdmin } from '../../utils/rbac.js'
import { idParam } from '../../utils/systemProjects.js'
import { getSubscriptionOr404 } from '../../utils/subscriptionBilling.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = idParam(event)
  const db = useDb()
  const sub = await getSubscriptionOr404(db, id)
  if (sub.periodsBilled > 0) throw createError({ statusCode: 409, statusMessage: 'Sudah ada invoice. Akhiri langganan saja.' })
  const [blocked] = await db.select({ id: schema.subscriptionApps.id }).from(schema.subscriptionApps)
    .where(and(eq(schema.subscriptionApps.subscriptionId, id), isNotNull(schema.subscriptionApps.suspendedMode))).limit(1)
  if (blocked) throw createError({ statusCode: 409, statusMessage: 'Aplikasi klien masih ditangguhkan. Aktifkan dulu sebelum menghapus.' })
  await db.delete(schema.subscriptions).where(eq(schema.subscriptions.id, id))
  await logAudit(event, { action: 'delete', entity: 'subscription', entityId: id, summary: `Hapus langganan "${sub.name}"` })
  return { ok: true }
})
