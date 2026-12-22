import { and, eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { requireAdmin } from '../../../utils/rbac.js'
import { logAudit } from '../../../utils/audit.js'
import { idParam } from '../../../utils/systemProjects.js'
import { serviceLock } from '../../../utils/subscriptionService.js'
import { forgetServer, getServerOr404 } from '../../../utils/traefikServers.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = idParam(event)
  const db = useDb()
  const server = await getServerOr404(db, id)
  await serviceLock(async () => {
    const [blocked] = await db.select({ id: schema.subscriptionApps.id }).from(schema.subscriptionApps)
      .where(and(eq(schema.subscriptionApps.serverId, id), eq(schema.subscriptionApps.suspendedMode, 'traefik'))).limit(1)
    if (blocked) throw createError({ statusCode: 409, statusMessage: 'Masih ada aplikasi yang ditangguhkan di server ini. Aktifkan dulu.' })
    await db.delete(schema.coolifyServers).where(eq(schema.coolifyServers.id, id))
  })
  forgetServer(id)
  await logAudit(event, { action: 'delete', entity: 'settings', entityId: id, summary: `Hapus server Traefik "${server.name}"` })
  return { ok: true }
})
