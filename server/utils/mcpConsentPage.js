import { roleLabel } from '../../utils/roles.js'

const esc = (v) =>
  String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c])

const page = (content) => `<!doctype html>
<html lang="id"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex"><title>Sambungkan Claude, OCN</title>
<style>
*{box-sizing:border-box}
body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;padding:16px;background:#171c20;color:#171c20;font:15px/1.5 system-ui,-apple-system,"Segoe UI",sans-serif}
main{width:100%;max-width:440px;background:#fff;border-radius:20px;padding:32px}
header{display:flex;align-items:center;gap:8px;font-weight:600;margin-bottom:20px}
h1{font-size:26px;line-height:1.25;letter-spacing:-.02em;font-weight:600;margin:0 0 8px}
p{margin:0 0 20px;color:#5b6771}
label.f{display:block;font-size:14px;font-weight:500;margin-bottom:16px}
input[type=text],input[type=password]{display:block;width:100%;height:42px;margin-top:6px;padding:0 12px;border:1px solid #dde2e6;border-radius:12px;font:inherit;font-size:16px}
.a{display:flex;align-items:center;gap:12px;margin-bottom:20px;padding:12px 16px;border-radius:12px;background:#f4f6f8}
.a i{display:grid;place-items:center;flex:none;width:32px;height:32px;border-radius:50%;background:#171c20;color:#fff;font:500 12px/1 inherit;font-style:normal}
.a b{display:block;font-weight:600;line-height:1.3}.a small{color:#5b6771}.a span{flex:1;min-width:0;overflow-wrap:anywhere}
fieldset{border:0;padding:0;margin:0 0 20px}
legend{font-size:14px;font-weight:500;margin-bottom:8px;padding:0}
label.o{display:flex;gap:12px;align-items:flex-start;border:1px solid #dde2e6;border-radius:12px;padding:12px 16px;margin-bottom:8px;font-weight:600;cursor:pointer}
label.o:has(:checked){border-color:#0870bf;background:#e0eefa;box-shadow:inset 0 0 0 1px #0870bf}
label.o input{width:18px;height:18px;margin:2px 0 0;accent-color:#0870bf}
label.o small{display:block;margin-top:2px;font-size:13px;font-weight:400;color:#5b6771}
button{width:100%;height:42px;border-radius:12px;border:1px solid #0870bf;background:#0870bf;color:#fff;font:inherit;font-weight:600;cursor:pointer}
button:hover{background:#0762a8}
button.s{margin-top:8px;background:#fff;color:#171c20;border-color:#dde2e6}button.s:hover{background:#f4f6f8}
:focus-visible{outline:2px solid #5cb6f5;outline-offset:2px}
.e{color:#b3261e;background:#fde4e1;border-radius:12px;padding:12px 16px}
.d{font-size:13px;margin:20px 0 0;overflow-wrap:anywhere}
a{color:#0870bf;font-weight:500;text-decoration:none}
@media(max-width:480px){main{padding:24px 20px}h1{font-size:22px}}
</style></head><body><main>
<header><img src="/icon.svg" alt="" width="32" height="32">OCN</header>
${content}
</main></body></html>`

export const renderConsentError = (message) =>
  page(`<h1>Tidak bisa menyambungkan</h1><p class="e" role="alert">${esc(message)}</p>`)

export function renderConsentPage({ req, user, canWrite = false, username = '', error = '' }) {
  const hidden = Object.entries(req.params)
    .map(([k, v]) => `<input type="hidden" name="${esc(k)}" value="${esc(v)}">`)
    .join('')
  const switchUrl = `/oauth/authorize?${new URLSearchParams({ ...req.params, switch: '1' })}`
  const account = user
    ? `<input type="hidden" name="use_session" value="1"><div class="a"><i aria-hidden="true">${esc(user.username.slice(0, 2).toUpperCase())}</i><span><b>${esc(user.username)}</b><small>Masuk sebagai ${esc(roleLabel[user.role] || 'pengguna')}</small></span><a href="${esc(switchUrl)}">Ganti akun</a></div>`
    : `<label class="f">Username<input type="text" name="username" value="${esc(username)}" autocomplete="username" autocapitalize="none" required></label>
<label class="f">Password<input type="password" name="password" autocomplete="current-password" required></label>`
  return page(`<h1>Izinkan ${esc(req.client.name)} mengakses OCN?</h1>
<p>Data usaha yang bisa dibuka akun Anda akan bisa dibaca lewat Claude, termasuk keuangan dan pelanggan.</p>
${error ? `<p class="e" role="alert">${esc(error)}</p>` : ''}
<form method="post" action="/oauth/authorize">${hidden}
${account}
<fieldset><legend>Hak akses</legend>
<label class="o"><input type="radio" name="access" value="read"${canWrite ? '' : ' checked'}><span>Baca saja<small>Melihat laporan, proyek, RAB, stok, dan tagihan.</small></span></label>
<label class="o"><input type="radio" name="access" value="write"${canWrite ? ' checked' : ''}><span>Baca dan catat<small>Juga membuat RAB, mencatat pengeluaran, setoran modal, jadwal, stok, dan pembayaran. Tidak bisa menghapus data.</small></span></label>
</fieldset>
<button type="submit" name="decision" value="allow">Izinkan</button>
<button type="submit" name="decision" value="deny" class="s" formnovalidate>Tolak</button>
</form>
<p class="d">Setelah diizinkan, Anda kembali ke <strong>${esc(new URL(req.redirectUri).host)}</strong>. Akses bisa diputus kapan saja di Pengaturan, Integrasi.</p>`)
}
