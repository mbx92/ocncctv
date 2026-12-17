import { eq, inArray } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { getQuoteOr404, idParam } from '../../../utils/systemProjects.js'

// "Perbarui ke tarif terbaru": salin ulang tarif & biaya dari Pengaturan → Harga
// ke semua baris peran di draf ini.
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const db = useDb()
  const quote = await getQuoteOr404(db, id)
  if (quote.status !== 'draft') throw createError({ statusCode: 409, statusMessage: 'Hanya draf yang bisa diperbarui' })
  const modules = await db.select({ id: schema.systemQuoteModules.id }).from(schema.systemQuoteModules).where(eq(schema.systemQuoteModules.quoteId, id))
  if (!modules.length) return { updated: 0 }
  const lines = await db.select().from(schema.systemQuoteModuleRoles).where(inArray(schema.systemQuoteModuleRoles.moduleId, modules.map((m) => m.id)))
  const roles = new Map((await db.select().from(schema.systemRoles)).map((r) => [r.id, r]))
  let updated = 0
  await db.transaction(async (tx) => {
    for (const line of lines) {
      const role = line.roleId ? roles.get(line.roleId) : null
      if (!role) continue
      if (role.dayRate === line.dayRate && role.dayCost === line.dayCost && role.name === line.roleName) continue
      await tx.update(schema.systemQuoteModuleRoles)
        .set({ dayRate: role.dayRate, dayCost: role.dayCost, roleName: role.name })
        .where(eq(schema.systemQuoteModuleRoles.id, line.id))
      updated++
    }
  })
  if (updated) {
    await logAudit(event, { action: 'update', entity: 'system_quote', entityId: id, summary: `Perbarui tarif ${quote.number} v${quote.version} (${updated} baris)` })
  }
  return { updated }
})
