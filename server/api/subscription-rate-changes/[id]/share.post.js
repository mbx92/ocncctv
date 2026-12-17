import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { idParam } from '../../../utils/systemProjects.js'
import { createSystemShareLink } from '../../../utils/systemExecution.js'

// Surat pemberitahuan perubahan tarif untuk klien.
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const db = useDb()
  const [ch] = await db.select().from(schema.subscriptionRateChanges).where(eq(schema.subscriptionRateChanges.id, id))
  if (!ch || ch.status === 'cancelled') throw createError({ statusCode: 404, statusMessage: 'Perubahan tarif tidak ditemukan' })
  return createSystemShareLink(db, 'notice', id)
})
