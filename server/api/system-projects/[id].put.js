import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { idParam, parseProjectBody } from '../../utils/systemProjects.js'
import { systemStageLabel } from '../../../utils/systemQuote.js'

// Partial update: hanya field yang dikirim yang diubah (termasuk pindah tahap).
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const values = parseProjectBody(await readBody(event), { partial: true })
  // Jadi proyek investasi: tahap penawaran/deal tidak berlaku lagi.
  if (values.businessModel === 'investment' && !values.stage) {
    const [cur] = await useDb().select({ stage: schema.systemProjects.stage }).from(schema.systemProjects).where(eq(schema.systemProjects.id, id))
    if (cur?.stage === 'quote') values.stage = 'prospect'
    else if (cur?.stage === 'deal') values.stage = 'development'
  }
  const [row] = await useDb()
    .update(schema.systemProjects)
    .set({ ...values, updatedAt: new Date() })
    .where(eq(schema.systemProjects.id, id))
    .returning()
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Proyek tidak ditemukan' })
  await logAudit(event, {
    action: 'update',
    entity: 'system_project',
    entityId: id,
    summary: values.stage ? `Proyek "${row.name}" → ${systemStageLabel(values.stage)}` : `Ubah proyek sistem "${row.name}"`
  })
  return row
})
