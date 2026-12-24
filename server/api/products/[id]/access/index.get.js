import { projectAccess } from '../../../../utils/deviceAccess.js'

export default defineEventHandler((event) => projectAccess(event, getRouterParam(event, 'id')))
