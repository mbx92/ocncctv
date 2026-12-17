import { randomUUID } from 'node:crypto'
import { useDb, schema } from '../../../db/index.js'
import { useMinio, minioBucket, ensureBucket } from '../../../utils/minio.js'
import { logAudit } from '../../../utils/audit.js'
import { getProjectOr404, idParam } from '../../../utils/systemProjects.js'
import { DOCUMENT_KINDS } from '../../../../utils/systemExecution.js'

const ALLOWED_EXT = {
  pdf: 'application/pdf',
  png: 'image/png',
  jpg: 'image/jpeg',
  jpeg: 'image/jpeg',
  webp: 'image/webp',
  doc: 'application/msword',
  docx: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  xls: 'application/vnd.ms-excel',
  xlsx: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  zip: 'application/zip',
  txt: 'text/plain'
}
const MAX_SIZE = 50 * 1024 * 1024

// Unggah file (multipart: file, title, kind) atau simpan tautan (JSON: title, kind, url).
export default defineEventHandler(async (event) => {
  const projectId = idParam(event)
  const db = useDb()
  await getProjectOr404(db, projectId)
  const isMultipart = String(getHeader(event, 'content-type') || '').includes('multipart/form-data')
  let values
  if (isMultipart) {
    const parts = await readMultipartFormData(event)
    const file = parts?.find((p) => p.name === 'file' && p.filename)
    if (!file) throw createError({ statusCode: 400, statusMessage: 'File wajib diunggah' })
    const field = (n) => parts.find((p) => p.name === n && !p.filename)?.data?.toString('utf8') || ''
    const ext = (file.filename.split('.').pop() || '').toLowerCase()
    if (!ALLOWED_EXT[ext]) throw createError({ statusCode: 400, statusMessage: `Format .${ext} tidak didukung` })
    if (file.data.length > MAX_SIZE) throw createError({ statusCode: 413, statusMessage: 'Ukuran file maksimal 50 MB' })
    const objectKey = `system-projects/${projectId}/${randomUUID()}.${ext}`
    await ensureBucket()
    await useMinio().putObject(minioBucket(), objectKey, file.data, file.data.length, { 'Content-Type': ALLOWED_EXT[ext] })
    values = {
      title: field('title').trim() || file.filename,
      kind: field('kind'),
      filename: file.filename,
      objectKey,
      sizeBytes: file.data.length,
      contentType: ALLOWED_EXT[ext]
    }
  } else {
    const body = (await readBody(event)) || {}
    const url = String(body.url || '').trim()
    if (!/^https?:\/\//i.test(url)) throw createError({ statusCode: 400, statusMessage: 'Tautan harus diawali http:// atau https://' })
    values = { title: String(body.title || '').trim() || url, kind: body.kind, url }
  }
  values.kind = DOCUMENT_KINDS.some((k) => k.value === values.kind) ? values.kind : 'other'
  values.title = values.title.slice(0, 200)
  const [row] = await db.insert(schema.systemProjectDocuments).values({ ...values, projectId }).returning()
  await logAudit(event, { action: 'create', entity: 'system_project_document', entityId: row.id, summary: `Dokumen "${row.title}" ke proyek sistem ${projectId}` })
  return row
})
