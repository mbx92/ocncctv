import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../../db/index.js'
import { requireAdmin } from '../../../../utils/rbac.js'
import { logAudit } from '../../../../utils/audit.js'
import { idParam } from '../../../../utils/systemProjects.js'
import { forgetServer, getServerOr404, newServerToken } from '../../../../utils/traefikServers.js'

// Ganti URL rahasia; yang lama langsung tidak berlaku.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const db = useDb()
  const server = await getServerOr404(db, idParam(event))
  await db.update(schema.coolifyServers).set({ ...newServerToken(useRuntimeConfig().sessionSecret), lastFetchAt: null }).where(eq(schema.coolifyServers.id, server.id))
  forgetServer(server.id)
  await logAudit(event, { action: 'update', entity: 'settings', entityId: server.id, summary: `Ganti URL rahasia server "${server.name}"` })
  return { ok: true }
})
