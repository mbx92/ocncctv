import { noStore, verifyHandoverCode } from '../../../../utils/deviceAccess.js'

export default defineEventHandler(async (event) => {
  noStore(event)
  await verifyHandoverCode(event, getRouterParam(event, 'token'))
  return { ok: true }
})
