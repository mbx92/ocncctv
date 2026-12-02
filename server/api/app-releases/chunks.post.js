import { requireAdmin } from '../../utils/rbac.js'
import { withStep } from '../../utils/stepError.js'
import { parseChunkCount, parseUploadId, saveChunk } from '../../utils/appReleaseUpload.js'

// POST /api/app-releases/chunks?uploadId=<uuid>&index=0&total=12  (body: potongan APK mentah)
// Setelah semua potongan terkirim, panggil POST /api/app-releases { uploadId, total, filename, ... }.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const q = getQuery(event)
  const uploadId = parseUploadId(q.uploadId)
  const total = parseChunkCount(q.total)
  const index = Number(q.index)
  const data = await withStep('menerima potongan upload', () => readRawBody(event, false))
  await saveChunk(uploadId, index, total, data)
  return { ok: true, index }
})
