import { parseDocDesign } from './docDesign.js'
import { terbilangRupiah } from './terbilang.js'

// Model dokumen bersama untuk invoice & penawaran (desain Penpot "11 · Dokumen").
// Web (DocSheet.vue), PDF (server/utils/docPdf.js), dan tablet menggambar objek ini apa adanya,
// jadi label, total, dan teks cukup diputuskan di sini.

const MONTHS = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember']
const MONTHS_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des']

export function formatDocIDR(value) {
  const n = Math.round(Number(value) || 0)
  const digits = String(Math.abs(n)).replace(/\B(?=(\d{3})+(?!\d))/g, '.')
  return n < 0 ? `-${digits}` : digits
}

function ymd(value) {
  if (!value) return null
  if (value instanceof Date) {
    if (Number.isNaN(value.getTime())) return null
    return [value.getFullYear(), value.getMonth() + 1, value.getDate()]
  }
  const m = String(value).match(/^(\d{4})-(\d{2})-(\d{2})/)
  return m ? [Number(m[1]), Number(m[2]), Number(m[3])] : null
}

export function formatDocDate(value, short = false) {
  const d = ymd(value)
  if (!d) return '-'
  return `${d[2]} ${(short ? MONTHS_SHORT : MONTHS)[d[1] - 1]} ${d[0]}`
}

const rp = (n) => `Rp ${formatDocIDR(n)}`
const minus = (n) => `− ${formatDocIDR(n)}`
const capitalize = (s) => (s ? s.charAt(0).toUpperCase() + s.slice(1) : s)
const clean = (v) => {
  const s = String(v ?? '').trim()
  return s || null
}
const lines = (v) => (Array.isArray(v) ? v : String(v ?? '').split('\n')).map((s) => String(s).trim()).filter(Boolean)

function docBusiness(business) {
  return {
    name: clean(business?.name) || 'OCN',
    address: clean(String(business?.address || '').replace(/\s*\n\s*/g, ', ')),
    phone: clean(business?.phone),
    design: parseDocDesign(business?.design)
  }
}

function docItem(item, no) {
  const service = item?.lineType === 'service'
  const qty = Number(item?.quantity) || 0
  const unit = clean(item?.unit) || (service ? 'ls' : 'pcs')
  return {
    no,
    name: clean(item?.name) || 'Item',
    service,
    qty: String(qty),
    unit,
    qtyLabel: `${qty} ${unit}`,
    price: formatDocIDR(item?.unitPrice),
    amount: formatDocIDR(item?.amount),
    note: clean(item?.note)
  }
}

function sign(official, business, place, date) {
  return {
    place: clean(place) || 'Denpasar',
    date: formatDocDate(date),
    role: clean(official?.signOff) || 'Hormat kami,',
    name: clean(official?.signer) || business.name,
    org: business.name,
    hint: clean(official?.signHint) || '(tanda tangan / stempel)'
  }
}

