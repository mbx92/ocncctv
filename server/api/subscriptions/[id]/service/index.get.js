import { useDb } from '../../../../db/index.js'
import { idParam } from '../../../../utils/systemProjects.js'
import { getSettings } from '../../../../utils/settings.js'
import { localDateStr } from '../../../../utils/dates.js'
import { getSubscriptionOr404 } from '../../../../utils/subscriptionBilling.js'
import { clientOrThrow, listServiceLogs, loadServiceStates } from '../../../../utils/subscriptionService.js'

// ?live=1 menambah status aplikasi langsung dari Coolify.
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const db = useDb()
  const sub = await getSubscriptionOr404(db, id)
  const settings = await getSettings()
  const [states, logs] = await Promise.all([loadServiceStates(db, [sub]), listServiceLogs(db, id)])
  const state = states.get(id)
  const configured = !!(settings.coolifyBaseUrl && settings.coolifyTokenEnc)
  let apps = state.apps
  if (getQuery(event).live && configured && apps.length) {
    const client = clientOrThrow(settings)
    apps = await Promise.all(apps.map(async (a) => {
      try {
        return { ...a, live: (await client.getApplication(a.uuid)).status }
      } catch (e) {
        return { ...a, liveError: e.message }
      }
    }))
  }
  return { ...state, apps, logs, configured, today: localDateStr(), dryRun: settings.coolifyDryRun, autoResume: settings.coolifyAutoResume }
})
