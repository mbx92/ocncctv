import { asc } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { loadStockReservations } from '../../utils/stockReserve.js'

export default defineEventHandler(async () => {
  const db = useDb()
  const rows = await db.select().from(schema.packaging).orderBy(asc(schema.packaging.name))
  const reservations = await loadStockReservations(db, schema)
  return rows.map((row) => {
    const info = reservations.get(row.id)
    return {
      ...row,
      reservedQuantity: info?.reserved || 0,
      freeQuantity: info?.free || 0,
      reservedBy: (info?.projects || []).map(({ projectId, name, quantity }) => ({ projectId, name, quantity }))
    }
  })
})
