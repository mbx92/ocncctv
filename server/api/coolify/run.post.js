import { requireAdmin } from '../../utils/rbac.js'
import { logAudit } from '../../utils/audit.js'
import { getSettings } from '../../utils/settings.js'
import { clientOrThrow, runServiceChecks } from '../../utils/subscriptionService.js'

// Jalankan pengecekan blokir sekarang (biasanya otomatis tiap pagi).
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  clientOrThrow(await getSettings())
  const r = await runServiceChecks()
  await logAudit(event, { action: 'update', entity: 'subscription', entityId: null, summary: `Cek blokir langganan: ${r.suspend} ditangguhkan, ${r.resume} aktif lagi, ${r.warn} peringatan, ${r.simulate} simulasi, ${r.error} gagal` })
  return r
})
