import { existsSync, readFileSync } from 'node:fs'
import { join } from 'node:path'

// Logo PWA untuk PDF (invoice, penawaran, kwitansi). Opsional: null bila berkas tidak ada.
export function logoPngBytes() {
  const candidates = [
    join(process.cwd(), 'public', 'pwa-192x192.png'),
    join(process.cwd(), '.output', 'public', 'pwa-192x192.png')
  ]
  const path = candidates.find((p) => existsSync(p))
  if (!path) return null
  return readFileSync(path)
}
