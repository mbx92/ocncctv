// Uji menyeluruh MCP terhadap server OCN yang sedang berjalan: OAuth, hak akses, dan tool.
// MENULIS data contoh, jadi hanya untuk database percobaan.
//   OCN_URL=http://localhost:3000 ADMIN_USERNAME=admin ADMIN_PASSWORD=... npm run test:mcp
import assert from 'node:assert/strict'
import { createHash, randomBytes } from 'node:crypto'
import { Client, StreamableHTTPClientTransport } from '@modelcontextprotocol/client'

const base = process.env.OCN_URL || 'http://localhost:3000'
const username = process.env.ADMIN_USERNAME || 'admin'
const password = process.env.ADMIN_PASSWORD
assert.ok(['localhost', '127.0.0.1'].includes(new URL(base).hostname), 'Hanya untuk server lokal')
const redirect = 'http://localhost:9999/callback'
const json = (r) => r.json()
const form = (path, data) => fetch(base + path, { method: 'POST', body: new URLSearchParams(data), redirect: 'manual' })

const unauth = await fetch(`${base}/mcp`, { method: 'POST' })
assert.equal(unauth.status, 401)
const metaUrl = unauth.headers.get('www-authenticate').match(/resource_metadata="([^"]+)"/)[1]
const resource = await fetch(metaUrl).then(json)
assert.equal(resource.resource, `${base}/mcp`)
const as = await fetch(`${resource.authorization_servers[0]}/.well-known/oauth-authorization-server`).then(json)

const register = (uri) => fetch(as.registration_endpoint, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ client_name: 'Smoke <b>', redirect_uris: [uri] }) })
assert.equal((await register('https://evil.example/cb')).status, 400)
const client = await register(redirect).then(json)

async function authorize(access, extra = {}) {
  const verifier = randomBytes(32).toString('base64url')
  const params = {
    response_type: 'code', client_id: client.client_id, redirect_uri: redirect, state: 's1', resource: `${base}/mcp`,
    code_challenge: createHash('sha256').update(verifier).digest('base64url'), code_challenge_method: 'S256'
  }
  const page = await fetch(`${as.authorization_endpoint}?${new URLSearchParams(params)}`)
  const html = await page.text()
  assert.equal(page.status, 200)
  assert.ok(html.includes('Smoke &lt;b&gt;'))
  const res = await form('/oauth/authorize', { ...params, username, password, access, decision: 'allow', ...extra })
  return { res, verifier, params }
}
const tokenCall = (data) => form('/oauth/token', { client_id: client.client_id, ...data })
async function connect(access) {
  const { res, verifier } = await authorize(access)
  assert.equal(res.status, 303)
  const back = new URL(res.headers.get('location'))
  assert.equal(back.searchParams.get('state'), 's1')
  const code = back.searchParams.get('code')
  const body = { grant_type: 'authorization_code', code, redirect_uri: redirect, code_verifier: verifier }
  const tokens = await tokenCall(body).then(json)
  assert.ok(tokens.access_token)
  assert.equal((await tokenCall(body)).status, 400, 'kode hanya sekali pakai')
  return tokens
}
async function open(token) {
  const mcp = new Client({ name: 'smoke', version: '1.0.0' })
  await mcp.connect(new StreamableHTTPClientTransport(new URL(`${base}/mcp`), { requestInit: { headers: { Authorization: `Bearer ${token}` } } }))
  const call = async (name, args = {}) => {
    const r = await mcp.callTool({ name, arguments: args })
    const text = r.content[0].text
    return { error: !!r.isError, text, data: r.isError ? null : JSON.parse(text) }
  }
  const ok = async (name, args) => {
    const r = await call(name, args)
    assert.ok(!r.error, `${name}: ${r.text}`)
    assert.ok(r.text.length <= 30_000, `${name} terlalu panjang: ${r.text.length}`)
    return r.data
  }
  return { mcp, call, ok }
}

