import { loadSystemShare } from '../../../utils/systemExecution.js'

export default defineEventHandler(async (event) => loadSystemShare(getRouterParam(event, 'token')))
