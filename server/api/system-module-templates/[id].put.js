import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { idParam, loadTemplates, parseTemplateBody, replaceTemplateRoles } from '../../utils/systemProjects.js'

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const { header, roles } = parseTemplateBody(await readBody(event))
  const db = useDb()
  await db.transaction(async (tx) => {
    const [row] = await tx.update(schema.systemModuleTemplates).set(header).where(eq(schema.systemModuleTemplates.id, id)).returning({ id: schema.systemModuleTemplates.id })
    if (!row) throw createError({ statusCode: 404, statusMessage: 'Template tidak ditemukan' })
    await replaceTemplateRoles(tx, id, roles)
  })
  await logAudit(event, { action: 'update', entity: 'system_module_template', entityId: id, summary: `Ubah template modul "${header.name}"` })
  return (await loadTemplates(db, [id]))[0]
})