// Penolakan
assert.equal((await authorize('read', { password: 'salah' })).res.status, 401)
assert.match((await authorize('read', { decision: 'deny' })).res.headers.get('location'), /error=access_denied/)
assert.match((await authorize('read', { resource: 'https://evil.example/mcp' })).res.headers.get('location'), /error=invalid_target/)
{
  const { res } = await authorize('read')
  const code = new URL(res.headers.get('location')).searchParams.get('code')
  const bad = await tokenCall({ grant_type: 'authorization_code', code, redirect_uri: redirect, code_verifier: 'x'.repeat(43) })
  assert.equal(bad.status, 400, 'PKCE salah ditolak')
}

// Baca saja
const readTokens = await connect('read')
assert.equal(readTokens.scope, 'ocn:read')
const reader = await open(readTokens.access_token)
const readTools = (await reader.mcp.listTools()).tools
assert.ok(readTools.length && readTools.every((t) => t.annotations.readOnlyHint))
const refused = await reader.call('ocn_buat_jadwal', { tanggal: '2026-01-01', judul: 'x' }).catch(() => ({ error: true }))
assert.ok(refused.error, 'tool tulis tidak ada di sambungan baca saja')

// Refresh: token diputar, yang lama tidak berlaku
const refreshed = await tokenCall({ grant_type: 'refresh_token', refresh_token: readTokens.refresh_token }).then(json)
assert.ok(refreshed.access_token)
assert.equal((await tokenCall({ grant_type: 'refresh_token', refresh_token: readTokens.refresh_token })).status, 400)
assert.equal((await fetch(`${base}/mcp`, { method: 'POST', headers: { Authorization: `Bearer ${readTokens.access_token}` } })).status, 401)

const login = await fetch(`${base}/api/auth/login`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ username, password }) })
const cookie = login.headers.get('set-cookie').split(';')[0]
const web = async (path, body, method = 'POST') => {
  const r = await fetch(base + path, { method, headers: { cookie, 'content-type': 'application/json' }, body: body && JSON.stringify(body) })
  assert.ok(r.ok, `${path}: ${r.status}`)
  return r.json()
}

// Semua tool baca
const writer = await open((await connect('write')).access_token)
const { ok, call } = writer
for (const t of readTools) {
  const need = t.inputSchema.required || []
  if (need.includes('id')) continue
  const args = need.includes('jenis') ? t.inputSchema.properties.jenis.enum.map((jenis) => ({ jenis })) : need.includes('cari') ? [{ cari: 'ca' }] : [{}]
  if (t.name === 'ocn_aplikasi_coolify') continue // butuh Coolify sungguhan
  for (const a of args) await ok(t.name, a)
}
const checks = await ok('ocn_periksa_koneksi')
assert.deepEqual(checks.map((c) => c.layanan), ['coolify', 'traefik', 'minio', 'erp', 'katalog'])
const project = (await ok('ocn_cari_proyek', { limit: 1 })).data[0]
if (project) await ok('ocn_detail_proyek', { id: project.id })

// Tool tulis
const today = '2026-01-15'
const kategori = (await ok('ocn_kategori_pengeluaran'))[0].key
const before = await ok('ocn_cari_pengeluaran', { cari: 'Smoke MCP' })
await ok('ocn_catat_pengeluaran', { tanggal: today, kategori, keterangan: 'Smoke MCP', nominal: 12500, tetap_catat: true })
const after = await ok('ocn_cari_pengeluaran', { cari: 'smoke mcp' })
assert.equal(after.total_nominal - before.total_nominal, 12500)
assert.match((await call('ocn_catat_pengeluaran', { tanggal: today, kategori: 'tidak-ada', keterangan: 'x', nominal: 1 })).text, /Kategori/)
assert.match((await call('ocn_catat_pengeluaran', { tanggal: today, kategori, keterangan: 'x', nominal: 1, proyek_id: 999999 })).text, /Proyek tidak ditemukan/)

