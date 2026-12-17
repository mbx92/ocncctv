import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { getInvestmentReturnOr404, idParam } from '../../utils/systemProjects.js'

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const db = useDb()
  const row = await getInvestmentReturnOr404(db, id)
  await db.delete(schema.systemInvestmentReturns).where(eq(schema.systemInvestmentReturns.id, id))
  await logAudit(event, { action: 'delete', entity: 'system_investment_return', entityId: id, summary: `Hapus hasil investasi ${row.date}` })
  return { ok: true }
})
