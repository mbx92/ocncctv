import { unlockAccess } from '../../utils/deviceAccess.js'

export default defineEventHandler(async (event) => unlockAccess(event, await readBody(event)))