// Rekonsiliasi: catatan ganda, ubah pengeluaran, pembelian, koreksi harga, dan termin
const dobel = { tanggal: '2026-01-17', kategori, keterangan: 'Smoke MCP', nominal: 12500 }
assert.match((await call('ocn_catat_pengeluaran', dobel)).text, /sudah ada pengeluaran Rp 12\.500/)
const salah = await ok('ocn_catat_pengeluaran', { ...dobel, tetap_catat: true })
const betul = await ok('ocn_ubah_pengeluaran', { id: salah.id, nominal: 13000 })
assert.deepEqual([betul.amount, betul.description, betul.category, betul.date], [13000, 'Smoke MCP', kategori, '2026-01-17'])

// Setoran modal: menambah modal dan kas, bukan omzet
const modalAwal = (await ok('ocn_posisi_modal')).summary
const setoran = { tanggal: today, nominal: 675_000, catatan: 'Smoke setoran' }
const masuk = await ok('ocn_catat_setoran_modal', { ...setoran, tetap_catat: true })
assert.deepEqual([masuk.type, masuk.date, masuk.amount, masuk.notes], ['deposit', today, 675_000, 'Smoke setoran'])
assert.match((await call('ocn_catat_setoran_modal', { ...setoran, tanggal: '2026-01-17' })).text, /sudah ada setoran modal Rp 675\.000/)
const modalAkhir = (await ok('ocn_posisi_modal')).summary
assert.equal(modalAkhir.totalDeposit - modalAwal.totalDeposit, 675_000)
assert.equal(modalAkhir.estimatedCash - modalAwal.estimatedCash, 675_000)
assert.equal(modalAkhir.salesRevenue, modalAwal.salesRevenue)

