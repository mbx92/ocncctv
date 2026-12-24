import { getSettings } from '../../utils/settings.js'

// Nama dan nomor usaha untuk halaman "tautan tidak berlaku"; keduanya memang tercetak di setiap dokumen.
export default defineEventHandler(async () => {
  const settings = await getSettings()
  return { name: settings.invoiceBusinessName || 'OCN', phone: settings.invoicePhone || null }
})
