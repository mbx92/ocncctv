import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { savePackagingLink } from '../../utils/packagingMatch.js'

// Ingat bahwa barang RAB ini sama dengan barang stok tertentu. packagingId null = tidak ada yang sama.
export default defineEventHandler(async (event) => {
  const body = (await readBody(event).catch(() => null)) || {}
  const name = String(body.name || '').trim()
  if (!name) throw createError({ statusCode: 400, statusMessage: 'Nama barang wajib diisi' })
  const db = useDb()
  const packagingId = body.packagingId == null ? null : Number(body.packagingId)
  let item = null
  if (packagingId != null) {
    ;[item] = Number.isInteger(packagingId) ? await db.select().from(schema.packaging).where(eq(schema.packaging.id, packagingId)) : []
    if (!item) throw createError({ statusCode: 404, statusMessage: 'Barang stok tidak ditemukan' })
  }
  await savePackagingLink(db, schema, { name, code: body.code }, packagingId)
  await logAudit(event, {
    action: 'update', entity: 'packaging', entityId: packagingId,
    summary: item ? `Barang RAB "${name}" dicocokkan dengan stok "${item.name}"` : `Barang RAB "${name}" ditandai tidak ada di stok`
  })
  return { ok: true }
})