const klien = `Smoke ${randomBytes(4).toString('hex')}`
const sysProject = await ok('ocn_buat_proyek_sistem', { nama: 'Smoke sistem', klien, pic: 'Ibu Smoke' })
assert.equal(sysProject.stage, 'prospect')
assert.match((await call('ocn_buat_proyek_sistem', { nama: 'smoke sistem', klien })).text, /sudah ada/)
const pindah = await ok('ocn_ubah_proyek_sistem', { id: sysProject.id, tahap: 'development' })
assert.deepEqual([pindah.stage, pindah.picName, pindah.name], ['development', 'Ibu Smoke', 'Smoke sistem'])
const termin = await ok('ocn_buat_termin', { proyek_sistem_id: sysProject.id, nama: 'DP', nominal: 1_000_000 })
assert.match((await call('ocn_buat_termin', { proyek_sistem_id: sysProject.id, nama: 'dp', nominal: 5 })).text, /sudah ada/)
const isiKontrak = (proyek_sistem_id, nilai_kontrak = 52_345_679) => ({
  proyek_sistem_id, nilai_kontrak, mulai: '2026-01-05',
  termin: [{ nama: 'DP', nominal: 20_000_000, pemicu: 'Tanda tangan' }, { nama: 'Termin 2', nominal: 5_500_000, jatuh_tempo: '2026-02-01' }, { nama: 'Pelunasan', nominal: 26_845_679 }]
})
assert.match((await call('ocn_buat_kontrak_sistem', isiKontrak(sysProject.id))).text, /di aplikasi/)
const sysKontrak = await ok('ocn_buat_proyek_sistem', { nama: 'Smoke kontrak', klien })
assert.match((await call('ocn_buat_kontrak_sistem', isiKontrak(sysKontrak.id, 50_000_000))).text, /tidak sama/)
const kontrak = await ok('ocn_buat_kontrak_sistem', isiKontrak(sysKontrak.id))
assert.deepEqual([kontrak.stage, kontrak.startedAt, kontrak.summary.contractValue], ['development', '2026-01-05', 52_345_679])
assert.deepEqual(kontrak.payments.map((p) => [p.label, p.amount, p.trigger, p.dueDate]), [['DP', 20_000_000, 'Tanda tangan', undefined], ['Termin 2', 5_500_000, undefined, '2026-02-01'], ['Pelunasan', 26_845_679, undefined, undefined]])
await ok('ocn_catat_bayar_termin', { proyek_sistem_id: sysKontrak.id, termin_id: kontrak.payments[0].id, nominal: 20_000_000, tanggal_bayar: today })
const diDaftar = (await ok('ocn_cari_proyek_sistem', { cari: klien })).data.find((p) => p.id === sysKontrak.id)
assert.equal(diDaftar.contract.value, 52_345_679)
assert.match((await call('ocn_buat_kontrak_sistem', isiKontrak(sysKontrak.id))).text, /di aplikasi/)
const bayar = { proyek_sistem_id: sysProject.id, termin_id: termin.id, tanggal_bayar: today }
assert.match((await call('ocn_catat_bayar_termin', { ...bayar, nominal: 900_000 })).text, /Nilai termin/)
const lunas = await ok('ocn_catat_bayar_termin', { ...bayar, nominal: 1_000_000 })
assert.deepEqual([lunas.status, lunas.paidAt, lunas.paidMethod], ['paid', today, 'transfer'])
assert.ok(lunas.receiptNumber)
assert.match((await call('ocn_catat_bayar_termin', { ...bayar, nominal: 1_000_000 })).text, /sudah lunas/)
const bagiHasil = await ok('ocn_catat_pengeluaran', { tanggal: today, kategori: 'partner_share', keterangan: 'Smoke rekan', nominal: 400_000 + sysProject.id, proyek_sistem_id: sysProject.id })
assert.equal(bagiHasil.systemCostKind, 'partner_payout')
assert.equal((await ok('ocn_ubah_pengeluaran', { id: bagiHasil.id, keterangan: 'Smoke rekan 2' })).systemCostKind, 'partner_payout')
assert.ok(!(await ok('ocn_ubah_pengeluaran', { id: bagiHasil.id, proyek_sistem_id: null })).systemProjectId)

const tag = randomBytes(4).toString('hex')

