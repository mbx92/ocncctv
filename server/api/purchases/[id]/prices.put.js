import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { correctPurchasePrices } from '../../../utils/supplierPurchase.js'

const rp = (n) => `Rp ${n.toLocaleString('id-ID')}`

// Koreksi harga, ongkir, dan fee pembelian tanpa mengubah stok.
export default defineEventHandler(async (event) => {
  const id = Number(getRouterParam(event, 'id'))
  if (!Number.isInteger(id) || id <= 0) {
    throw createError({ statusCode: 400, statusMessage: 'Pembelian tidak valid' })
  }
  const body = (await readBody(event)) || {}
  const { purchase, previousTotal } = await useDb().transaction((tx) => correctPurchasePrices(tx, schema, id, body))

  await logAudit(event, {
    action: 'update',
    entity: 'supplier_purchase',
    entityId: id,
    summary: `Koreksi harga pembelian ke "${purchase.supplier}" ${rp(previousTotal)} → ${rp(purchase.totalAmount)}`
  })
  return { ...purchase, previousTotal }
})
