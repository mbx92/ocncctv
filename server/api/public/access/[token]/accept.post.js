import { acceptHandover, noStore } from '../../../../utils/deviceAccess.js'

export default defineEventHandler(async (event) => {
  noStore(event)
  await acceptHandover(event, getRouterParam(event, 'token'))
  return { ok: true }
})