// Pelanggan: dibuat dari RAB, diikuti proyek, digabung, dan nama dokumen tidak berubah
const nomor = `08${parseInt(tag, 16).toString().padStart(10, '0')}`
const cari = async (q) => (await ok('ocn_cari_pelanggan', { cari: q })).data
const rabBaru = (isi) => ok('ocn_buat_rab', { tanggal: today, judul: `Kamera ${tag}`, tipe: 'install', baris: [{ nama: 'Kamera', qty: 1, harga_modal: 400_000, harga_jual: 500_000 }], ...isi })
const rabA = await rabBaru({ pelanggan: `Klinik ${tag}` })
const rabB = await rabBaru({ pelanggan: `klinik  ${tag}` })
assert.ok(rabA.customerId)
assert.equal(rabB.customerId, rabA.customerId, 'nama sama = pelanggan sama')
assert.match((await call('ocn_buat_rab', { tanggal: today, judul: 'x', tipe: 'install' })).text, /pelanggan/i)
assert.match((await call('ocn_tambah_pelanggan', { nama: `KLINIK ${tag}` })).text, /sudah ada/)
const cabang = await ok('ocn_tambah_pelanggan', { nama: `Klinik ${tag} Cabang`, pengirim_transfer: [`PENGIRIM ${tag}`], whatsapp: nomor })
assert.deepEqual((await cari(`pengirim ${tag}`)).map((c) => c.id), [cabang.id])
const rabC = await rabBaru({ pelanggan_id: cabang.id })
assert.equal(rabC.customerName, `Klinik ${tag} Cabang`)
await ok('ocn_ubah_rab', { id: rabC.id, judul: `Kamera ${tag} C` })
assert.equal((await ok('ocn_detail_rab', { id: rabC.id })).customerId, cabang.id, 'ubah RAB tidak melepas pelanggan')
const proyekC = (await web(`/api/custom-orders/${rabC.id}/deal`, {})).projectId
assert.equal((await web(`/api/products/${proyekC}`, null, 'GET')).customerId, cabang.id)
// Tablet hanya mengirim nama.
await web(`/api/products/${proyekC}`, { name: `Kamera ${tag} C`, customerName: `Klinik ${tag} Cabang`, jobType: 'install' }, 'PUT')
assert.equal((await web(`/api/products/${proyekC}`, null, 'GET')).customerId, cabang.id)
await web('/api/sales', { date: today, productId: proyekC, salePricePerUnit: 550_000, paymentStatus: 'paid' })
assert.deepEqual([(await cari(`${tag} cabang`))[0].paid, (await cari(`${tag} cabang`))[0].work], [550_000, '1 proyek'])
const mirip = async () => (await web('/api/customers', null, 'GET')).duplicates.filter((d) => d.includes(cabang.id))
assert.deepEqual(await mirip(), [[rabA.customerId, cabang.id]])
await web('/api/customers/distinct', { ids: [cabang.id, rabA.customerId] })
assert.deepEqual(await mirip(), [])
assert.equal((await fetch(`${base}/api/customers/${cabang.id}`, { method: 'DELETE', headers: { cookie } })).status, 409)
await web(`/api/customers/${rabA.customerId}/merge`, { fromId: cabang.id })
const gabung = await ok('ocn_detail_pelanggan', { id: rabA.customerId })
assert.deepEqual([gabung.phone, gabung.payerNames, gabung.paid], [nomor, [`PENGIRIM ${tag}`], 550_000])
assert.equal(gabung.history.filter((h) => h.type === 'rab').length, 3)
assert.equal((await ok('ocn_detail_rab', { id: rabC.id })).customerName, `Klinik ${tag} Cabang`)
assert.ok((await call('ocn_detail_pelanggan', { id: cabang.id })).error)
const lain = await ok('ocn_tambah_pelanggan', { nama: `Bengkel ${tag}` })
assert.deepEqual((await ok('ocn_hubungkan_pelanggan', { id: lain.id, proyek: [proyekC] })).linked, { rab: [rabC.id], proyek: [proyekC], proyek_sistem: [], langganan: [], jadwal: [] })
assert.match((await call('ocn_hubungkan_pelanggan', { id: lain.id, rab: [999999] })).text, /Tidak ditemukan/)
await ok('ocn_ubah_pelanggan', { id: lain.id, arsip: true })
await ok('ocn_buat_jadwal', { tanggal: today, judul: 'Survei', pelanggan: `bengkel ${tag}` })
assert.ok(!(await ok('ocn_detail_pelanggan', { id: lain.id })).archivedAt, 'pekerjaan baru mengaktifkan lagi')
const produk = await web('/api/packaging', { name: `Smoke HDD ${tag}`, unit: 'pcs', pricePerUnit: 1 })
const stokProduk = async () => (await ok('ocn_cek_stok', { jenis: 'produk', cari: tag })).data[0]
const beli = { tanggal: today, supplier: `Smoke ${tag}`, barang: [{ produk_id: produk.id, qty: 2, harga: 750_000 + produk.id }], ongkir: 10_000 }
const dibeli = await ok('ocn_catat_pembelian', beli)
assert.equal(dibeli.totalAmount, 1_510_000 + 2 * produk.id)
assert.match((await call('ocn_catat_pembelian', beli)).text, /sudah ada pengeluaran/)
assert.equal((await stokProduk()).stockQuantity, 2)
// Barang sudah terpakai: koreksi harga tidak boleh mengembalikan stok.
await web(`/api/packaging/${produk.id}`, { ...produk, pricePerUnit: (await stokProduk()).pricePerUnit, stockQuantity: 0 }, 'PUT')
const riwayat = async () => (await ok('ocn_cari_pembelian', { cari: tag })).data[0]
const baris = (await riwayat()).barang[0].baris_id
const koreksi = await ok('ocn_koreksi_harga_pembelian', { id: dibeli.id, baris: [{ baris_id: baris, harga: 650_000 }], ongkir: 0 })
assert.equal(koreksi.totalAmount, 1_300_000)
assert.equal((await riwayat()).barang[0].harga, 650_000)
const sesudah = await stokProduk()
assert.deepEqual([sesudah.stockQuantity, sesudah.pricePerUnit], [0, 650_000])
const biaya = (await ok('ocn_cari_pengeluaran', { cari: tag })).data[0]
assert.deepEqual([biaya.amount, biaya.fromPurchase, /ongkir/.test(biaya.description)], [1_300_000, true, false])
assert.match((await call('ocn_ubah_pengeluaran', { id: biaya.id, nominal: 1 })).text, /dari pembelian/)
// Simpan ulang di halaman Pembelian: stok hanya berubah sebesar selisih qty.
const simpanUlang = async (qty) => {
  await web(`/api/purchases/${dibeli.id}`, { date: today, supplier: beli.supplier, lines: [{ itemType: 'packaging', packagingId: produk.id, quantity: qty, stockQuantity: qty, unitPrice: 650_000 }] }, 'PUT')
  return (await stokProduk()).stockQuantity
}
assert.deepEqual([await simpanUlang(2), await simpanUlang(3), await simpanUlang(2)], [0, 1, 0])
const barisBaru = (await riwayat()).barang[0].baris_id
// Pembelian lama tidak menimpa harga dari pembelian yang lebih baru.
await ok('ocn_catat_pembelian', { ...beli, tanggal: '2026-02-15', ongkir: 0, barang: [{ produk_id: produk.id, qty: 1, harga: 700_000 + produk.id }] })
await ok('ocn_koreksi_harga_pembelian', { id: dibeli.id, baris: [{ baris_id: barisBaru, harga: 600_000 }] })
assert.deepEqual([(await stokProduk()).stockQuantity, (await stokProduk()).pricePerUnit], [1, 700_000 + produk.id])
await web(`/api/purchases/${dibeli.id}`, undefined, 'DELETE')
assert.equal((await stokProduk()).stockQuantity, 0)
assert.match((await call('ocn_koreksi_harga_pembelian', { id: (await riwayat()).id, baris: [{ baris_id: 999999, harga: 1 }] })).text, /bukan bagian/)

