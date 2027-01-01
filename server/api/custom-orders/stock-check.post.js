import { useDb, schema } from '../../db/index.js'
import { checkRabStock } from '../../utils/stockReserve.js'

// Cek stok untuk baris RAB yang sedang diketik (belum tentu tersimpan). Tidak mengubah data.
export default defineEventHandler(async (event) => {
  const body = (await readBody(event).catch(() => null)) || {}
  const lines = Array.isArray(body.lines) ? body.lines.slice(0, 300) : []
  return { lines: await checkRabStock(useDb(), schema, { lines, orderId: Number(body.orderId) || null }) }
})
