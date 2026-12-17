import { eq, max } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { getProjectOr404, idParam } from '../../../utils/systemProjects.js'
import { parseChangeRequestBody } from '../../../utils/systemChangeRequests.js'

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const values = parseChangeRequestBody(await readBody(event))
  const db = useDb()
  await getProjectOr404(db, id)
  const [{ m }] = await db.select({ m: max(schema.systemChangeRequests.seq) }).from(schema.systemChangeRequests)
    .where(eq(schema.systemChangeRequests.projectId, id))
  const [row] = await db.insert(schema.systemChangeRequests).values({ ...values, projectId: id, seq: (m || 0) + 1 }).returning()
  await logAudit(event, { action: 'create', entity: 'system_change_request', entityId: row.id, summary: `CR-${String(row.seq).padStart(2, '0')} "${row.title}"` })
  return row
})
