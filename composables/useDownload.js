// Unduh berkas yang dibuat server (PDF). Pesan salah dari server ikut ditampilkan.
export function useDownload() {
  const busy = ref(false)
  async function download(url, filename) {
    if (busy.value) return
    busy.value = true
    try {
      const blob = await $fetch(url, { responseType: 'blob' })
      const href = URL.createObjectURL(blob)
      const a = document.createElement('a')
      a.href = href
      a.download = String(filename).replace(/[^\w.-]+/g, '-')
      document.body.appendChild(a)
      a.click()
      a.remove()
      setTimeout(() => URL.revokeObjectURL(href), 10000)
    } catch (e) {
      // Badan galat ikut berupa blob, jadi pesannya diambil dari teks status.
      useToast().error(e.data?.statusMessage || e.statusMessage || 'Berkas gagal diunduh. Coba lagi.')
    } finally {
      busy.value = false
    }
  }
  return { busy, download }
}
