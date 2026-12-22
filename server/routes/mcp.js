import { createMcpHandler, requireBearerAuth } from '@modelcontextprotocol/server'
import { verifyAccessToken } from '../utils/mcpGrants.js'
import { MCP_SCOPE_READ } from '../utils/mcpOAuth.js'
import { mcpBaseUrl } from '../utils/mcpRequest.js'
import { createOcnMcpServer } from '../utils/mcpServer.js'

const handler = createMcpHandler(createOcnMcpServer, {
  onerror: (e) => console.error('[OCN] MCP:', e.message || e)
})

// Endpoint MCP (Streamable HTTP, tanpa sesi). Selalu butuh token dari /oauth/token.
export default defineEventHandler(async (event) => {
  const gate = requireBearerAuth({
    verifier: { verifyAccessToken },
    requiredScopes: [MCP_SCOPE_READ],
    resourceMetadataUrl: `${mcpBaseUrl(event)}/.well-known/oauth-protected-resource/mcp`
  })
  const request = toWebRequest(event)
  const auth = await gate(request)
  if (auth instanceof Response) return auth
  return handler.fetch(request, { authInfo: auth })
})
