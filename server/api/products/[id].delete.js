import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { requireAdmin } from '../../utils/rbac.js'
import { logAudit } from '../../utils/audit.js'
import { restoreMaterialUsageStock } from '../../utils/materialUsage.js'
import { restoreProjectLotMoves } from '../../utils/packagingLots.js'
import { restoreProjectPackagingStock } from '../../utils/packagingStock.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = Number(getRouterParam(event, 'id'))
  const db = useDb()
  const existing = await db.select().from(schema.products).where(eq(schema.products.id, id))
  try {
    await db.transaction(async (tx) => {
      await restoreMaterialUsageStock(tx, schema, id)
      await restoreProjectPackagingStock(tx, schema, id)
      await restoreProjectLotMoves(tx, schema, id)
      await tx.delete(schema.products).where(eq(schema.products.id, id))
    })
  } catch (e) {
    throw createError({
      statusCode: 409,
      statusMessage: 'Proyek punya data penjualan, tidak bisa dihapus. Tandai selesai saja.'
    })
  }
  await logAudit(event, { action: 'delete', entity: 'product', entityId: id, summary: `Hapus proyek "${existing[0]?.name || id}"` })
  return { ok: true }
})
