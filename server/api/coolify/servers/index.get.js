import { useDb } from '../../../db/index.js'
import { requireAdmin } from '../../../utils/rbac.js'
import { listServers } from '../../../utils/traefikServers.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  return listServers(useDb())
})
