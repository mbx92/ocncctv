import { MCP_SCOPES } from './mcpOAuth.js'
import { mcpBaseUrl } from './mcpRequest.js'

// RFC 9728: memberi tahu Claude di mana login untuk /mcp.
export const protectedResourceHandler = defineEventHandler((event) => {
  const base = mcpBaseUrl(event)
  return {
    resource: `${base}/mcp`,
    authorization_servers: [base],
    scopes_supported: MCP_SCOPES,
    bearer_methods_supported: ['header'],
    resource_name: 'OCN'
  }
})

// RFC 8414: alamat endpoint OAuth.
export const authorizationServerHandler = defineEventHandler((event) => {
  const base = mcpBaseUrl(event)
  return {
    issuer: base,
    authorization_endpoint: `${base}/oauth/authorize`,
    token_endpoint: `${base}/oauth/token`,
    registration_endpoint: `${base}/oauth/register`,
    scopes_supported: MCP_SCOPES,
    response_types_supported: ['code'],
    grant_types_supported: ['authorization_code', 'refresh_token'],
    code_challenge_methods_supported: ['S256'],
    token_endpoint_auth_methods_supported: ['none'],
    authorization_response_iss_parameter_supported: true
  }
})
