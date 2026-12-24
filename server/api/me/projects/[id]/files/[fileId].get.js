import { useMinio, minioBucket } from '../../../../../utils/minio.js'
import { loadTechnicianFiles, requireLinkedTechnicianId, requireTechnicianProject } from '../../../../../utils/technicianWork.js'

// Foto dan denah proyek, hanya untuk teknisi yang tercatat di proyek itu.
export default defineEventHandler(async (event) => {
  const technicianId = await requireLinkedTechnicianId(event)
  const productId = Number(getRouterParam(event, 'id')) || 0
  const fileId = Number(getRouterParam(event, 'fileId')) || 0
  await requireTechnicianProject(technicianId, productId)
  const file = (await loadTechnicianFiles(productId)).find((f) => f.id === fileId)
  if (!file) throw createError({ statusCode: 404, statusMessage: 'File tidak ditemukan' })

  const stream = await useMinio().getObject(minioBucket(), file.objectKey)
  setResponseHeaders(event, {
    'Content-Type': file.contentType,
    'Content-Length': String(file.sizeBytes),
    'Content-Disposition': `inline; filename="${encodeURIComponent(file.filename)}"`,
    'X-Content-Type-Options': 'nosniff'
  })
  return sendStream(event, stream)
})
