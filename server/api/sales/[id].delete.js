import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { auditReceipt, voidReceiptsWhere } from '../../utils/receipts.js'

export default defineEventHandler(async (event) => {
  const id = Number(getRouterParam(event, 'id'))
  const db = useDb()
  const voided = await db.transaction(async (tx) => {
    const voided = await voidReceiptsWhere(tx, { saleId: id })
    await tx.delete(schema.sales).where(eq(schema.sales.id, id))
    return voided
  })
  for (const r of voided) await auditReceipt(event, 'void', r)
  await logAudit(event, { action: 'delete', entity: 'sale', entityId: id, summary: `Hapus penjualan id ${id}` })
  return { ok: true }
})
