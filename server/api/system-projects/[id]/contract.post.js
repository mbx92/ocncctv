import { useDb } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { getSettings } from '../../../utils/settings.js'
import { getProjectOr404, idParam } from '../../../utils/systemProjects.js'
import { createContract } from '../../../utils/systemExecution.js'

// Deal → kontrak: salin termin & modul dari penawaran disetujui, isi data kontrak.
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const body = (await readBody(event)) || {}
  const db = useDb()
  const { systemSubtotalRounding } = await getSettings()
  const result = await db.transaction(async (tx) => {
    const project = await getProjectOr404(tx, id)
    return createContract(tx, project, body, systemSubtotalRounding)
  })
  await logAudit(event, {
    action: 'update',
    entity: 'system_project',
    entityId: id,
    summary: `Kontrak ${result.contractNumber} dibuat dari ${result.quote.number} v${result.quote.version}`
  })
  return { ok: true }
})
