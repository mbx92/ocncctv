import { useDb } from '../../../../db/index.js'
import { requireAdmin } from '../../../../utils/rbac.js'
import { getSettings } from '../../../../utils/settings.js'
import { clientOrThrow } from '../../../../utils/subscriptionService.js'
import { listAppLogs, uuidParam } from '../../../../utils/coolifyMonitor.js'

// Isi tambahan panel detail; info dasarnya sudah ada di /api/coolify/overview.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const uuid = uuidParam(event)
  const client = clientOrThrow(await getSettings())
  const [logs, deployments] = await Promise.all([
    listAppLogs(useDb(), uuid),
    client.deployments(uuid).catch((e) => ({ error: e.message }))
  ])
  return { logs, deployments: deployments.error ? null : deployments, deployError: deployments.error || null }
})
