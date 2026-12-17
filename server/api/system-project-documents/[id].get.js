import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { useMinio, minioBucket } from '../../utils/minio.js'
import { idParam } from '../../utils/systemProjects.js'

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const [doc] = await useDb().select().from(schema.systemProjectDocuments).where(eq(schema.systemProjectDocuments.id, id))
  if (!doc) throw createError({ statusCode: 404, statusMessage: 'Dokumen tidak ditemukan' })
  if (doc.url) return sendRedirect(event, doc.url, 302)
  const stream = await useMinio().getObject(minioBucket(), doc.objectKey)
  setResponseHeaders(event, {
    'Content-Type': doc.contentType || 'application/octet-stream',
    'Content-Length': String(doc.sizeBytes || 0),
    'Content-Disposition': `${getQuery(event).download ? 'attachment' : 'inline'}; filename="${encodeURIComponent(doc.filename || 'dokumen')}"`
  })
  return sendStream(event, stream)
})
