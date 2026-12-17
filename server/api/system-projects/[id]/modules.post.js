import { useDb, schema } from '../../../db/index.js'
import { getProjectOr404, idParam } from '../../../utils/systemProjects.js'

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const body = (await readBody(event)) || {}
  const name = String(body.name || '').trim().slice(0, 200)
  if (!name) throw createError({ statusCode: 400, statusMessage: 'Nama modul wajib diisi' })
  const db = useDb()
  await getProjectOr404(db, id)
  const [row] = await db.insert(schema.systemProjectModules).values({
    projectId: id,
    name,
    description: String(body.description || '').trim() || null,
    price: Math.max(Math.round(Number(body.price) || 0), 0),
    days: Math.max(Number(body.days) || 0, 0),
    sortOrder: 100
  }).returning()
  return row
})