await ok('ocn_buat_jadwal', { tanggal: today, jam: '09:30', judul: 'Smoke MCP' })

const rab = await ok('ocn_buat_rab', {
  tanggal: today, pelanggan: 'Smoke', judul: 'Smoke RAB', tipe: 'install', lot_perlengkapan: 0,
  baris: [{ nama: 'Kamera', qty: 2, harga_modal: 100000, harga_jual: 150000 }, { jenis: 'jasa', nama: 'Pasang', qty: 2, harga_jual: 50000 }]
})
assert.equal(rab.totalSale, 400000)
assert.equal(rab.status, 'draft')
const edited = await ok('ocn_ubah_rab', { id: rab.id, judul: 'Smoke RAB 2', tambah_baris: [{ jenis: 'jasa', nama: 'Setting', qty: 1, harga_jual: 25000 }] })
assert.equal(edited.totalSale, 425000)
assert.equal(edited.lines.length, 3)
assert.equal(edited.customerName, 'Smoke')
assert.equal((await ok('ocn_ubah_rab', { id: rab.id, catatan: 'c' })).totalSale, 425000)
assert.match((await call('ocn_buat_rab', { tanggal: today, pelanggan: 'x', judul: 'x', tipe: 'install', baris: [{ nama: 'Tanpa harga', qty: 1 }] })).text, /harga_modal wajib/)
const link = (await ok('ocn_tautan_penawaran', { id: rab.id })).tautan
assert.equal((await fetch(link.replace('/q/', '/api/public/quotes/'))).status, 200)
assert.match((await call('ocn_detail_rab', { id: 999999 })).text, /RAB tidak ditemukan/)

