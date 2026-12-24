import { createAccess } from '../../../../utils/deviceAccess.js'

export default defineEventHandler((event) => createAccess(event, getRouterParam(event, 'id')))
