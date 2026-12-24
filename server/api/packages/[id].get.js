import { and, desc, eq, gt } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { loadPackageLines, withPackageTotals } from '../../utils/packages.js'

export default defineEventHandler(async (event) => {
  const id = Number(getRouterParam(event, 'id'))
  const db = useDb()
  const [row] = await db.select().from(schema.packages).where(eq(schema.packages.id, id))
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Paket tidak ditemukan' })
  const lineMap = await loadPackageLines(db, [id])
  const [link] = await db
    .select({ token: schema.packageShareLinks.token, expiresAt: schema.packageShareLinks.expiresAt })
    .from(schema.packageShareLinks)
    .where(and(eq(schema.packageShareLinks.packageId, id), gt(schema.packageShareLinks.expiresAt, new Date())))
    .orderBy(desc(schema.packageShareLinks.id))
    .limit(1)
  return {
    ...withPackageTotals(row, lineMap.get(id) || []),
    share: link ? { path: `/p/${link.token}`, expiresAt: link.expiresAt } : null
  }
})
