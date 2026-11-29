import { desc } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { presentRelease } from '../../utils/appReleases.js'

export default defineEventHandler(async () => {
  const rows = await useDb()
    .select()
    .from(schema.appReleases)
    .orderBy(desc(schema.appReleases.versionCode), desc(schema.appReleases.id))
  return rows.map((row) => ({ ...presentRelease(row), filename: row.filename }))
})
