import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { idParam } from '../../utils/systemProjects.js'

// Ubah progres / penanggung jawab / nama modul pelaksanaan (partial).
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const body = (await readBody(event)) || {}
  const patch = { updatedAt: new Date() }
  if (body.progress !== undefined) patch.progress = Math.min(Math.max(Math.round(Number(body.progress) || 0), 0), 100)
  if (body.assignee !== undefined) patch.assignee = String(body.assignee || '').trim().slice(0, 120) || null
  if (body.name !== undefined) {
    const name = String(body.name || '').trim().slice(0, 200)
    if (!name) throw createError({ statusCode: 400, statusMessage: 'Nama modul wajib diisi' })
    patch.name = name
  }
  const [row] = await useDb().update(schema.systemProjectModules).set(patch).where(eq(schema.systemProjectModules.id, id)).returning()
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Modul tidak ditemukan' })
  return row
})
