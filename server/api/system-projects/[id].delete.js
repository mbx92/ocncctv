import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { requireAdmin } from '../../utils/rbac.js'
import { logAudit } from '../../utils/audit.js'
import { idParam } from '../../utils/systemProjects.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = idParam(event)
  const [row] = await useDb().delete(schema.systemProjects).where(eq(schema.systemProjects.id, id)).returning()
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Proyek tidak ditemukan' })
  await logAudit(event, { action: 'delete', entity: 'system_project', entityId: id, summary: `Hapus proyek sistem "${row.name}"` })
  return { ok: true }
})
