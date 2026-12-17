import { useDb } from '../../../db/index.js'
import { idParam } from '../../../utils/systemProjects.js'
import { createSystemShareLink } from '../../../utils/systemExecution.js'
import { getSubInvoiceOr404 } from '../../../utils/subscriptionBilling.js'

// body.kind: invoice | receipt
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const body = (await readBody(event).catch(() => ({}))) || {}
  const receipt = body.kind === 'receipt'
  const db = useDb()
  const inv = await getSubInvoiceOr404(db, id)
  if (inv.status === 'void') throw createError({ statusCode: 400, statusMessage: 'Invoice sudah dibatalkan' })
  if (receipt && inv.status !== 'paid') throw createError({ statusCode: 400, statusMessage: 'Invoice belum dibayar' })
  return createSystemShareLink(db, receipt ? 'sub_receipt' : 'sub_invoice', id, { rotate: !!body.rotate })
})
