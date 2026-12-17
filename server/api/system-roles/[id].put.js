import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { requireAdmin } from '../../utils/rbac.js'
import { logAudit } from '../../utils/audit.js'
import { idParam, parseRoleBody } from '../../utils/systemProjects.js'

// Mengubah tarif hanya berlaku untuk penawaran baru; penawaran lama menyimpan salinan tarifnya.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = idParam(event)
  const values = parseRoleBody(await readBody(event))
  const [row] = await useDb().update(schema.systemRoles).set(values).where(eq(schema.systemRoles.id, id)).returning()
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Peran tidak ditemukan' })
  await logAudit(event, { action: 'update', entity: 'system_role', entityId: id, summary: `Ubah peran "${row.name}"` })
  return row
})
