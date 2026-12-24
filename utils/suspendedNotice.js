import { waNumber } from './serviceBlock.js'
import { addDays, diffDays } from './subscriptions.js'

// Halaman publik di domain klien: layanan dijeda, dan masa tenggang sebelum dijeda.
// Dilihat semua pengunjung, jadi jangan memuat nominal, nomor invoice, atau kata tagihan.
export const NOTICE_FIELDS = {
  title: { max: 100, fallback: 'Layanan ini sedang dijeda', old: 'Layanan sementara ditangguhkan' },
  message: { max: 400, fallback: 'Untuk sementara situs belum bisa dibuka. Data tetap aman.', old: 'Data Anda tetap aman. Untuk mengaktifkan kembali, silakan hubungi kami.' },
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
    if (f.old && out[key] === f.old) out[key] = f.fallback
  }
  if (!out.title) out.title = NOTICE_FIELDS.title.fallback
  if (!out.button) out.button = NOTICE_FIELDS.button.fallback
  return out
}

const esc = (s) => String(s).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`)
const format = (day, opts) => new Intl.DateTimeFormat('id-ID', { timeZone: 'UTC', ...opts }).format(new Date(`${day}T00:00:00Z`))
const longDate = (day) => format(day, { day: 'numeric', month: 'long', year: 'numeric' })
const fullDate = (day) => format(day, { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' })

const CSS = `*{box-sizing:border-box}body{margin:0;color:#171c20;background:#fff;font:16px/1.5 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif}
.page{display:grid;grid-template-columns:57fr 43fr;min-height:100vh}
main{display:flex;flex-direction:column;justify-content:space-between;gap:2.5rem;padding:4rem clamp(2rem,6.5vw,6rem);min-width:0}
.site,footer{margin:0;color:#5b6771;font-size:.95rem;overflow-wrap:anywhere}
h1{margin:0;font-size:clamp(2.5rem,4.2vw,3.75rem);line-height:1.1;letter-spacing:-.025em;font-weight:600;text-wrap:balance;overflow-wrap:break-word}
.lead{margin:1.25rem 0 2.5rem;font-size:1.2rem;color:#47535d;white-space:pre-line;overflow-wrap:anywhere;text-wrap:pretty}
.row{display:flex;align-items:center;justify-content:space-between;gap:1rem 2rem;padding:1.5rem 0;border-top:1px solid #dde2e6}
.row p{margin:0;color:#47535d}.row b{display:block;color:#171c20;font-weight:600}
.btn{flex:none;min-width:14rem;padding:.75rem 1.25rem;border:1px solid #dde2e6;border-radius:12px;color:#171c20;font-weight:600;text-align:center;text-decoration:none}
.btn:hover{background:#f4f6f8}.btn.main{background:#0870bf;border-color:#0870bf;color:#fff}.btn.main:hover{background:#0762a8}
.btn:focus-visible{outline:3px solid #8fcbf6;outline-offset:2px}
aside{display:flex;flex-direction:column;align-items:center;justify-content:center;gap:2.25rem;padding:2rem;font-weight:500;text-align:center}
aside p{margin:0;font-size:1.1rem}
.off{background:#171c20;color:#a3afb9}.grace{background:#fbeccb;color:#8f5300}.last{background:#fde4e1;color:#d42a1c}
.pause{display:flex;gap:4rem}.pause i{width:6rem;height:21rem;border-radius:8px;background:#f4f6f8}
.days{display:flex;justify-content:center;gap:clamp(.4rem,1.5vw,1.35rem);width:100%;max-width:28rem;margin:0;padding:0;list-style:none}
.days li{flex:1;max-width:2.75rem;font-weight:400}.days i{display:block;height:20rem;margin-bottom:.75rem;border-radius:5px;background:currentColor}
.days .past i{opacity:.2}.days .today{font-weight:700}
@media(max-width:820px){.page{grid-template-columns:1fr;grid-template-rows:auto 1fr}aside{order:-1;gap:1rem;padding:1.75rem 1.5rem}aside p{font-size:.95rem}
main{padding:1.5rem;gap:1.5rem;justify-content:flex-start}.site{margin-bottom:-1.5rem}footer{margin-top:auto}h1{font-size:2rem;margin-top:.6rem}.lead{margin:.6rem 0 1.25rem;font-size:1rem}
.row{flex-direction:column;align-items:stretch;padding:1rem 0}.pause{gap:1.75rem}.pause i{width:2.5rem;height:8rem;border-radius:4px}
.days{gap:.6rem;max-width:20rem}.days i{height:6.75rem;margin-bottom:.4rem;border-radius:3px}.days li{font-size:.85rem}}
@media(max-height:760px) and (min-width:821px){main{padding-top:2.5rem;padding-bottom:2.5rem}.pause i{height:15rem}.days i{height:14rem}}`

// href kosong = buka ulang alamat yang sama, lengkap dengan path dan query-nya.
const row = (title, text, link) => `<div class="row"><p><b>${esc(title)}</b>${esc(text)}</p>${link ? `<a class="btn${link.main ? ' main' : ''}" href="${esc(link.href)}">${esc(link.label)}</a>` : ''}</div>`
const page = ({ title, message, site, rows, footer, aside }) => `<!doctype html><html lang="id"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex">
<title>${esc(title)}</title><style>${CSS}</style></head><body><div class="page"><main>
<p class="site">${esc(site || '')}</p>
<div><h1>${esc(title)}</h1><p class="lead">${esc(message)}</p>${rows.join('')}</div>
<footer>${esc(footer)}</footer></main>${aside}</div></body></html>`

const contact = (notice, main) => {
  const phone = waNumber(notice.wa)
  return phone && { href: `https://wa.me/${phone}`, label: notice.button, main }
}
const managedBy = (notice) => (notice.provider ? `Layanan dikelola ${notice.provider}.` : '')
const providerName = (notice) => notice.provider || 'penyedia layanan'

// Layanan dijeda. site & since boleh kosong (uji domain).
export function renderNotice(notice, { site, since } = {}) {
  return page({
    title: notice.title,
    message: notice.message,
    site,
    rows: [
      row('Anda pengelola situs ini?', `Hubungi ${providerName(notice)} untuk membuka situs ini lagi.`, contact(notice, true)),
      row('Anda pengunjung?', 'Coba lagi nanti, atau hubungi pengelola situs ini langsung.', { href: '', label: 'Muat ulang' })
    ],
    footer: managedBy(notice),
    aside: `<aside class="off"><div class="pause" aria-hidden="true"><i></i><i></i></div>${since ? `<p>Dijeda sejak ${esc(longDate(since))}</p>` : ''}</aside>`
  })
}

// Masa tenggang: satu batang per hari sampai hari dijeda; yang penuh = sisa hari.
export const MAX_GRACE_BARS = 14
export function graceDays({ today, suspendOn, suspendDays }) {
  const left = Math.max(diffDays(today, suspendOn), 0)
  const total = Math.min(Math.max(suspendDays, left, 1), MAX_GRACE_BARS)
  return { left, days: Array.from({ length: total }, (_, i) => addDays(suspendOn, i - total)) }
}

export function renderGrace(notice, { site, today, suspendOn, suspendDays }) {
  const { left, days } = graceDays({ today, suspendOn, suspendDays })
  const when = left === 0 ? 'hari ini' : left === 1 ? 'besok' : `dalam ${left} hari`
  const deadline = left <= 1 ? 'Hubungi {p} hari ini' : `Hubungi {p} sebelum ${format(suspendOn, { day: 'numeric', month: 'long' })}`
  return page({
    title: `Layanan ini akan dijeda ${when}`,
    message: left > 1 ? `Situs tetap bisa dipakai sampai ${fullDate(addDays(suspendOn, -1))}.` : 'Hari ini hari terakhir situs bisa dipakai. Data tetap aman.',
    site,
    rows: [
      row('Lanjut memakai situs', 'Semua fitur masih berjalan normal.', { href: '', label: 'Lanjut ke situs', main: true }),
      row('Anda pengelola situs ini?', `${deadline.replace('{p}', () => providerName(notice))} supaya layanan tidak terputus.`, contact(notice, false))
    ],
    footer: `Pemberitahuan ini muncul sekali sehari. ${managedBy(notice)}`.trim(),
    aside: `<aside class="${left > 1 ? 'grace' : 'last'}"><ul class="days" aria-hidden="true">${days.map((d) => `<li class="${d < today ? 'past' : d === today ? 'today' : ''}"><i></i>${Number(d.slice(8))}</li>`).join('')}</ul><p>Dijeda ${left > 1 ? esc(fullDate(suspendOn)) : `${when}, ${esc(longDate(suspendOn))}`}</p></aside>`
  })
}

// Masa tenggang sudah berakhir tapi Traefik belum mengambil perubahannya: langsung teruskan.
export const PASS_PAGE = '<!doctype html><html lang="id"><head><meta charset="utf-8"><meta name="robots" content="noindex"><meta http-equiv="refresh" content="0"><title>Membuka situs…</title></head><body><a href="">Buka situs</a></body></html>'