const item = (await ok('ocn_cari_katalog', { cari: 'ka', limit: 1 })).data[0]
if (item) {
  const fromCatalog = await ok('ocn_buat_rab', { tanggal: today, pelanggan: 'Smoke', judul: 'Smoke katalog', tipe: 'install', lot_perlengkapan: 0, baris: [{ katalog_id: item.katalog_id, qty: 2 }] })
  assert.equal(fromCatalog.totalCost, item.harga_modal * 2)
  assert.equal(fromCatalog.totalSale, item.harga_jual_saran * 2)
}
const waiting = (await ok('ocn_cari_proyek', { status: 'waiting', limit: 1 })).data[0]
if (waiting) assert.equal((await ok('ocn_jadwalkan_proyek', { id: waiting.id, tanggal: today })).plannedStartDate, today)

const supply = (await ok('ocn_cek_stok', { jenis: 'perlengkapan', limit: 1 })).data[0]
if (supply) {
  const moved = await ok('ocn_ubah_stok_perlengkapan', { id: supply.id, perubahan: 3 })
  assert.equal(moved.stockQuantity, supply.stockQuantity + 3)
  await ok('ocn_ubah_stok_perlengkapan', { id: supply.id, perubahan: -3 })
}
const goods = (await ok('ocn_cek_stok', { jenis: 'produk', limit: 1 })).data[0]
if (goods) {
  const count = (jumlah, extra) => ({ tanggal: today, hitungan: [{ jenis: 'produk', id: goods.id, jumlah }], ...extra })
  const stockNow = async () => (await ok('ocn_cek_stok', { jenis: 'produk', limit: 100 })).data.find((p) => p.id === goods.id).stockQuantity
  const next = Math.max(goods.stockQuantity, 0) + 2
  assert.equal((await ok('ocn_stok_opname', count(next))).lines[0].diff, next - goods.stockQuantity)
  assert.equal(await stockNow(), goods.stockQuantity, 'pratinjau tidak mengubah stok')
  await ok('ocn_stok_opname', count(next, { simpan: true }))
  assert.equal(await stockNow(), next)
  await ok('ocn_stok_opname', count(Math.max(goods.stockQuantity, 0), { simpan: true }))
}
const sale = (await ok('ocn_cari_penjualan', { limit: 1 })).data[0]
if (sale) {
  const paid = await ok('ocn_ubah_pembayaran_penjualan', { id: sale.id, lunas: true, tanggal_bayar: today, metode: 'transfer' })
  assert.equal(paid.paymentStatus, 'paid')
  assert.equal((await ok('ocn_ubah_pembayaran_penjualan', { id: sale.id, lunas: false })).paymentStatus, 'unpaid')
}

// Putuskan sambungan dari Pengaturan
const { connections } = await fetch(`${base}/api/mcp/connections`, { headers: { cookie } }).then(json)
const mine = connections.filter((c) => c.clientName === 'Smoke <b>')
assert.ok(mine.length >= 2)
for (const c of mine) await fetch(`${base}/api/mcp/connections/${c.id}`, { method: 'DELETE', headers: { cookie } })
await assert.rejects(writer.mcp.listTools({}, { cacheMode: 'reload' }))
const logs = await fetch(`${base}/api/audit-logs`, { headers: { cookie } }).then(json)
assert.ok(logs.some((l) => l.summary.endsWith('via Claude') && l.username === username))
console.log(`Smoke MCP lulus (${readTools.length} tool baca)`)
