import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { requireAdmin } from '../../../utils/rbac.js'
import { logAudit } from '../../../utils/audit.js'
import { applyStockCount, parseCountInput, previewStockCount } from '../../../utils/stockCount.js'

// Stok opname. body: { date, note, preview, lines: [{ itemType, itemId, counted, expected }] }.
// Baris tanpa itemId = barang baru { name, unit, pricePerUnit }. preview: true hanya menghitung selisih.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const body = await readBody(event)
  const input = parseCountInput(body)
  const db = useDb()
  if (body.preview === true) return { saved: false, lines: await previewStockCount(db, schema, input) }

  const [user] = await db.select({ username: schema.users.username }).from(schema.users).where(eq(schema.users.id, event.context.auth.id))
  const { count, lines } = await db.transaction((tx) => applyStockCount(tx, schema, { ...input, username: user?.username || null }))
  const changed = lines.filter((l) => l.diff !== 0).length
  await logAudit(event, {
    action: 'create',
    entity: 'stock_count',
    entityId: count.id,
    summary: `Stok opname ${count.date}: ${lines.length} barang dihitung, ${changed} berubah`
  })
  return { saved: true, id: count.id, date: count.date, lines }
})
