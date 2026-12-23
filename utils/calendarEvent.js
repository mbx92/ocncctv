export const CALENDAR_EVENT_KINDS = ['survey', 'meeting', 'followup', 'other']

export const calendarEventKindLabel = {
  survey: 'Cek lokasi',
  meeting: 'Meeting',
  followup: 'Follow-up',
  other: 'Lainnya'
}

export function normalizeCalendarEventKind(value) {
  const raw = String(value || '').trim()
  return CALENDAR_EVENT_KINDS.includes(raw) ? raw : 'survey'
}

export function calendarEventKindClass(kind) {
  const key = normalizeCalendarEventKind(kind)
  if (key === 'meeting') return 'bg-violet-100 text-violet-700'
  if (key === 'followup') return 'bg-ink-200 text-ink-800'
  if (key === 'other') return 'bg-ink-100 text-ink-600'
  return 'bg-amber-100 text-amber-700'
}

export function calendarEventKindDot(kind) {
  const key = normalizeCalendarEventKind(kind)
  if (key === 'meeting') return 'bg-violet-500'
  if (key === 'followup') return 'bg-ink-700'
  if (key === 'other') return 'bg-ink-400'
  return 'bg-amber-500'
}
