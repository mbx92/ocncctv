// Kode siap tempel untuk aplikasi klien (Nuxt/Nitro): server/middleware/00-suspended.js.
// Aktif hanya bila env SUSPENDED=true. Tidak memuat nominal atau nomor invoice.
export function suspendedSnippet({ provider = 'penyedia layanan', wa = '' } = {}) {
  const clean = (v) => String(v).replace(/[<>&"'`\\$\r\n]/g, ' ').trim()
  const digits = String(wa).replace(/\D/g, '')
  const button = digits ? `<a href="https://wa.me/${digits}">Hubungi via WhatsApp</a>` : ''
  return `// server/middleware/00-suspended.js
const PAGE = \`<!doctype html><html lang="id"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex">
<title>Layanan sementara ditangguhkan</title><style>
body{margin:0;min-height:100vh;display:grid;place-items:center;background:#f4f5f7;color:#1f2937;font:16px/1.6 system-ui,sans-serif}
main{max-width:26rem;margin:1rem;padding:2rem;background:#fff;border:1px solid #e5e7eb;border-radius:12px;text-align:center}
h1{font-size:1.25rem;margin:0 0 .5rem}p{margin:0 0 1.25rem;color:#4b5563}
a{display:inline-block;padding:.6rem 1.1rem;border-radius:8px;background:#0f766e;color:#fff;text-decoration:none}
</style></head><body><main><h1>Layanan sementara ditangguhkan</h1>
<p>Data Anda tetap aman. Untuk mengaktifkan kembali, hubungi ${clean(provider)}.</p>${button}
</main></body></html>\`

export default defineEventHandler((event) => {
  if (process.env.SUSPENDED !== 'true') return
  setResponseStatus(event, 503)
  setResponseHeader(event, 'Retry-After', 3600)
  setResponseHeader(event, 'Cache-Control', 'no-store')
  if ((event.path || '').startsWith('/api/')) return { error: 'suspended' }
  setResponseHeader(event, 'Content-Type', 'text/html; charset=utf-8')
  return PAGE
})
`
}
