const esc = (v) =>
  String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c])

const page = (content) => `<!doctype html>
<html lang="id"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex"><title>Sambungkan Claude · OCN</title>
<style>
*{box-sizing:border-box}
body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;padding:16px;background:#15181c;color:#1f2429;font:15px/1.5 system-ui,-apple-system,"Segoe UI",sans-serif}
main{width:100%;max-width:400px;background:#fff;border-radius:12px;padding:24px}
header{display:flex;align-items:center;gap:8px;font-weight:700;margin-bottom:16px}
h1{font-size:19px;line-height:1.3;margin:0 0 8px}
p{margin:0 0 16px;color:#4b5563}
label.f{display:block;font-size:13px;font-weight:600;margin-bottom:12px}
input[type=text],input[type=password]{display:block;width:100%;margin-top:4px;padding:10px 12px;border:1px solid #9ca3af;border-radius:8px;font:inherit;font-size:16px}
fieldset{border:0;padding:0;margin:0 0 16px}
legend{font-size:13px;font-weight:600;margin-bottom:6px;padding:0}
label.o{display:flex;gap:10px;align-items:flex-start;border:1px solid #d1d5db;border-radius:8px;padding:10px 12px;margin-bottom:8px;cursor:pointer}
label.o:has(:checked){border-color:#c2410c;background:#fff7ed}
label.o input{margin-top:4px;accent-color:#c2410c}
label.o small{display:block;color:#4b5563}
button{width:100%;padding:11px;border-radius:8px;border:1px solid #c2410c;background:#c2410c;color:#fff;font:inherit;font-weight:600;cursor:pointer}
button.s{margin-top:8px;background:#fff;color:#1f2429;border-color:#d1d5db}
:focus-visible{outline:2px solid #1d4ed8;outline-offset:2px}
.e{color:#b91c1c;background:#fef2f2;border-radius:8px;padding:10px 12px}
.d{font-size:13px;margin:16px 0 0;word-break:break-word}
a{color:#c2410c}
</style></head><body><main>
<header><img src="/pwa-192x192.png" alt="" width="28" height="28">OCN</header>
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
    ? `<input type="hidden" name="use_session" value="1"><p>Masuk sebagai <strong>${esc(user.username)}</strong>. <a href="${esc(switchUrl)}">Ganti akun</a></p>`
    : `<label class="f">Username<input type="text" name="username" value="${esc(username)}" autocomplete="username" autocapitalize="none" required></label>
<label class="f">Password<input type="password" name="password" autocomplete="current-password" required></label>`
  return page(`<h1>Izinkan ${esc(req.client.name)} mengakses OCN?</h1>
<p>Data usaha yang bisa dibuka akun Anda akan bisa dibaca lewat Claude, termasuk keuangan dan pelanggan.</p>
${error ? `<p class="e" role="alert">${esc(error)}</p>` : ''}
<form method="post" action="/oauth/authorize">${hidden}
${account}
<fieldset><legend>Hak akses</legend>
<label class="o"><input type="radio" name="access" value="read"${canWrite ? '' : ' checked'}><span>Baca saja<small>Melihat laporan, proyek, RAB, stok, dan tagihan.</small></span></label>
<label class="o"><input type="radio" name="access" value="write"${canWrite ? ' checked' : ''}><span>Baca dan catat<small>Juga membuat RAB, mencatat pengeluaran, jadwal, stok, dan pembayaran. Tidak bisa menghapus data.</small></span></label>
</fieldset>
<button type="submit" name="decision" value="allow">Izinkan</button>
<button type="submit" name="decision" value="deny" class="s" formnovalidate>Tolak</button>
</form>
<p class="d">Setelah diizinkan, Anda kembali ke <strong>${esc(new URL(req.redirectUri).host)}</strong>. Akses bisa diputus kapan saja di Pengaturan → Integrasi.</p>`)
}
