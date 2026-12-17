import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { idParam } from '../../utils/systemProjects.js'

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const [row] = await useDb().delete(schema.systemProjectModules).where(eq(schema.systemProjectModules.id, id)).returning()
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Modul tidak ditemukan' })
  return { ok: true }
})
