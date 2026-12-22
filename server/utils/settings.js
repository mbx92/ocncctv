import { asc } from 'drizzle-orm'
import { useDb, schema } from '../db/index.js'

// Baris settings tunggal. Kalau tabel (karena data lama) berisi lebih dari satu
// baris, selalu pakai id terkecil supaya hasil baca & tulis konsisten.
async function firstSettingsRow(db) {
  const rows = await db.select().from(schema.appSettings).orderBy(asc(schema.appSettings.id)).limit(1)
  return rows[0] || null
}

// Ambil baris settings tunggal, buat dengan default kalau belum ada.
// Insert memakai id tetap 1 + ON CONFLICT DO NOTHING agar request yang datang
// bersamaan pada database kosong tidak membuat baris ganda.
export async function getSettings() {
  const db = useDb()
  const existing = await firstSettingsRow(db)
  if (existing) return existing
  await db.insert(schema.appSettings).values({ id: 1 }).onConflictDoNothing()
  return firstSettingsRow(db)
}

export function presentSettings(row) {
  const key = String(row?.erpSyncApiKey || '').trim()
  const {
    erpSyncApiKey: _erpSyncApiKey,
    coolifyTokenEnc: _coolifyTokenEnc,
    coolifyTokenHint: _coolifyTokenHint,
    coolifyBaseUrl: _coolifyBaseUrl,
    coolifyPublicUrl: _coolifyPublicUrl,
    coolifyNotice: _coolifyNotice,
    catalogSyncLastAt: _catalogSyncLastAt,
    catalogSyncLastSource: _catalogSyncLastSource,
    catalogSyncLastMessage: _catalogSyncLastMessage,
    catalogSyncCreated: _catalogSyncCreated,
    catalogSyncUpdated: _catalogSyncUpdated,
    catalogSyncRemoved: _catalogSyncRemoved,
    vapidPublicKey: _vapidPublicKey,
    vapidPrivateKey: _vapidPrivateKey,
    ...rest
  } = row || {}
  return {
    ...rest,
    erpSyncApiKeySet: !!key,
    erpSyncApiKeyHint: key ? `••••${key.slice(-4)}` : null
  }
}

export function erpSyncConfig(settings, runtime = {}) {
  const baseUrl = String(settings?.erpSyncBaseUrl || runtime.baseUrl || '').trim().replace(/\/+$/, '')
  const apiKey = String(settings?.erpSyncApiKey || runtime.apiKey || '').trim()
  return { baseUrl, apiKey }
}
