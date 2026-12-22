import { and, eq } from 'drizzle-orm'
import { useDb, schema } from '../../../../../db/index.js'
import { requireAdmin } from '../../../../../utils/rbac.js'
import { logAudit } from '../../../../../utils/audit.js'
import { idParam } from '../../../../../utils/systemProjects.js'
import { serviceLock } from '../../../../../utils/subscriptionService.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = idParam(event)
  const appId = idParam(event, 'appId')
  const db = useDb()
  const app = await serviceLock(async () => {
    const [row] = await db.select().from(schema.subscriptionApps).where(and(eq(schema.subscriptionApps.id, appId), eq(schema.subscriptionApps.subscriptionId, id)))
    if (!row) throw createError({ statusCode: 404, statusMessage: 'Aplikasi tidak ditemukan' })
    if (row.suspendedMode) throw createError({ statusCode: 409, statusMessage: 'Aplikasi masih ditangguhkan. Aktifkan dulu sebelum dilepas.' })
    await db.delete(schema.subscriptionApps).where(eq(schema.subscriptionApps.id, appId))
    return row
  })
  await logAudit(event, { action: 'update', entity: 'subscription', entityId: id, summary: `Lepas aplikasi Coolify "${app.name}"` })
  return { ok: true }
})
