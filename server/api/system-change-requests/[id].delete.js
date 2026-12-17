import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { idParam } from '../../utils/systemProjects.js'
import { crCode } from '../../utils/systemChangeRequests.js'

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const db = useDb()
  const [cr] = await db.select().from(schema.systemChangeRequests).where(eq(schema.systemChangeRequests.id, id))
  if (!cr) throw createError({ statusCode: 404, statusMessage: 'Change request tidak ditemukan' })
  if (!['proposed', 'rejected'].includes(cr.status)) throw createError({ statusCode: 409, statusMessage: 'CR yang sudah disetujui tidak bisa dihapus' })
  await db.delete(schema.systemChangeRequests).where(eq(schema.systemChangeRequests.id, id))
  await logAudit(event, { action: 'delete', entity: 'system_change_request', entityId: id, summary: `Hapus ${crCode(cr.seq)} "${cr.title}"` })
  return { ok: true }
})