export function invoiceDoc(inv) {
  const paid = inv.paymentStatus === 'paid'
  const business = docBusiness(inv.business)
  const official = inv.official || {}
  const receipts = Array.isArray(inv.receipts) ? inv.receipts : []
  const dpReceipts = receipts.filter((r) => r.kind === 'dp')

  const rawSections = inv.sections?.length
    ? inv.sections
    : [{ title: null, items: inv.items?.length ? inv.items : inv.item ? [inv.item] : [] }]
  let no = 0
  const sections = rawSections
    .filter((s) => s.items?.length)
    .map((s) => ({ title: clean(s.title), items: s.items.map((item) => docItem(item, ++no)) }))
  const rows = sections.flatMap((s) => s.items)

  const discount = Math.round(Number(inv.discount) || 0)
  const dp = Math.round(Number(inv.downPayment) || 0)
  const dpLabel =
    dpReceipts.length === 1
      ? `Uang muka · ${dpReceipts[0].number}`
      : dpReceipts.length > 1
        ? `Uang muka · ${dpReceipts.length} kwitansi`
        : 'Uang muka (DP)'
  const totals =
    discount || dp
      ? [
          { label: 'Subtotal', value: formatDocIDR(inv.subtotal) },
          ...(discount ? [{ label: clean(inv.discountLabel) || 'Diskon', value: minus(discount) }] : []),
          ...(dp ? [{ label: dpLabel, value: minus(dp) }] : [])
        ]
      : []
  const grandLabel = paid ? 'Total dibayar' : dp ? 'Sisa tagihan' : 'Total tagihan'

  const terms = lines(official.terms)
  const left =
    paid && receipts.length
      ? {
          title: 'KWITANSI TERKAIT',
          lines: receipts.map(
            (r) => `${r.number} · ${r.kind === 'dp' ? 'Uang muka' : 'Pelunasan'} · ${formatDocDate(r.date, true)} · ${rp(r.amount)}`
          )
        }
      : terms.length
        ? { title: 'PEMBAYARAN', lines: terms }
        : null

  const status = [clean(inv.paymentStatusLabel) || (paid ? 'Lunas' : 'Belum lunas'), clean(inv.paymentMethodLabel)]
    .filter(Boolean)
    .join(' · ')
  const meta = [
    { label: 'No.', value: clean(inv.invoiceNumber) || '-', mono: true },
    { label: 'Tanggal', value: formatDocDate(inv.date) },
    { label: 'Status', value: status },
    ...(paid && inv.paidAt
      ? [{ label: 'Dibayar', value: formatDocDate(inv.paidAt) }]
      : !paid && inv.dueDate
        ? [{ label: 'Jatuh tempo', value: formatDocDate(inv.dueDate) }]
        : [])
  ]
  const paidLine = paid
    ? [`Telah dibayar lunas.${receipts.length ? ` Bukti pembayaran: kwitansi ${receipts.map((r) => r.number).join(', ')}.` : ''}`]
    : []

  return {
    kind: 'invoice',
    bandWord: 'INVOICE',
    kindLabel: paid ? 'LUNAS' : 'TAGIHAN',
    number: clean(inv.invoiceNumber) || '-',
    date: formatDocDate(inv.date, true),
    dateLong: formatDocDate(inv.date),
    to: { label: 'DITAGIHKAN KEPADA', name: clean(inv.customerName) || 'Pelanggan' },
    project: clean(inv.title) ? { label: 'PROYEK', value: clean(inv.title) } : null,
    right: paid
      ? inv.paidAt
        ? { label: 'TANGGAL LUNAS', value: formatDocDate(inv.paidAt, true) }
        : null
      : inv.dueDate
        ? { label: 'JATUH TEMPO', value: formatDocDate(inv.dueDate, true) }
        : null,
    badge: paid ? { text: 'LUNAS', tone: 'paid' } : { text: 'BELUM LUNAS', tone: 'unpaid' },
    stamp: paid ? { text: 'LUNAS' } : null,
    sections,
    rows,
    totals,
    box: { label: grandLabel.toUpperCase(), amount: formatDocIDR(inv.total) },
    grand: { label: grandLabel, value: rp(inv.total) },
    terbilang: capitalize(terbilangRupiah(inv.total)),
    left,
    note: clean(inv.notes),
    signInRingkas: true,
    sign: sign(official, business, inv.city, paid ? inv.paidAt || inv.date : inv.date),
    official: {
      title: clean(official.title) || 'INVOICE',
      subtitle: clean(inv.title),
      greeting: clean(official.greeting) || 'Dengan hormat,',
      intro: clean(official.intro) || 'Bersama ini kami sampaikan tagihan sebagai berikut:',
      terms: [...paidLine, ...terms],
      closing: clean(official.closing)
    },
    meta,
    footer: clean(inv.business?.footer),
    business
  }
}

