import { useDb, schema } from '../../db/index.js'
import { requireAdmin } from '../../utils/rbac.js'
import { getCustomerOr404 } from '../../utils/customers.js'

// Ingat bahwa dua nama mirip memang dua pelanggan, supaya tidak ditanyakan lagi.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const { ids } = (await readBody(event)) || {}
  const [aId, bId] = (Array.isArray(ids) ? ids : []).map(Number).sort((a, b) => a - b)
  const db = useDb()
  await getCustomerOr404(db, aId)
  await getCustomerOr404(db, bId)
  if (aId === bId) throw createError({ statusCode: 400, statusMessage: 'Pilih dua pelanggan yang berbeda' })
  await db.insert(schema.customerDistinct).values({ aId, bId }).onConflictDoNothing()
  return { ok: true }
})
