import { publicBaseUrl } from './mcpOAuth.js'

export function mcpBaseUrl(event) {
  return publicBaseUrl({
    host: getRequestHost(event, { xForwardedHost: true }),
    proto: getRequestProtocol(event, { xForwardedProto: true })
  })
}
