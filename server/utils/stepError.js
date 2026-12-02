import { createError } from 'h3'

/**
 * Jalankan satu tahap proses; error tak terduga (bukan 4xx validasi) dicatat di log server
 * dan dikembalikan sebagai 500 yang menyebut tahap + pesan aslinya, agar admin tahu apa yang gagal.
 */
export async function withStep(step, fn) {
  try {
    return await fn()
  } catch (e) {
    const code = Number(e?.statusCode) || 0
    if (code >= 400 && code < 500) throw e
    console.error(`[${step}]`, e)
    const reason = String(e?.cause?.message || e?.message || e || 'error tidak diketahui').slice(0, 300)
    throw createError({ statusCode: 500, statusMessage: `Gagal ${step}: ${reason}` })
  }
}
