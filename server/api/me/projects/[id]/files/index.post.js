import { randomUUID } from 'node:crypto'
import { useDb, schema } from '../../../../../db/index.js'
import { useMinio, minioBucket, ensureBucket } from '../../../../../utils/minio.js'
import { logAudit } from '../../../../../utils/audit.js'
import { requireLinkedTechnicianId, requireTechnicianProject } from '../../../../../utils/technicianWork.js'

const PHOTO_TYPES = { png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', webp: 'image/webp' }
const MAX_SIZE = 20 * 1024 * 1024

export default defineEventHandler(async (event) => {
  const technicianId = await requireLinkedTechnicianId(event)
  const productId = Number(getRouterParam(event, 'id')) || 0
  const { project } = await requireTechnicianProject(technicianId, productId)

  const file = (await readMultipartFormData(event))?.find((p) => p.name === 'file' && p.filename)
  if (!file) throw createError({ statusCode: 400, statusMessage: 'Pilih foto dulu' })
  const ext = (file.filename.split('.').pop() || '').toLowerCase()
  const contentType = PHOTO_TYPES[ext]
  if (!contentType) throw createError({ statusCode: 400, statusMessage: 'Hanya foto JPG, PNG, atau WebP' })
  if (file.data.length > MAX_SIZE) throw createError({ statusCode: 413, statusMessage: 'Ukuran foto maksimal 20 MB' })

  const objectKey = `products/${productId}/${randomUUID()}.${ext}`
  await ensureBucket()
  await useMinio().putObject(minioBucket(), objectKey, file.data, file.data.length, { 'Content-Type': contentType })
  const [row] = await useDb()
    .insert(schema.productFiles)
    .values({ productId, filename: file.filename, objectKey, sizeBytes: file.data.length, contentType })
    .returning()
  await logAudit(event, { action: 'create', entity: 'product_file', entityId: row.id, summary: `Teknisi menambah foto "${row.filename}" ke proyek ${project.name}` })
  return { id: row.id, filename: row.filename, sizeBytes: row.sizeBytes, contentType: row.contentType, createdAt: row.createdAt }
})
