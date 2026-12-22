import { logAudit } from '../../../utils/audit.js'
import { revokeGrant } from '../../../utils/mcpGrants.js'

export default defineEventHandler(async (event) => {
  const id = Number(getRouterParam(event, 'id'))
  const row = Number.isInteger(id) ? await revokeGrant(event.context.auth, id) : null
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Sambungan tidak ditemukan' })
  await logAudit(event, { action: 'delete', entity: 'mcp_grant', entityId: id, summary: `Putuskan sambungan ${row.clientName}` })
  return { ok: true }
})
