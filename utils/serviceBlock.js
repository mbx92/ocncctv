// Aturan murni blokir otomatis langganan (Coolify); dites di tests/server/serviceBlock.test.mjs.
//
// - Peringatan H+warnDays, tangguhkan H+suspendDays dari jatuh tempo invoice terlama yang belum lunas.
// - Penangguhan selalu didahului peringatan untuk invoice yang sama minimal sehari sebelumnya,
//   jadi tagihan lama tidak langsung terblokir saat fitur baru diaktifkan.
// - Yang ditangguhkan otomatis aktif lagi otomatis; yang ditangguhkan manual hanya dibuka manual.
import { addDays, diffDays, INVOICE_LEAD_DAYS } from './subscriptions.js'

export const BLOCK_MODES = {
  traefik: { label: 'Lewat Traefik', description: 'Domain dibelokkan ke halaman pemberitahuan. Tanpa ubah kode dan tanpa restart aplikasi.' },
  env: { label: 'Env SUSPENDED', description: 'Set env SUSPENDED=true lalu restart. Perlu sedikit kode di aplikasi klien.' },
  stop: { label: 'Hentikan aplikasi', description: 'Stop aplikasi di Coolify. Tanpa ubah kode, tapi pengunjung melihat pesan error.' }
}

export const SERVICE_STATUSES = {
  none: { label: 'Tidak terhubung', badge: 'bg-ink-100 text-ink-600' },
  active: { label: 'Aktif', badge: 'bg-emerald-100 text-emerald-700' },
  warning: { label: 'Peringatan', badge: 'bg-amber-100 text-amber-700' },
  suspended: { label: 'Ditangguhkan', badge: 'bg-amber-100 text-amber-700' },
  exempt: { label: 'Pengecualian', badge: 'bg-accent-100 text-accent-700' }
}

export const TEMP_ACTIVE_DAYS = 3

export function normalizeBlockDays(warn, suspend) {
  const num = (v, d) => (v === '' || v == null || !Number.isFinite(Number(v)) ? d : Math.round(Number(v)))
  const warnDays = num(warn, 3)
  const suspendDays = num(suspend, 7)
  if (warnDays < 1 || warnDays > 60) return { error: 'Hari peringatan harus 1–60.' }
  if (suspendDays <= warnDays) return { error: 'Hari tangguhkan harus lebih besar dari hari peringatan.' }
  if (suspendDays > 90) return { error: 'Hari tangguhkan maksimal 90.' }
  return { warnDays, suspendDays }
}

// apps: [{ suspendedMode }], invoices: invoice belum lunas [{ id, number, dueDate }].
export function serviceState({
  today, invoices = [], apps = [], subStatus = 'active', enabled = true, autoResume = true,
  warnDays = 3, suspendDays = 7, exemptUntil = null, warnedInvoiceId = null, warnedOn = null, suspendedBy = null
}) {
  const invoice = [...invoices].sort((a, b) => a.dueDate.localeCompare(b.dueDate) || a.id - b.id)[0] || null
  const lateDays = invoice ? Math.max(diffDays(invoice.dueDate, today), 0) : 0
  const exempt = !!exemptUntil && exemptUntil >= today
  const blocking = enabled && subStatus === 'active'
  const warned = !!invoice && warnedInvoiceId === invoice.id && !!warnedOn
  const anySuspended = apps.some((a) => a.suspendedMode)
  const allSuspended = anySuspended && apps.every((a) => a.suspendedMode)

  let warnOn = null
  let suspendOn = null
  if (invoice) {
    warnOn = addDays(invoice.dueDate, warnDays)
    const earliest = addDays(warned ? warnedOn : (warnOn > today ? warnOn : today), 1)
    suspendOn = addDays(invoice.dueDate, suspendDays)
    if (suspendOn < earliest) suspendOn = earliest
    if (exempt && suspendOn <= exemptUntil) suspendOn = addDays(exemptUntil, 1)
  }

  let key = 'active'
  if (!apps.length) key = 'none'
  else if (anySuspended) key = 'suspended'
  else if (exempt) key = 'exempt'
  else if (blocking && invoice && lateDays >= warnDays) key = 'warning'

  let action = null
  if (apps.length) {
    const due = !!invoice && lateDays >= suspendDays && !exempt
    if (anySuspended && suspendedBy !== 'manual' && !due) {
      if (autoResume && subStatus !== 'ended') action = 'resume'
    } else if (blocking && !exempt && !allSuspended && suspendedBy !== 'manual' && invoice && lateDays >= warnDays) {
      if (!warned) action = 'warn'
      else if (due && warnedOn < today) action = 'suspend'
    }
  }
  return { key, action, invoice, lateDays, warnOn, suspendOn: blocking ? suspendOn : null, partial: anySuspended && !allSuspended }
}

// Nomor WhatsApp dari teks kontak bebas ("Pak Andi · 0812-1234-5678") → 6281212345678.
export function waNumber(contact) {
  const m = String(contact || '').match(/(?:\+?62|0)[\d\s().-]{7,}/)
  if (!m) return null
  const digits = m[0].replace(/\D/g, '').replace(/^0/, '62')
  return digits.length >= 10 && digits.length <= 15 ? digits : null
}

// Lima tahap alur tagihan untuk halaman detail: terbit, jatuh tempo, peringatan, tangguhkan, lunas.
// tone: done (sudah lewat) | bad (sedang ditangguhkan) | todo. Tanpa invoice terbuka, memakai jatuh tempo berikutnya.
export function billingSteps(s, { nextDueDate = null, warnedOn = null } = {}) {
  const inv = s.invoice
  const due = inv?.dueDate || nextDueDate
  if (!due) return []
  const { warnDays, suspendDays, enabled } = s.config
  const anySuspended = s.apps.some((a) => a.suspendedMode)
  const isDue = (d) => !!inv && !!d && d <= s.today
  const suspendOn = inv ? s.suspendOn : enabled ? addDays(due, suspendDays) : null
  const step = (mark, label, date, note, tone) => ({ mark, label, date, note, tone })
  const tone = (d) => (isDue(d) ? 'done' : 'todo')
  const issue = inv?.issueDate || addDays(due, -INVOICE_LEAD_DAYS)
  const warn = inv && warnedOn ? warnedOn : s.warnOn || addDays(due, warnDays)
  return [
    step(`H-${INVOICE_LEAD_DAYS}`, 'Invoice terbit', issue, '', tone(issue)),
    step('H', 'Jatuh tempo', due, '', tone(due)),
    step(`H+${warnDays}`, 'Peringatan', enabled ? warn : null, enabled ? '' : 'blokir otomatis mati', enabled ? tone(warn) : 'todo'),
    anySuspended
      ? step(`H+${suspendDays}`, 'Ditangguhkan', s.suspendedOn, s.suspendedBy === 'manual' ? 'manual' : '', 'bad')
      : step(`H+${suspendDays}`, 'Tangguhkan', suspendOn, !suspendOn ? 'blokir otomatis mati' : s.dryRun ? 'mode uji' : '', 'todo'),
    step('Lunas', s.autoResume && s.suspendedBy !== 'manual' ? 'Aktif lagi otomatis' : 'Aktifkan manual', null, 'saat dibayar', 'todo')
  ]
}
