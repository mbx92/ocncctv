import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { requireAdmin } from '../../utils/rbac.js'
import { logAudit } from '../../utils/audit.js'
import { resolveCustomer } from '../../utils/customers.js'
import { parseJobType } from '../../utils/jobType.js'
import { sanitizeText } from '../../utils/sanitizeText.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = Number(getRouterParam(event, 'id'))
  const body = await readBody(event)
  const db = useDb()
  const patch = {
    name: body.name,
    description: body.description || null
  }
  let customerName
  if ('customerName' in body) {
    customerName = sanitizeText(body.customerName || '') || null
    if (!customerName) {
      const linkedRab = await db
        .select({ id: schema.customOrders.id })
        .from(schema.customOrders)
        .where(eq(schema.customOrders.projectId, id))
        .limit(1)
      if (linkedRab.length) {
        throw createError({
          statusCode: 400,
          statusMessage: 'Nama pelanggan wajib karena proyek sudah punya RAB'
        })
      }
    }
  }
  if ('jobType' in body) {
    patch.jobType = parseJobType(body.jobType)
  }
  if ('seriesId' in body) {
    const seriesId = body.seriesId === '' || body.seriesId == null ? null : Number(body.seriesId)
    patch.seriesId = Number.isInteger(seriesId) && seriesId > 0 ? seriesId : null
  }
  if (body.stockQuantity !== undefined && body.stockQuantity !== '') {
    patch.stockQuantity = Math.max(Math.round(Number(body.stockQuantity) || 0), 0)
  }
  const rows = await db.transaction(async (tx) => {
    if (customerName !== undefined) {
      const [existing] = await tx.select({ customerId: schema.products.customerId, customerName: schema.products.customerName }).from(schema.products).where(eq(schema.products.id, id))
      Object.assign(patch, await resolveCustomer(tx, body, existing))
    }
    const updated = await tx
      .update(schema.products)
      .set(patch)
      .where(eq(schema.products.id, id))
      .returning()
    if (!updated.length) throw createError({ statusCode: 404, statusMessage: 'Proyek tidak ditemukan' })
    if (patch.customerName) {
      await tx
        .update(schema.customOrders)
        .set({ customerName: patch.customerName, customerId: patch.customerId })
        .where(eq(schema.customOrders.projectId, id))
    }
    return updated
  })
  await logAudit(event, { action: 'update', entity: 'product', entityId: id, summary: `Ubah info proyek "${rows[0].name}"` })
  return rows[0]
})
