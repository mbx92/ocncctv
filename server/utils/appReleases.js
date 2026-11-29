import { and, desc, eq } from 'drizzle-orm'
import { useDb, schema } from '../db/index.js'

export const APP_PLATFORMS = ['android-tablet']

export function parsePlatform(value) {
  const platform = String(value || 'android-tablet').trim()
  if (!APP_PLATFORMS.includes(platform)) {
    throw createError({ statusCode: 400, statusMessage: 'Platform aplikasi tidak dikenal' })
  }
  return platform
}

export function releaseDownloadPath(row) {
  return `/api/app-releases/${row.id}/download`
}

// Header yang dikirim aplikasi tablet. Bersama cookie sesi (wajib login), cek versi & unduh APK
// hanya bisa dari aplikasi yang sudah terpasang, bukan dari browser.
export const APP_CLIENT_HEADER = 'x-ocn-app'

export function requireTabletApp(event) {
  const client = String(getRequestHeader(event, APP_CLIENT_HEADER) || '').trim()
  if (!APP_PLATFORMS.includes(client)) {
    throw createError({ statusCode: 403, statusMessage: 'Pembaruan hanya bisa diunduh dari aplikasi tablet OCN' })
  }
  return client
}

export function apkFilename(row) {
  return `OCN-Tablet-${String(row.versionName).replace(/[^0-9A-Za-z._-]/g, '')}.apk`
}

// Bentuk yang dibaca aplikasi tablet (tanpa object key MinIO).
export function presentRelease(row) {
  if (!row) return null
  return {
    id: row.id,
    platform: row.platform,
    versionName: row.versionName,
    versionCode: row.versionCode,
    packageName: row.packageName,
    notes: row.notes || '',
    mandatory: !!row.mandatory,
    sizeBytes: row.sizeBytes,
    sha256: row.sha256,
    downloadPath: releaseDownloadPath(row),
    createdAt: row.createdAt
  }
}

export async function latestRelease(platform) {
  const rows = await useDb()
    .select()
    .from(schema.appReleases)
    .where(eq(schema.appReleases.platform, platform))
    .orderBy(desc(schema.appReleases.versionCode), desc(schema.appReleases.id))
    .limit(1)
  return rows[0] || null
}

// Ada rilis wajib di antara versi terpasang dan versi terbaru → pembaruan wajib.
export async function hasMandatoryAfter(platform, currentCode) {
  const rows = await useDb()
    .select({ versionCode: schema.appReleases.versionCode })
    .from(schema.appReleases)
    .where(and(eq(schema.appReleases.platform, platform), eq(schema.appReleases.mandatory, true)))
  return rows.some((r) => r.versionCode > currentCode)
}
