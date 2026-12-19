import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { normalizeProductStatus, parseYmd } from '../../../utils/projectStatus.js'
import { localDateStr } from '../../../utils/dates.js'
import { describeSurplusChanges, syncProjectPurchaseSurplus } from '../../../utils/projectSurplus.js'

export default defineEventHandler(async (event) => {
  const id = Number(getRouterParam(event, 'id'))
  const body = await readBody(event).catch(() => ({}))
  const completedAt = parseYmd(body?.date) || localDateStr()
  const db = useDb()
  const [existing] = await db.select().from(schema.products).where(eq(schema.products.id, id))
  if (!existing) throw createError({ statusCode: 404, statusMessage: 'Proyek tidak ditemukan' })
  if (normalizeProductStatus(existing.status) !== 'in_progress') {
    throw createError({ statusCode: 400, statusMessage: 'Hanya proyek yang sudah dimulai yang bisa diselesaikan' })
  }
  if (completedAt > localDateStr()) {
    throw createError({ statusCode: 400, statusMessage: 'Tanggal selesai tidak boleh melewati hari ini' })
  }
  if (existing.startedAt && completedAt < String(existing.startedAt)) {
    throw createError({ statusCode: 400, statusMessage: 'Tanggal selesai tidak boleh sebelum tanggal mulai' })
  }
  const { row, stockChanges } = await db.transaction(async (tx) => {
    // Barang yang dibeli tapi tidak jadi dipakai masuk stok sebelum proyek dikunci.
    const changes = await syncProjectPurchaseSurplus(tx, schema, id)
    const [updated] = await tx
      .update(schema.products)
      .set({ status: 'done', completedAt })
      .where(eq(schema.products.id, id))
      .returning()
    return { row: updated, stockChanges: changes }
  })
  await logAudit(event, {
    action: 'update',
    entity: 'product',
    entityId: id,
    summary: `Selesai proyek "${row.name}" (${completedAt})${
      stockChanges.length ? ` · ${describeSurplusChanges(stockChanges)}` : ''
    }`
  })
  return { ...row, stockChanges }
})
