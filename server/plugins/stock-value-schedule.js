import { useDb, schema } from '../db/index.js'
import { recordStockValue } from '../utils/stockValue.js'

// Nilai stok dicatat tiap 10 menit, ditimpa per tanggal, supaya neraca tanggal lampau punya angkanya.
export default defineNitroPlugin(() => {
  if (import.meta.dev || import.meta.prerender) return
  const record = () => recordStockValue(useDb(), schema).catch((e) => console.error('[OCN] Catat nilai stok gagal:', e.message || e))
  setTimeout(record, 15_000)
  setInterval(record, 10 * 60 * 1000)
})
