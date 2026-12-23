import { customerPasswords, noStore } from '../../../../utils/deviceAccess.js'
import { renderHandoverPdf } from '../../../../utils/handoverPdf.js'

// Berisi password; hanya untuk pelanggan yang sudah memasukkan kode dan menandatangani.
export default defineEventHandler(async (event) => {
  const doc = await customerPasswords(event, getRouterParam(event, 'token'))
  noStore(event)
  setResponseHeaders(event, { 'Content-Type': 'application/pdf', 'Content-Disposition': `attachment; filename="Akses-${doc.number}.pdf"` })
  return send(event, Buffer.from(await renderHandoverPdf(doc, { passwords: true })))
})
