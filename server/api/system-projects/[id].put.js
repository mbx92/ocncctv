import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { resolveCustomer } from '../../utils/customers.js'
import { idParam, parseProjectBody } from '../../utils/systemProjects.js'
import { systemStageLabel } from '../../../utils/systemQuote.js'

// Partial update: hanya field yang dikirim yang diubah (termasuk pindah tahap).
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const body = (await readBody(event)) || {}
  const values = parseProjectBody(body, { partial: true })
  // Jadi proyek investasi: tahap penawaran/deal tidak berlaku lagi.
  if (values.businessModel === 'investment' && !values.stage) {
    const [cur] = await useDb().select({ stage: schema.systemProjects.stage }).from(schema.systemProjects).where(eq(schema.systemProjects.id, id))
    if (cur?.stage === 'quote') values.stage = 'prospect'
    else if (cur?.stage === 'deal') values.stage = 'development'
  }
  const row = await useDb().transaction(async (tx) => {
    if (values.customerName || Number(body.customerId) > 0) {
      const [existing] = await tx.select({ customerId: schema.systemProjects.customerId, customerName: schema.systemProjects.customerName }).from(schema.systemProjects).where(eq(schema.systemProjects.id, id))
      Object.assign(values, await resolveCustomer(tx, body, existing))
    }
    const [updated] = await tx
      .update(schema.systemProjects)
      .set({ ...values, updatedAt: new Date() })
      .where(eq(schema.systemProjects.id, id))
      .returning()
    return updated
  })
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Proyek tidak ditemukan' })
  await logAudit(event, {
    action: 'update',
    entity: 'system_project',
    entityId: id,
    summary: values.stage ? `Proyek "${row.name}" → ${systemStageLabel(values.stage)}` : `Ubah proyek sistem "${row.name}"`
  })
  return row
})
