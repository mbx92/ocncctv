import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { loadTemplates, parseTemplateBody, replaceTemplateRoles } from '../../utils/systemProjects.js'

export default defineEventHandler(async (event) => {
  const { header, roles } = parseTemplateBody(await readBody(event))
  const db = useDb()
  const id = await db.transaction(async (tx) => {
    const [created] = await tx.insert(schema.systemModuleTemplates).values(header).returning({ id: schema.systemModuleTemplates.id })
    await replaceTemplateRoles(tx, created.id, roles)
    return created.id
  })
  await logAudit(event, { action: 'create', entity: 'system_module_template', entityId: id, summary: `Tambah template modul "${header.name}"` })
  return (await loadTemplates(db, [id]))[0]
})
