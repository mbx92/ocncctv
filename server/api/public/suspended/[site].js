import { sendSuspended } from '../../../utils/publicNotice.js'

export default defineEventHandler((event) => sendSuspended(event, getRouterParam(event, 'site')))
