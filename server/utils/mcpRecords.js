import { addDaysYmd } from './dates.js'
import { purchaseStockMultiplier } from './cableRoll.js'

const DUPLICATE_DAYS = 3
const rp = (n) => `Rp ${n.toLocaleString('id-ID')}`
const reject = (statusMessage, statusCode = 400) => {
  throw createError({ statusCode, statusMessage })
}

const aroundDate = (tanggal) => ({ dateFrom: addDaysYmd(tanggal, -DUPLICATE_DAYS), dateTo: addDaysYmd(tanggal, DUPLICATE_DAYS) })

function rejectSameAmount(rows, nominal, jenis, label) {
  const same = rows.filter((r) => r.amount === nominal)
  if (!same.length) return
  const list = same.slice(0, 5).map((r) => `#${r.id} ${r.date} "${label(r)}"`).join('; ')
  reject(`Belum dicatat: sudah ada ${jenis} ${rp(nominal)} di tanggal berdekatan (${list}). Bila memang transaksi lain, ulangi dengan tetap_catat: true.`, 409)
}

/**
 * Cegah catatan ganda saat mencocokkan mutasi: tolak bila sudah ada pengeluaran (termasuk dari
 * pembelian) dengan nominal sama di sekitar tanggalnya. Tanggal bank sering beda 1-2 hari.
 */
export async function assertNotRecorded(api, { tanggal, nominal, tetap_catat }) {
  if (tetap_catat) return
  const rows = await api('/api/expenses', { query: aroundDate(tanggal) })
  rejectSameAmount(rows, nominal, 'pengeluaran', (r) => r.description)
}

/** Sama seperti pengeluaran, untuk setoran modal. Penarikan bernominal sama tidak dihitung. */
export async function assertNewDeposit(api, { tanggal, nominal, tetap_catat }) {
  if (tetap_catat) return
  const { transactions } = await api('/api/capital', { query: { type: 'deposit', ...aroundDate(tanggal) } })
  rejectSameAmount(transactions, nominal, 'setoran modal', (r) => r.notes || 'tanpa catatan')
}

/** Bayar bagian rekan di proyek sistem bukan biaya proyek; tanpa jenis ini bagi hasil salah hitung. */
export const systemCostKindOf = (category, systemProjectId) => (category === 'partner_share' && systemProjectId ? 'partner_payout' : null)

/** Isian tool → body POST /api/purchases, sekaligus memastikan barangnya ada. */
export function purchaseBody(a, { packaging, materials }) {
  const lines = a.barang.map((l, i) => {
    if (!l.produk_id === !l.perlengkapan_id) reject(`Barang ke-${i + 1}: isi salah satu, produk_id atau perlengkapan_id`)
    const isProduct = !!l.produk_id
    const item = (isProduct ? packaging : materials).find((r) => r.id === (l.produk_id || l.perlengkapan_id))
    if (!item) reject(`Barang ke-${i + 1}: ${isProduct ? `produk ${l.produk_id}` : `perlengkapan ${l.perlengkapan_id}`} tidak ditemukan`)
    // Sama dengan halaman Pembelian dan "Beli dari RAB": barang untuk proyek langsung terpakai,
    // kecuali kabel roll yang masuk stok dulu dan dipotong per meter saat proyek selesai.
    const toStock = !a.proyek_id || (isProduct && purchaseStockMultiplier(item) > 1)
    return {
      itemType: isProduct ? 'packaging' : 'material',
      packagingId: l.produk_id,
      materialId: l.perlengkapan_id,
      quantity: l.qty,
      stockQuantity: l.qty_masuk_stok ?? (toStock ? l.qty : 0),
      unitPrice: l.harga
    }
  })
  return {
    date: a.tanggal,
    supplier: a.supplier,
    notes: a.catatan,
    category: a.kategori,
    projectId: a.proyek_id,
    shippingFee: a.ongkir,
    platformFee: a.biaya_platform,
    lines
  }
}

export const purchaseTotal = (body) =>
  body.lines.reduce((total, l) => total + l.quantity * l.unitPrice, 0) + (body.shippingFee || 0) + (body.platformFee || 0)

const same = (a, b) => String(a || '').trim().toLowerCase() === String(b || '').trim().toLowerCase()

const SYSTEM_PROJECT_KEYS = {
  nama: 'name', klien: 'customerName', tahap: 'stage', kontak: 'customerContact', alamat: 'customerAddress', pic: 'picName',
  jenis: 'kind', deskripsi: 'description', perkiraan_nilai: 'estimatedValue', mulai: 'startedAt',
  target_serah_terima: 'targetHandoverAt', tanggal_serah_terima: 'handoverAt', catatan: 'notes'
}

/** Hanya kunci yang diisi: endpoint ubah mengosongkan kunci yang dikirim tanpa nilai. */
export function systemProjectBody(input) {
  const body = Object.fromEntries(Object.entries(SYSTEM_PROJECT_KEYS).filter(([k]) => input[k] !== undefined).map(([k, field]) => [field, input[k]]))
  if (!Object.keys(body).length) reject('Tidak ada yang diubah')
  return body
}

export function assertNewSystemProject(projects, { nama, klien }) {
  const found = projects.find((p) => same(p.name, nama) && same(p.customerName, klien))
  if (found) reject(`Proyek sistem "${found.name}" untuk ${found.customerName} sudah ada (#${found.id})`, 409)
}

export function assertNewTermin(payments, label) {
  const found = payments.find((p) => same(p.label, label))
  if (found) reject(`Termin "${found.label}" sudah ada di proyek ini (#${found.id}, ${rp(found.amount)})`, 409)
}

/**
 * Periksa kontrak baru sebelum ada yang ditulis, lalu ubah nominal termin menjadi baris
 * termin penawaran. Persen dibulatkan dari jumlah kumulatif supaya totalnya tepat 100.
 */
export function contractTerms(project, { nilai_kontrak: total, termin }) {
  if (project.businessModel === 'investment') reject('Proyek investasi tidak memakai kontrak')
  if (['lost', 'cancelled'].includes(project.stage)) reject('Proyek ini batal. Pindahkan tahapnya dulu', 409)
  if (project.quotes.length || project.execution.payments.length) {
    reject('Proyek ini sudah punya penawaran atau termin. Lanjutkan kontraknya di aplikasi OCN', 409)
  }
  const jumlah = termin.reduce((s, t) => s + t.nominal, 0)
  if (jumlah !== total) reject(`Jumlah termin ${rp(jumlah)} tidak sama dengan nilai kontrak ${rp(total)}`)
  const seen = []
  let sum = 0
  let before = 0
  return termin.map((t) => {
    assertNewTermin(seen, t.nama)
    seen.push({ id: seen.length + 1, label: t.nama, amount: t.nominal })
    sum += t.nominal
    const upTo = Math.round((sum * 10000) / total)
    const percent = (upTo - before) / 100
    before = upTo
    return { label: t.nama, trigger: t.pemicu, percent, amount: t.nominal, dueDate: t.jatuh_tempo }
  })
}
