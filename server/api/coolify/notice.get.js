import { requireAdmin } from '../../utils/rbac.js'
import { getSettings } from '../../utils/settings.js'
import { noticeOf } from '../../utils/publicNotice.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  return noticeOf(await getSettings())
})
