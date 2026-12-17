import { useDb } from '../../../db/index.js'
import { getQuoteOr404, idParam } from '../../../utils/systemProjects.js'
import { createSystemShareLink } from '../../../utils/systemExecution.js'

// Tautan penawaran untuk klien: hanya modul, biaya, total, termin & biaya berulang.
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const body = (await readBody(event).catch(() => ({}))) || {}
  const db = useDb()
  const quote = await getQuoteOr404(db, id)
  if (quote.status === 'replaced') throw createError({ statusCode: 400, statusMessage: 'Versi ini sudah diganti versi baru' })
  return createSystemShareLink(db, 'quote', id, { rotate: !!body.rotate })
})
