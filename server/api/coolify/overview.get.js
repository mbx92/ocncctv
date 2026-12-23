import { useDb } from '../../db/index.js'
import { requireAdmin } from '../../utils/rbac.js'
import { getSettings } from '../../utils/settings.js'
import { clientOrThrow } from '../../utils/subscriptionService.js'
import { loadOverview } from '../../utils/coolifyMonitor.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const settings = await getSettings()
  if (!settings.coolifyBaseUrl || !settings.coolifyTokenEnc) return { configured: false }
  return { configured: true, ...(await loadOverview(useDb(), event, settings, clientOrThrow(settings))) }
})
