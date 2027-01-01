import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { resolveCustomer } from '../../utils/customers.js'
import { parseProjectBody } from '../../utils/systemProjects.js'

export default defineEventHandler(async (event) => {
  const body = await readBody(event)
  const values = parseProjectBody(body)
  const created = await useDb().transaction(async (tx) => {
    const customer = await resolveCustomer(tx, body)
    const [row] = await tx.insert(schema.systemProjects).values({ ...values, ...customer }).returning()
    return row
  })
  await logAudit(event, { action: 'create', entity: 'system_project', entityId: created.id, summary: `Tambah proyek sistem "${created.name}"` })
  return created
})
