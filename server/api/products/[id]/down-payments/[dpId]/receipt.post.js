import { and, eq } from 'drizzle-orm'
import { useDb, schema } from '../../../../../db/index.js'
import { requireAdmin } from '../../../../../utils/rbac.js'
import { activeReceiptsForDownPayments, auditReceipt, issueDownPaymentReceipt } from '../../../../../utils/receipts.js'

// POST /api/products/:id/down-payments/:dpId/receipt — terbitkan kwitansi untuk DP lama (sebelum fitur kwitansi).
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const productId = Number(getRouterParam(event, 'id'))
  const dpId = Number(getRouterParam(event, 'dpId'))
  const db = useDb()
  const receipt = await db.transaction(async (tx) => {
    const [dp] = await tx
      .select()
      .from(schema.projectDownPayments)
      .where(and(eq(schema.projectDownPayments.id, dpId), eq(schema.projectDownPayments.productId, productId)))
    if (!dp) throw createError({ statusCode: 404, statusMessage: 'DP tidak ditemukan' })
    const active = await activeReceiptsForDownPayments(tx, [dp.id])
    if (active.has(dp.id)) {
      throw createError({ statusCode: 409, statusMessage: `DP ini sudah punya kwitansi ${active.get(dp.id).number}` })
    }
    return issueDownPaymentReceipt(tx, dp)
  })
  await auditReceipt(event, 'issue', receipt)
  return { id: receipt.id, number: receipt.number }
})
