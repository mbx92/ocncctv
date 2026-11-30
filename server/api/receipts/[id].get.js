import { useDb } from '../../db/index.js'
import { buildReceiptPayload } from '../../utils/receiptPayload.js'

// GET /api/receipts/:id — isi kwitansi (admin/staf).
export default defineEventHandler(async (event) => {
  const id = Number(getRouterParam(event, 'id'))
  if (!Number.isInteger(id) || id <= 0) throw createError({ statusCode: 404, statusMessage: 'Kwitansi tidak ditemukan' })
  return buildReceiptPayload(useDb(), id)
})
