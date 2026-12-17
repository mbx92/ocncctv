import { useDb } from '../../../db/index.js'
import { idParam } from '../../../utils/systemProjects.js'
import { createSystemShareLink, getPaymentOr404 } from '../../../utils/systemExecution.js'

// body.kind: invoice | receipt
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const body = (await readBody(event).catch(() => ({}))) || {}
  const kind = body.kind === 'receipt' ? 'receipt' : 'invoice'
  const db = useDb()
  const payment = await getPaymentOr404(db, id)
  if (kind === 'invoice' && !payment.invoiceNumber) throw createError({ statusCode: 400, statusMessage: 'Termin belum ditagihkan' })
  if (kind === 'receipt' && payment.status !== 'paid') throw createError({ statusCode: 400, statusMessage: 'Termin belum dibayar' })
  return createSystemShareLink(db, kind, id, { rotate: !!body.rotate })
})
