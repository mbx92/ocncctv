import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { parseProjectBody } from '../../utils/systemProjects.js'

export default defineEventHandler(async (event) => {
  const values = parseProjectBody(await readBody(event))
  const [created] = await useDb().insert(schema.systemProjects).values(values).returning()
  await logAudit(event, { action: 'create', entity: 'system_project', entityId: created.id, summary: `Tambah proyek sistem "${created.name}"` })
  return created
})