export function quoteDoc(q) {
  const pkg = !!q.docLabel
  const business = docBusiness(q.business)
  const official = q.official || {}
  const items = Array.isArray(q.items) ? q.items : []
  const rows = items.map((item, i) => docItem(item, i + 1))

  const goods = items.filter((i) => i.lineType !== 'service')
  const services = items.filter((i) => i.lineType === 'service')
  let no = 0
  const sections =
    goods.length && services.length
      ? [
          { title: 'Barang', items: goods.map((i) => docItem(i, ++no)) },
          { title: 'Jasa', items: services.map((i) => docItem(i, ++no)) }
        ]
      : rows.length
        ? [{ title: null, items: rows }]
        : []

  const job = clean(q.jobTypeLabel)
  const terms = pkg ? ['Dokumen ini adalah daftar harga paket, bukan invoice.'] : lines(official.terms)
  return {
    kind: pkg ? 'package' : 'quote',
    bandWord: pkg ? 'PAKET' : 'PENAWARAN',
    kindLabel: pkg ? 'PAKET' : 'PENAWARAN',
    number: clean(q.quoteNumber) || '-',
    date: formatDocDate(q.date, true),
    dateLong: formatDocDate(q.date),
    to: pkg ? { label: 'PAKET', name: clean(q.title) || 'Paket' } : { label: 'KEPADA', name: clean(q.customerName) || 'Pelanggan' },
    project: pkg ? null : { label: 'PEKERJAAN', value: clean(q.title) || '-' },
    right: job ? { label: 'JENIS PEKERJAAN', value: job } : null,
    badge: null,
    stamp: null,
    sections,
    rows,
    totals: [],
    box: { label: pkg ? 'HARGA PAKET' : 'TOTAL PENAWARAN', amount: formatDocIDR(q.total) },
    grand: { label: 'Total', value: rp(q.total) },
    terbilang: capitalize(terbilangRupiah(q.total)),
    left: terms.length ? { title: 'KETERANGAN', lines: terms } : { title: 'KETERANGAN', lines: ['Dokumen ini adalah penawaran harga, bukan invoice.'] },
    note: clean(q.notes),
    signInRingkas: false,
    sign: sign(official, business, q.city, q.date),
    official: {
      title: clean(official.title) || (pkg ? 'DAFTAR HARGA PAKET' : 'SURAT PENAWARAN HARGA'),
      subtitle: job ? `Jenis pekerjaan: ${job}` : pkg ? clean(q.title) : null,
      greeting: clean(official.greeting) || 'Dengan hormat,',
      intro: clean(official.intro) || (pkg ? `Berikut daftar harga paket ${clean(q.title) || ''}:`.replace(' :', ':') : 'Bersama ini kami sampaikan penawaran harga sebagai berikut:'),
      terms,
      closing: clean(official.closing)
    },
    meta: [
      { label: 'No.', value: clean(q.quoteNumber) || '-', mono: true },
      { label: 'Tanggal', value: formatDocDate(q.date) }
    ],
    footer: clean(q.business?.footer),
    business
  }
}

// ---------- Penulisan di lembar dokumen ----------
// Model di atas tetap memakai label lama karena tablet yang belum diperbarui membacanya juga.

/** "JATUH TEMPO" → "Jatuh tempo". Teks campuran dibiarkan. */
export function docCase(label) {
  const s = String(label ?? '')
  return s && s === s.toUpperCase() ? s.charAt(0) + s.slice(1).toLowerCase() : s
}

/** Pemisah lama "·" dan "—" ditulis dengan koma. */
export function docText(value) {
  return String(value ?? '').replace(/ [·—] /g, ', ')
}

/** "− 9.200.000" → "- Rp 9.200.000"; "685.000" → "Rp 685.000". */
export function docMoney(value) {
  const s = String(value ?? '').trim()
  const m = /^([−+-])\s*(.*)$/.exec(s)
  if (m) return `${m[1] === '+' ? '+' : '-'} ${docMoney(m[2])}`
  return s.startsWith('Rp') ? s : `Rp ${s}`
}
