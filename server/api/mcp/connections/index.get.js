import { listGrants } from '../../../utils/mcpGrants.js'
import { mcpBaseUrl } from '../../../utils/mcpRequest.js'

export default defineEventHandler(async (event) => ({
  url: `${mcpBaseUrl(event)}/mcp`,
  connections: await listGrants(event.context.auth)
}))
