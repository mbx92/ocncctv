import { asc } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'

// Tarif harian per peran (Pengaturan → Harga). Biaya internal hanya tampil di aplikasi,
// tidak pernah di dokumen klien.
export default defineEventHandler(async () => {
  return useDb()
    .select()
    .from(schema.systemRoles)
    .orderBy(asc(schema.systemRoles.sortOrder), asc(schema.systemRoles.id))
})
