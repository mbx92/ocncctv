import { noStore, publicHandover } from '../../../utils/deviceAccess.js'

export default defineEventHandler((event) => {
  noStore(event)
  return publicHandover(event, getRouterParam(event, 'token'))
})
