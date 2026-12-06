import { parseYmd } from './projectStatus.js'
import { sanitizeText } from './sanitizeText.js'

export const CALENDAR_EVENT_KINDS = ['survey', 'meeting', 'followup', 'other']

export const calendarEventKindLabel = {
  survey: 'Cek lokasi',
  meeting: 'Meeting',
  followup: 'Follow-up',
  other: 'Lainnya'
}

export function normalizeCalendarEventKind(value) {
  const raw = String(value || '').trim()
  return CALENDAR_EVENT_KINDS.includes(raw) ? raw : null
}

// Jam opsional 'HH:mm'. Kosong -> null; format salah -> 400.
export function parseCalendarTime(value) {
  const raw = String(value ?? '').trim()
  if (!raw) return null
  const m = /^(\d{1,2}):(\d{2})(?::\d{2})?$/.exec(raw)
  if (!m || Number(m[1]) > 23 || Number(m[2]) > 59) {
    throw createError({ statusCode: 400, statusMessage: 'Format jam tidak valid (HH:mm)' })
  }
  return `${m[1].padStart(2, '0')}:${m[2]}`
}

export function parseCalendarEventBody(body) {
  const date = parseYmd(body?.date)
  if (!date) throw createError({ statusCode: 400, statusMessage: 'Tanggal wajib diisi' })
  const time = parseCalendarTime(body?.time)
  const kind = normalizeCalendarEventKind(body?.kind) || 'survey'
  const title = sanitizeText(body?.title || '')
  if (!title) throw createError({ statusCode: 400, statusMessage: 'Judul wajib diisi' })
  const customerName = sanitizeText(body?.customerName || '') || null
  const notes = sanitizeText(body?.notes || '') || null
  return { date, time, kind, title, customerName, notes }
}
