import { requireAdmin } from '../../utils/rbac.js'
import { getSettings } from '../../utils/settings.js'
import { normalizeNotice } from '../../../utils/suspendedNotice.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const s = await getSettings()
  return normalizeNotice(s.coolifyNotice, { provider: s.invoiceBusinessName, wa: s.invoicePhone })
})
