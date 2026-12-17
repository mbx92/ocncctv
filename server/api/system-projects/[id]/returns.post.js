import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { getProjectOr404, idParam, parseInvestmentReturn } from '../../../utils/systemProjects.js'

// Catat hasil yang diterima dari partner untuk proyek investasi.
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const db = useDb()
  const project = await getProjectOr404(db, id)
  if (project.businessModel !== 'investment') {
    throw createError({ statusCode: 400, statusMessage: 'Hasil investasi hanya untuk proyek jenis investasi' })
  }
  const values = parseInvestmentReturn((await readBody(event)) || {})
  const [row] = await db.insert(schema.systemInvestmentReturns).values({ ...values, projectId: id }).returning()
  await logAudit(event, {
    action: 'create', entity: 'system_investment_return', entityId: row.id,
    summary: `Hasil investasi "${project.name}" ${values.date} Rp ${values.amount.toLocaleString('id-ID')}`
  })
  return row
})
