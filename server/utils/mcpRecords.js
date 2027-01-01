import { addDaysYmd } from './dates.js'
import { purchaseStockMultiplier } from './cableRoll.js'

const DUPLICATE_DAYS = 3
const rp = (n) => `Rp ${n.toLocaleString('id-ID')}`
const reject = (statusMessage, statusCode = 400) => {
  throw createError({ statusCode, statusMessage })
}

/**
 * Cegah catatan ganda saat mencocokkan mutasi: tolak bila sudah ada pengeluaran (termasuk dari
 * pembelian) dengan nominal sama di sekitar tanggalnya. Tanggal bank sering beda 1-2 hari.
 */
export async function assertNotRecorded(api, { tanggal, nominal, tetap_catat }) {
  if (tetap_catat) return
  const rows = await api('/api/expenses', {
    query: { dateFrom: addDaysYmd(tanggal, -DUPLICATE_DAYS), dateTo: addDaysYmd(tanggal, DUPLICATE_DAYS) }
  })
  const same = rows.filter((r) => r.amount === nominal)
  if (!same.length) return
  const list = same.slice(0, 5).map((r) => `#${r.id} ${r.date} "${r.description}"`).join('; ')
  reject(`Belum dicatat: sudah ada pengeluaran ${rp(nominal)} di tanggal berdekatan (${list}). Bila memang transaksi lain, ulangi dengan tetap_catat: true.`, 409)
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
