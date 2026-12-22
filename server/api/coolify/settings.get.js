import { requireAdmin } from '../../utils/rbac.js'
import { getSettings } from '../../utils/settings.js'
import { presentCoolifySettings } from '../../utils/coolify.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  return presentCoolifySettings(await getSettings())
})
