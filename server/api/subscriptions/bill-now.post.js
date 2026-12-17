import { logAudit } from '../../utils/audit.js'
import { runSubscriptionBilling } from '../../utils/subscriptionBilling.js'

// Jalankan penagihan H-7 sekarang (biasanya otomatis tiap pagi).
export default defineEventHandler(async (event) => {
  const body = (await readBody(event).catch(() => ({}))) || {}
  const ids = Array.isArray(body.subscriptionIds) ? body.subscriptionIds.map(Number).filter((n) => n > 0) : null
  const result = await runSubscriptionBilling({ subscriptionIds: ids })
  if (result.invoices) {
    await logAudit(event, { action: 'create', entity: 'subscription_invoice', entityId: 0, summary: `Penagihan langganan: ${result.invoices} invoice (${result.created.join(', ') || 'gabung ke invoice yang ada'})` })
  }
  return result
})
