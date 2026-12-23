const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des']

/** Ambil bagian YYYY-MM-DD, atau '' bila bukan tanggal. */
export function ymd(value) {
  const raw = String(value || '').slice(0, 10)
  return /^\d{4}-\d{2}-\d{2}$/.test(raw) ? raw : ''
}

/** Selisih hari `to - from`; 0 bila salah satunya kosong. */
export function daysBetween(from, to) {
  const a = ymd(from)
  const b = ymd(to)
  if (!a || !b) return 0
  return Math.round((Date.parse(`${b}T00:00:00Z`) - Date.parse(`${a}T00:00:00Z`)) / 86400000)
}

/** "14 Des"; tahun ditulis bila berbeda dari tahun `today`. */
export function shortDate(value, today) {
  const s = ymd(value)
  if (!s) return ''
  const [y, m, d] = s.split('-')
  const text = `${Number(d)} ${MONTHS[Number(m) - 1]}`
  return today && y !== String(today).slice(0, 4) ? `${text} ${y}` : text
}

/** "hari ini", "kemarin", "5 hari lalu", "besok", "3 hari lagi". */
export function relativeDay(value, today) {
  if (!ymd(value)) return ''
  const n = daysBetween(value, today)
  if (n === 0) return 'hari ini'
  if (n === 1) return 'kemarin'
  if (n === -1) return 'besok'
  return n > 0 ? `${n} hari lalu` : `${-n} hari lagi`
}

/** Catatan lama memakai "·" dan "→"; di layar ditulis dengan koma. */
export function plainText(value) {
  return String(value || '').replace(/ [·→] /g, ', ')
}
