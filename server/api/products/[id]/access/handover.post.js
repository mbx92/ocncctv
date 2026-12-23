import { createHandover, noStore } from '../../../../utils/deviceAccess.js'

export default defineEventHandler((event) => {
  noStore(event)
  return createHandover(event, getRouterParam(event, 'id'))
})
