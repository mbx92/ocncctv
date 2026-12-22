import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { requireAdmin } from '../../../utils/rbac.js'
import { logAudit } from '../../../utils/audit.js'
import { idParam } from '../../../utils/systemProjects.js'
import { getServerOr404 } from '../../../utils/traefikServers.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const db = useDb()
  const server = await getServerOr404(db, idParam(event))
  const certResolver = String((await readBody(event))?.certResolver ?? '').trim()
  if (certResolver && !/^[\w-]{1,60}$/.test(certResolver)) throw createError({ statusCode: 400, statusMessage: 'Nama cert resolver tidak valid' })
  await db.update(schema.coolifyServers).set({ certResolver }).where(eq(schema.coolifyServers.id, server.id))
  await logAudit(event, { action: 'update', entity: 'settings', entityId: server.id, summary: `Cert resolver server "${server.name}": ${certResolver || 'kosong'}` })
  return { ok: true }
})
