// Aturan murni kwitansi (tanpa DB) — dites di tests/server/receiptRules.test.mjs.

// "KWT/2611/" untuk tanggal terbit 2026-11-xx.
export function receiptPrefix(dateYmd) {
  const raw = String(dateYmd || '').slice(0, 10)
  const m = raw.match(/^(\d{4})-(\d{2})/)
  if (m) return `KWT/${m[1].slice(2)}${m[2]}/`
  const d = new Date()
  return `KWT/${String(d.getFullYear()).slice(2)}${String(d.getMonth() + 1).padStart(2, '0')}/`
}

// Urutan per bulan, gabungan DP + pelunasan. Nomor tidak pernah dipakai ulang karena baris tidak dihapus.
export function nextReceiptNumber(existing, dateYmd) {
  const prefix = receiptPrefix(dateYmd)
  let max = 0
  for (const number of existing || []) {
    const s = String(number || '')
    if (!s.startsWith(prefix)) continue
    const n = Number(s.slice(prefix.length))
    if (Number.isFinite(n) && n > max) max = n
  }
  return `${prefix}${String(max + 1).padStart(4, '0')}`
}

function dpValues(row) {
  return {
    date: row.date,
    amount: row.amount,
    method: row.method,
    notes: row.notes ?? null
  }
}

function byDateThenId(a, b) {
  const d = String(a.date).localeCompare(String(b.date))
  return d !== 0 ? d : (Number(a.id) || 0) - (Number(b.id) || 0)
}

// Rencanakan simpan daftar DP tanpa menghapus-tulis ulang semuanya, agar nomor kwitansi tetap.
// Klien lama (tablet) tidak mengirim id: cocokkan per urutan (tanggal, id) dengan DP yang ada.
// matchById: klien yang selalu mengirim id (web) — jangan pernah mencocokkan per urutan.
export function planDownPaymentSync(existing, incoming, { matchById = false } = {}) {
  const current = [...(existing || [])].sort(byDateThenId)
  const rows = incoming || []
  const updates = []
  const inserts = []
  const kept = new Set()

  const anyId = rows.some((r) => r.id != null && r.id !== '')
  if (!matchById && !anyId && current.length) {
    const ordered = rows.map((r, i) => ({ r, i })).sort((a, b) => String(a.r.date).localeCompare(String(b.r.date)) || a.i - b.i)
    ordered.forEach(({ r }, i) => {
      const match = current[i]
      if (match) {
        updates.push({ id: match.id, values: dpValues(r) })
        kept.add(match.id)
      } else inserts.push(dpValues(r))
    })
  } else {
    const known = new Map(current.map((r) => [Number(r.id), r]))
    for (const r of rows) {
      const id = Number(r.id)
      if (r.id != null && r.id !== '' && known.has(id) && !kept.has(id)) {
        updates.push({ id, values: dpValues(r) })
        kept.add(id)
      } else inserts.push(dpValues(r))
    }
  }

  const deletes = current.filter((r) => !kept.has(r.id)).map((r) => r.id)
  return { updates, inserts, deletes }
}

// Kwitansi pelunasan hanya untuk penjualan proyek yang lunas; satu yang aktif per penjualan.
export function decideSettlementAction(sale, active) {
  const eligible = !!sale?.productId && sale?.paymentStatus === 'paid'
  if (eligible && !active) return 'issue'
  if (!eligible && active) return 'void'
  return 'none'
}

const money = (v) => Math.max(Math.round(Number(v) || 0), 0)

// Baris "Ringkasan proyek" di kwitansi. DP diurutkan (tanggal, id); sisa tidak pernah negatif.
export function receiptSummary({ kind, projectValue, downPayments, downPaymentId, settlementAmount }) {
  const value = money(projectValue)
  const dps = [...(downPayments || [])].sort(byDateThenId)
  const rows = [{ label: 'Nilai proyek', value }]
  let paid = 0
  if (kind === 'settlement') {
    const dpTotal = dps.reduce((sum, r) => sum + money(r.amount), 0)
    if (dps.length) {
      const label = dps.length === 1 && dps[0].receiptNumber ? `Uang muka (${dps[0].receiptNumber})` : 'Uang muka'
      rows.push({ label, value: dpTotal })
    }
    const amount = money(settlementAmount)
    rows.push({ label: 'Dibayar dengan kwitansi ini', value: amount })
    paid = dpTotal + amount
  } else {
    const idx = dps.findIndex((r) => Number(r.id) === Number(downPaymentId))
    const upTo = idx === -1 ? dps : dps.slice(0, idx + 1)
    paid = upTo.reduce((sum, r) => sum + money(r.amount), 0)
    rows.push({ label: 'Dibayar s/d kwitansi ini', value: paid })
  }
  const remaining = Math.max(value - paid, 0)
  rows.push({ label: 'Sisa tagihan', value: remaining, strong: true })
  return { rows, remaining }
}

const MONTHS_LONG = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember']
const MONTHS_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des']

// "30 November 2026" (atau "30 Nov 2026" bila short).
export function formatLongDate(value, short = false) {
  const m = String(value || '').match(/^(\d{4})-(\d{2})-(\d{2})/)
  if (!m) return '-'
  const names = short ? MONTHS_SHORT : MONTHS_LONG
  return `${Number(m[3])} ${names[Number(m[2]) - 1]} ${m[1]}`
}
