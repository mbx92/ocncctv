import { waNumber } from './serviceBlock.js'

// Halaman yang dilihat pengunjung saat layanan klien ditangguhkan. Satu untuk semua klien;
// jangan memuat nominal atau nomor invoice karena dilihat umum.
export const NOTICE_FIELDS = {
  title: { max: 100, fallback: 'Layanan sementara ditangguhkan' },
  message: { max: 400, fallback: 'Data Anda tetap aman. Untuk mengaktifkan kembali, silakan hubungi kami.' },
  provider: { max: 80, fallback: '' },
  wa: { max: 40, fallback: '' },
  button: { max: 40, fallback: 'Hubungi via WhatsApp' }
}

// saved boleh kosong; provider & wa bawaan diambil dari identitas usaha.
export function normalizeNotice(saved, business = {}) {
  const out = {}
  for (const [key, f] of Object.entries(NOTICE_FIELDS)) {
    const v = saved?.[key]
    out[key] = v == null ? (business[key] || f.fallback) : String(v).trim().slice(0, f.max)
  }
  if (!out.title) out.title = NOTICE_FIELDS.title.fallback
  if (!out.button) out.button = NOTICE_FIELDS.button.fallback
  return out
}

const esc = (s) => String(s).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`)

export function renderNotice(notice) {
  const phone = waNumber(notice.wa)
  return `<!doctype html><html lang="id"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex">
<title>${esc(notice.title)}</title><style>
body{margin:0;min-height:100vh;display:grid;place-items:center;background:#f4f5f7;color:#1f2937;font:16px/1.6 system-ui,sans-serif}
main{box-sizing:border-box;width:min(26rem,calc(100% - 2rem));margin:1rem;padding:2rem;background:#fff;border:1px solid #e5e7eb;border-radius:12px;text-align:center}
b{color:#1f78ad}h1{font-size:1.25rem;line-height:1.35;margin:.5rem 0}p{margin:0;color:#4b5563;white-space:pre-line;overflow-wrap:anywhere}
a{display:inline-block;margin-top:1.25rem;padding:.65rem 1.1rem;border-radius:8px;background:#1f78ad;color:#fff;text-decoration:none}
</style></head><body><main>${notice.provider ? `<b>${esc(notice.provider)}</b>` : ''}<h1>${esc(notice.title)}</h1>
<p>${esc(notice.message)}</p>${phone ? `<a href="https://wa.me/${phone}">${esc(notice.button)}</a>` : ''}
</main></body></html>`
}
