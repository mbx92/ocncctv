import { requireAdmin } from '../../../utils/rbac.js'
import { getSettings } from '../../../utils/settings.js'
import { clientOrThrow } from '../../../utils/subscriptionService.js'
import { uuidParam } from '../../../utils/coolifyMonitor.js'

const RANGES = { '1h': 60, '24h': 1440, '7d': 10080 }

// Pemakaian satu server. state: ok | off (belum dinyalakan) | error — halaman tetap tampil tanpa metrik.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const uuid = uuidParam(event)
  const client = clientOrThrow(await getSettings())
  try {
    const m = await client.serverMetrics(uuid, RANGES[getQuery(event).range] || RANGES['1h'])
    if (!m.current && !m.series.cpu.length) return { state: 'error', message: 'Sentinel di server ini tidak menjawab' }
    return { state: 'ok', ...m }
  } catch (e) {
    return { state: e.metricsOff ? 'off' : 'error', reason: e.metricsOff || null, message: e.message }
  }
})
