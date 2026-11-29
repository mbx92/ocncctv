import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { useMinio, minioBucket } from '../../utils/minio.js'
import { requireAdmin } from '../../utils/rbac.js'
import { logAudit } from '../../utils/audit.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = Number(getRouterParam(event, 'id'))
  const db = useDb()
  const rows = await db.select().from(schema.appReleases).where(eq(schema.appReleases.id, id))
  const row = rows[0]
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Rilis tidak ditemukan' })
  try {
    await useMinio().removeObject(minioBucket(), row.objectKey)
  } catch {
    // File sudah hilang di MinIO — catatannya tetap dihapus.
  }
  await db.delete(schema.appReleases).where(eq(schema.appReleases.id, id))
  await logAudit(event, {
    action: 'delete',
    entity: 'app_release',
    entityId: id,
    summary: `Hapus rilis aplikasi tablet ${row.versionName} (build ${row.versionCode})`
  })
  return { ok: true }
})
