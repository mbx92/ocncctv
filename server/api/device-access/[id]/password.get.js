import { noStore, revealPassword } from '../../../utils/deviceAccess.js'

// ?lama=1 mengembalikan daftar password yang pernah dipakai.
export default defineEventHandler((event) => {
  noStore(event)
  return revealPassword(event, getRouterParam(event, 'id'), { old: getQuery(event).lama === '1' })
})
