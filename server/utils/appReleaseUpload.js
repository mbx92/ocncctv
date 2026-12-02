import { createHash, randomUUID } from 'node:crypto'
import { mkdir, readdir, readFile, rm, stat, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { useDb, schema } from '../db/index.js'
import { useMinio, minioBucket, ensureBucket } from './minio.js'
import { logAudit } from './audit.js'
import { readApkInfo } from './apkInfo.js'
import { withStep } from './stepError.js'
import { latestRelease, parsePlatform, presentRelease } from './appReleases.js'

export const MAX_APK_SIZE = 200 * 1024 * 1024
// Upload bertahap: tiap potongan kecil agar lolos batas ukuran/timeout proxy (Cloudflare, Traefik).
export const MAX_CHUNK_SIZE = 8 * 1024 * 1024
export const MAX_CHUNKS = Math.ceil(MAX_APK_SIZE / (1024 * 1024)) // potongan minimal 1 MB
const STALE_MS = 6 * 60 * 60 * 1000
const UPLOAD_ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

const uploadRoot = () => join(tmpdir(), 'ocn-app-uploads')

export function parseUploadId(value) {
  const id = String(value || '').trim().toLowerCase()
  if (!UPLOAD_ID.test(id)) throw createError({ statusCode: 400, statusMessage: 'uploadId tidak valid' })
  return id
}

export function parseChunkCount(value) {
  const n = Number(value)
  if (!Number.isInteger(n) || n < 1 || n > MAX_CHUNKS) {
    throw createError({ statusCode: 400, statusMessage: 'Jumlah potongan tidak valid' })
  }
  return n
}

// Hapus sisa upload yang ditinggalkan (tab ditutup di tengah jalan).
async function cleanupStale() {
  let names = []
  try {
    names = await readdir(uploadRoot())
  } catch {
    return
  }
  const now = Date.now()
  await Promise.all(
    names.map(async (name) => {
      const dir = join(uploadRoot(), name)
      try {
        if (now - (await stat(dir)).mtimeMs > STALE_MS) await rm(dir, { recursive: true, force: true })
      } catch {
        // abaikan
      }
    })
  )
}

export async function saveChunk(uploadId, index, total, data) {
  if (!Number.isInteger(index) || index < 0 || index >= total) {
    throw createError({ statusCode: 400, statusMessage: 'Nomor potongan tidak valid' })
  }
  if (!data?.length) throw createError({ statusCode: 400, statusMessage: 'Potongan kosong' })
  if (data.length > MAX_CHUNK_SIZE) throw createError({ statusCode: 413, statusMessage: 'Potongan terlalu besar' })
  if (index === 0) await cleanupStale()
  await withStep('menyimpan potongan upload di server', async () => {
    const dir = join(uploadRoot(), uploadId)
    await mkdir(dir, { recursive: true })
    await writeFile(join(dir, String(index)), data)
  })
}

export async function assembleChunks(uploadId, total) {
  const dir = join(uploadRoot(), uploadId)
  const parts = []
  let size = 0
  for (let i = 0; i < total; i++) {
    let buf
    try {
      buf = await readFile(join(dir, String(i)))
    } catch {
      throw createError({ statusCode: 400, statusMessage: `Potongan ${i + 1} dari ${total} belum terunggah. Ulangi unggah.` })
    }
    size += buf.length
    if (size > MAX_APK_SIZE) throw createError({ statusCode: 413, statusMessage: 'Ukuran APK maksimal 200 MB' })
    parts.push(buf)
  }
  return Buffer.concat(parts, size)
}

export function discardUpload(uploadId) {
  return rm(join(uploadRoot(), uploadId), { recursive: true, force: true }).catch(() => {})
}

// Validasi APK → simpan ke MinIO → catat rilis. Versi dibaca dari AndroidManifest di dalam APK.
export async function publishRelease(event, { data, filename, notes, mandatory, platform: rawPlatform }) {
  if (!data?.length) throw createError({ statusCode: 400, statusMessage: 'File APK wajib diunggah' })
  if (!/\.apk$/i.test(filename || '')) throw createError({ statusCode: 400, statusMessage: 'File harus berformat .apk' })
  if (data.length > MAX_APK_SIZE) throw createError({ statusCode: 413, statusMessage: 'Ukuran APK maksimal 200 MB' })

  let info
  try {
    info = readApkInfo(data)
  } catch (e) {
    throw createError({ statusCode: 400, statusMessage: `APK tidak bisa dibaca: ${e.message}` })
  }
  if (!info.versionCode || !info.versionName) {
    throw createError({ statusCode: 400, statusMessage: 'Versi tidak ditemukan di APK' })
  }

  const platform = parsePlatform(rawPlatform)
  const current = await withStep('membaca rilis terakhir dari database', () => latestRelease(platform))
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

  const sha256 = createHash('sha256').update(data).digest('hex')
  const objectKey = `app-releases/${platform}/${info.versionCode}-${randomUUID()}.apk`
  await withStep('menyimpan APK ke penyimpanan (MinIO)', async () => {
    await ensureBucket()
    await useMinio().putObject(minioBucket(), objectKey, data, data.length, {
      'Content-Type': 'application/vnd.android.package-archive'
    })
  })

  const rows = await withStep('mencatat rilis di database', () => useDb()
    .insert(schema.appReleases)
    .values({
      platform,
      versionName: info.versionName,
      versionCode: info.versionCode,
      packageName: info.packageName,
      notes: String(notes || '').trim().slice(0, 2000) || null,
      mandatory: ['1', 'true', 'on', 'yes'].includes(String(mandatory ?? '').trim().toLowerCase()),
      objectKey,
      filename: String(filename).slice(0, 255),
      sizeBytes: data.length,
      sha256,
      uploadedBy: event.context.auth?.id || null
    })
    .returning())
  await withStep('mencatat log audit', () => logAudit(event, {
    action: 'create',
    entity: 'app_release',
    entityId: rows[0].id,
    summary: `Rilis aplikasi tablet ${info.versionName} (build ${info.versionCode})`
  }))
  return { ...presentRelease(rows[0]), filename: rows[0].filename }
}
