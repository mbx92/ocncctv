import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { idParam } from '../../utils/systemProjects.js'
import { parseChangeRequestBody, crCode } from '../../utils/systemChangeRequests.js'

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const values = parseChangeRequestBody(await readBody(event))
  const db = useDb()
  const [cr] = await db.select().from(schema.systemChangeRequests).where(eq(schema.systemChangeRequests.id, id))
  if (!cr) throw createError({ statusCode: 404, statusMessage: 'Change request tidak ditemukan' })
  if (cr.status !== 'proposed') throw createError({ statusCode: 409, statusMessage: 'Hanya CR yang masih diajukan yang bisa diubah' })
  const [row] = await db.update(schema.systemChangeRequests).set(values).where(eq(schema.systemChangeRequests.id, id)).returning()
  await logAudit(event, { action: 'update', entity: 'system_change_request', entityId: id, summary: `Ubah ${crCode(row.seq)} "${row.title}"` })
  return row
})
