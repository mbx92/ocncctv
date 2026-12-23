import { deleteAccess } from '../../utils/deviceAccess.js'
import { requireAdmin } from '../../utils/rbac.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  await deleteAccess(event, getRouterParam(event, 'id'))
  return { ok: true }
})
