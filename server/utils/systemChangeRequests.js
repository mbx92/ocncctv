export function parseChangeRequestBody(body = {}) {
  const title = String(body.title || '').trim().slice(0, 200)
  if (!title) throw createError({ statusCode: 400, statusMessage: 'Judul perubahan wajib diisi' })
  const days = Number(body.days)
  return {
    title,
    description: String(body.description || '').replace(/\r\n/g, '\n').trim().slice(0, 5000) || null,
    days: Number.isFinite(days) && days > 0 ? Math.round(days * 100) / 100 : null,
    amount: Math.max(Math.round(Number(body.amount) || 0), 0),
    requestedBy: String(body.requestedBy || '').trim().slice(0, 120) || null
  }
}

export function crCode(seq) {
  return `CR-${String(seq).padStart(2, '0')}`
}
