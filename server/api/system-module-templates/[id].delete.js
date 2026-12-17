import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { idParam } from '../../utils/systemProjects.js'

// Modul di penawaran yang sudah memakai template ini tetap utuh (templateId jadi null).
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const [row] = await useDb().delete(schema.systemModuleTemplates).where(eq(schema.systemModuleTemplates.id, id)).returning()
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Template tidak ditemukan' })
  await logAudit(event, { action: 'delete', entity: 'system_module_template', entityId: id, summary: `Hapus template modul "${row.name}"` })
  return { ok: true }
})
