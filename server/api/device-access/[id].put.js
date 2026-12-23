import { updateAccess } from '../../utils/deviceAccess.js'

export default defineEventHandler((event) => updateAccess(event, getRouterParam(event, 'id')))
