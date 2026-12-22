import { useDb } from '../../../../db/index.js'
import { idParam } from '../../../../utils/systemProjects.js'
import { getSettings } from '../../../../utils/settings.js'
import { localDateStr } from '../../../../utils/dates.js'
import { getSubscriptionOr404 } from '../../../../utils/subscriptionBilling.js'
import { listServers } from '../../../../utils/traefikServers.js'
import { inGrace, listServiceLogs, liveAppStatus, loadServiceStates } from '../../../../utils/subscriptionService.js'

// ?live=1 menambah status aplikasi langsung dari Coolify.
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const db = useDb()
  const sub = await getSubscriptionOr404(db, id)
  const settings = await getSettings()
  const [states, logs] = await Promise.all([loadServiceStates(db, [sub]), listServiceLogs(db, id)])
  const state = states.get(id)
  const configured = !!(settings.coolifyBaseUrl && settings.coolifyTokenEnc)
  const servers = await listServers(db)
  let apps = state.apps
  if (getQuery(event).live && configured) apps = await Promise.all(apps.map((app) => liveAppStatus(app, settings)))
  apps = apps.map((app) => ({ ...app, server: servers.find((s) => s.id === app.serverId) || null }))
  return { ...state, graceShown: inGrace(state, settings) && apps.some((a) => a.server), apps, logs, configured, today: localDateStr(), dryRun: settings.coolifyDryRun, autoResume: settings.coolifyAutoResume }
})
