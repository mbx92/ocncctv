import { lockAccess } from '../../utils/deviceAccess.js'

export default defineEventHandler((event) => {
  lockAccess(event)
  return { ok: true }
})
