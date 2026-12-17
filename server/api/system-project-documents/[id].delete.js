import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { useMinio, minioBucket } from '../../utils/minio.js'
import { logAudit } from '../../utils/audit.js'
import { idParam } from '../../utils/systemProjects.js'

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const db = useDb()
  const [doc] = await db.delete(schema.systemProjectDocuments).where(eq(schema.systemProjectDocuments.id, id)).returning()
  if (!doc) throw createError({ statusCode: 404, statusMessage: 'Dokumen tidak ditemukan' })
  if (doc.objectKey) await useMinio().removeObject(minioBucket(), doc.objectKey).catch(() => {})
  await logAudit(event, { action: 'delete', entity: 'system_project_document', entityId: id, summary: `Hapus dokumen "${doc.title}"` })
  return { ok: true }
})
