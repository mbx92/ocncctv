import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { requireAdmin } from '../../../utils/rbac.js'
import { logAudit } from '../../../utils/audit.js'
import { normalizeProductStatus } from '../../../utils/projectStatus.js'

// Buka lagi proyek yang sudah selesai → Berjalan, mis. untuk menambah item susulan.
// Tanggal selesai dikosongkan (tercatat di log audit) dan diisi lagi saat ditandai selesai.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = Number(getRouterParam(event, 'id'))
  const db = useDb()
  const [existing] = await db.select().from(schema.products).where(eq(schema.products.id, id))
  if (!existing) throw createError({ statusCode: 404, statusMessage: 'Proyek tidak ditemukan' })
  if (normalizeProductStatus(existing.status) !== 'done') {
    throw createError({ statusCode: 400, statusMessage: 'Hanya proyek yang sudah selesai yang bisa dibuka lagi' })
  }
  const [row] = await db
    .update(schema.products)
    .set({ status: 'in_progress', completedAt: null, startedAt: existing.startedAt || existing.completedAt })
    .where(eq(schema.products.id, id))
    .returning()
  await logAudit(event, {
    action: 'update',
    entity: 'product',
    entityId: id,
    summary: `Buka lagi proyek "${row.name}" → Berjalan${existing.completedAt ? ` (sebelumnya selesai ${existing.completedAt})` : ''}`
  })
  return row
})
