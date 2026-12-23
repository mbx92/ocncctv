import { noStore, renewHandoverLink } from '../../../utils/deviceAccess.js'

export default defineEventHandler((event) => {
  noStore(event)
  return renewHandoverLink(event, getRouterParam(event, 'id'))
})
