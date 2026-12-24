import { findHandover, handoverDocument, noStore } from '../../../utils/deviceAccess.js'
import { renderHandoverPdf } from '../../../utils/handoverPdf.js'

export default defineEventHandler(async (event) => {
  const row = await findHandover(getRouterParam(event, 'id'))
  if (!row.signedAt) throw createError({ statusCode: 409, statusMessage: 'Serah terima belum ditandatangani' })
  noStore(event)
  setResponseHeaders(event, { 'Content-Type': 'application/pdf', 'Content-Disposition': `attachment; filename="${row.number}.pdf"` })
  return send(event, Buffer.from(await renderHandoverPdf(await handoverDocument(row))))
})
