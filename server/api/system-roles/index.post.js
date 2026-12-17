import { useDb, schema } from '../../db/index.js'
import { requireAdmin } from '../../utils/rbac.js'
import { logAudit } from '../../utils/audit.js'
import { parseRoleBody } from '../../utils/systemProjects.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const values = parseRoleBody(await readBody(event))
  const [created] = await useDb().insert(schema.systemRoles).values(values).returning()
  await logAudit(event, { action: 'create', entity: 'system_role', entityId: created.id, summary: `Tambah peran "${created.name}"` })
  return created
})
