import { createHash, randomUUID } from 'node:crypto'
import { useDb, schema } from '../../db/index.js'
import { useMinio, minioBucket, ensureBucket } from '../../utils/minio.js'
import { requireAdmin } from '../../utils/rbac.js'
import { logAudit } from '../../utils/audit.js'
import { readApkInfo } from '../../utils/apkInfo.js'
import { latestRelease, parsePlatform, presentRelease } from '../../utils/appReleases.js'

const MAX_SIZE = 200 * 1024 * 1024

function field(parts, name) {
  const part = parts.find((p) => p.name === name && !p.filename)
  return part ? part.data.toString('utf8').trim() : ''
}

// POST /api/app-releases (multipart): file=<apk>, notes, mandatory=1, platform
// Versi dibaca otomatis dari AndroidManifest di dalam APK.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const parts = (await readMultipartFormData(event)) || []
  const file = parts.find((p) => p.name === 'file' && p.filename)
  if (!file) throw createError({ statusCode: 400, statusMessage: 'File APK wajib diunggah (field "file")' })
  if (!/\.apk$/i.test(file.filename)) throw createError({ statusCode: 400, statusMessage: 'File harus berformat .apk' })
  if (file.data.length > MAX_SIZE) throw createError({ statusCode: 413, statusMessage: 'Ukuran APK maksimal 200 MB' })

  let info
  try {
    info = readApkInfo(file.data)
  } catch (e) {
    throw createError({ statusCode: 400, statusMessage: `APK tidak bisa dibaca: ${e.message}` })
  }
  if (!info.versionCode || !info.versionName) {
    throw createError({ statusCode: 400, statusMessage: 'Versi tidak ditemukan di APK' })
  }

  const platform = parsePlatform(field(parts, 'platform'))
  const current = await latestRelease(platform)
  if (current?.packageName && info.packageName && current.packageName !== info.packageName) {
    throw createError({
      statusCode: 400,
      statusMessage: `Paket APK (${info.packageName}) berbeda dengan rilis sebelumnya (${current.packageName})`
    })
  }
  if (current && info.versionCode <= current.versionCode) {
    throw createError({
      statusCode: 409,
      statusMessage: `Build ${info.versionCode} harus lebih besar dari rilis terakhir (${current.versionName} · build ${current.versionCode}). Naikkan "version" di tablet/pubspec.yaml lalu build ulang.`
    })
  }

  const sha256 = createHash('sha256').update(file.data).digest('hex')
  const objectKey = `app-releases/${platform}/${info.versionCode}-${randomUUID()}.apk`
  await ensureBucket()
  await useMinio().putObject(minioBucket(), objectKey, file.data, file.data.length, {
    'Content-Type': 'application/vnd.android.package-archive'
  })

  const mandatoryRaw = field(parts, 'mandatory').toLowerCase()
  const rows = await useDb()
    .insert(schema.appReleases)
    .values({
      platform,
      versionName: info.versionName,
      versionCode: info.versionCode,
      packageName: info.packageName,
      notes: field(parts, 'notes').slice(0, 2000) || null,
      mandatory: ['1', 'true', 'on', 'yes'].includes(mandatoryRaw),
      objectKey,
      filename: file.filename,
      sizeBytes: file.data.length,
      sha256,
      uploadedBy: event.context.auth?.id || null
    })
    .returning()
  await logAudit(event, {
    action: 'create',
    entity: 'app_release',
    entityId: rows[0].id,
    summary: `Rilis aplikasi tablet ${info.versionName} (build ${info.versionCode})`
  })
  return { ...presentRelease(rows[0]), filename: rows[0].filename }
})
