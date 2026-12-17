import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { getInvestmentReturnOr404, idParam, parseInvestmentReturn } from '../../utils/systemProjects.js'

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const db = useDb()
  await getInvestmentReturnOr404(db, id)
  const values = parseInvestmentReturn((await readBody(event)) || {})
  const [row] = await db.update(schema.systemInvestmentReturns).set(values).where(eq(schema.systemInvestmentReturns.id, id)).returning()
  await logAudit(event, { action: 'update', entity: 'system_investment_return', entityId: id, summary: `Ubah hasil investasi ${values.date}` })
  return row
})
