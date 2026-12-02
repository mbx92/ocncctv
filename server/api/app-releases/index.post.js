import { requireAdmin } from '../../utils/rbac.js'
import {
  assembleChunks,
  discardUpload,
  parseChunkCount,
  parseUploadId,
  publishRelease
} from '../../utils/appReleaseUpload.js'
import { withStep } from '../../utils/stepError.js'

function field(parts, name) {
  const part = parts.find((p) => p.name === name && !p.filename)
  return part ? part.data.toString('utf8').trim() : ''
}

// POST /api/app-releases
//  - JSON { uploadId, total, filename, notes, mandatory, platform } → menyusun potongan dari /chunks (dipakai web).
//  - multipart: file=<apk>, notes, mandatory=1, platform → unggah langsung (APK kecil / curl).
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const type = String(getRequestHeader(event, 'content-type') || '')

  if (type.includes('multipart/form-data')) {
    const parts = (await readMultipartFormData(event)) || []
    const file = parts.find((p) => p.name === 'file' && p.filename)
    if (!file) throw createError({ statusCode: 400, statusMessage: 'File APK wajib diunggah (field "file")' })
    return publishRelease(event, {
      data: file.data,
      filename: file.filename,
      notes: field(parts, 'notes'),
      mandatory: field(parts, 'mandatory'),
      platform: field(parts, 'platform')
    })
  }

  const body = (await readBody(event)) || {}
  const uploadId = parseUploadId(body.uploadId)
  const total = parseChunkCount(body.total)
  try {
    const data = await withStep('menyusun potongan upload', () => assembleChunks(uploadId, total))
    return await publishRelease(event, {
      data,
      filename: body.filename,
      notes: body.notes,
      mandatory: body.mandatory,
      platform: body.platform
    })
  } finally {
    await discardUpload(uploadId)
  }
})
