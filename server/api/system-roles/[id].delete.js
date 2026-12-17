import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { requireAdmin } from '../../utils/rbac.js'
import { logAudit } from '../../utils/audit.js'
import { idParam } from '../../utils/systemProjects.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = idParam(event)
  const db = useDb()
  const [used] = await db
    .select({ id: schema.systemModuleTemplateRoles.id })
    .from(schema.systemModuleTemplateRoles)
    .where(eq(schema.systemModuleTemplateRoles.roleId, id))
    .limit(1)
  if (used) {
    throw createError({ statusCode: 409, statusMessage: 'Peran dipakai di template modul. Nonaktifkan saja.' })
  }
  const [row] = await db.delete(schema.systemRoles).where(eq(schema.systemRoles.id, id)).returning()
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Peran tidak ditemukan' })
  await logAudit(event, { action: 'delete', entity: 'system_role', entityId: id, summary: `Hapus peran "${row.name}"` })
  return { ok: true }
})
