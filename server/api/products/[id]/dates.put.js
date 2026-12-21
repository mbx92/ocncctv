import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { requireAdmin } from '../../../utils/rbac.js'
import { logAudit } from '../../../utils/audit.js'
import { normalizeProductStatus, parseYmd } from '../../../utils/projectStatus.js'
import { localDateStr } from '../../../utils/dates.js'

// Koreksi tanggal mulai / selesai proyek (mis. lupa menekan Mulai/Selesai di hari-H).
// Hanya tanggal informasi — tidak mengubah status, stok, atau keuangan.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = Number(getRouterParam(event, 'id'))
  const body = await readBody(event).catch(() => ({}))
  const db = useDb()
  const [existing] = await db.select().from(schema.products).where(eq(schema.products.id, id))
  if (!existing) throw createError({ statusCode: 404, statusMessage: 'Proyek tidak ditemukan' })
  const phase = normalizeProductStatus(existing.status)
  if (phase !== 'in_progress' && phase !== 'done') {
    throw createError({ statusCode: 400, statusMessage: 'Tanggal hanya bisa dikoreksi untuk proyek yang sudah dimulai' })
  }

  const has = (k) => Object.prototype.hasOwnProperty.call(body || {}, k)
  const patch = {}
  if (has('startedAt')) {
    const v = parseYmd(body.startedAt)
    if (!v) throw createError({ statusCode: 400, statusMessage: 'Tanggal mulai wajib diisi' })
    patch.startedAt = v
  }
  if (has('completedAt')) {
    if (phase !== 'done') throw createError({ statusCode: 400, statusMessage: 'Proyek belum selesai' })
    const v = parseYmd(body.completedAt)
    if (!v) throw createError({ statusCode: 400, statusMessage: 'Tanggal selesai wajib diisi' })
    patch.completedAt = v
  }
  if (!Object.keys(patch).length) return existing

  const today = localDateStr()
  const startedAt = patch.startedAt ?? existing.startedAt
  const completedAt = patch.completedAt ?? existing.completedAt
  if ((patch.startedAt && patch.startedAt > today) || (patch.completedAt && patch.completedAt > today)) {
    throw createError({ statusCode: 400, statusMessage: 'Tanggal tidak boleh melewati hari ini' })
  }
  if (startedAt && completedAt && String(completedAt) < String(startedAt)) {
    throw createError({ statusCode: 400, statusMessage: 'Tanggal selesai tidak boleh sebelum tanggal mulai' })
  }

  const [row] = await db.update(schema.products).set(patch).where(eq(schema.products.id, id)).returning()
  const parts = []
  if (patch.startedAt && patch.startedAt !== existing.startedAt) parts.push(`mulai ${existing.startedAt || '—'} → ${patch.startedAt}`)
  if (patch.completedAt && patch.completedAt !== existing.completedAt) parts.push(`selesai ${existing.completedAt || '—'} → ${patch.completedAt}`)
  if (parts.length) {
    await logAudit(event, {
      action: 'update',
      entity: 'product',
      entityId: id,
      summary: `Koreksi tanggal proyek "${row.name}": ${parts.join(', ')}`
    })
  }
  return row
})
