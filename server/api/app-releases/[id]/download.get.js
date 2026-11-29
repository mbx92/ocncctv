import { and, eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { useMinio, minioBucket } from '../../../utils/minio.js'
import { apkFilename, requireTabletApp } from '../../../utils/appReleases.js'

// GET /api/app-releases/:id/download
// Hanya dari aplikasi tablet yang sudah login (cookie sesi + header x-ocn-app), tidak dari browser.
export default defineEventHandler(async (event) => {
  const platform = requireTabletApp(event)
  const id = Number(getRouterParam(event, 'id'))
  if (!Number.isInteger(id) || id <= 0) throw createError({ statusCode: 404, statusMessage: 'File aplikasi tidak ditemukan' })
  const [row] = await useDb()
    .select()
    .from(schema.appReleases)
    .where(and(eq(schema.appReleases.id, id), eq(schema.appReleases.platform, platform)))
  if (!row) throw createError({ statusCode: 404, statusMessage: 'File aplikasi tidak ditemukan' })

  const stream = await useMinio().getObject(minioBucket(), row.objectKey)
  setResponseHeaders(event, {
    'Content-Type': 'application/vnd.android.package-archive',
    'Content-Length': String(row.sizeBytes),
    'Content-Disposition': `attachment; filename="${apkFilename(row)}"`,
    'Cache-Control': 'no-store'
  })
  return sendStream(event, stream)
})
