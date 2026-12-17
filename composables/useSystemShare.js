// Buat tautan dokumen klien Proyek Sistem lalu buka, bagikan, atau salin.
export function useSystemShare() {
  const busy = ref(false)

  async function share(endpoint, { title = 'Dokumen', body = {}, mode = 'share' } = {}) {
    busy.value = true
    // Buka tab lebih dulu (masih dalam klik) agar tidak diblokir popup blocker.
    const tab = mode === 'open' ? window.open('', '_blank') : null
    try {
      const res = await $fetch(endpoint, { method: 'POST', body })
      const url = `${window.location.origin}${res.path}`
      if (mode === 'open') {
        if (tab) tab.location.href = url
        else window.open(url, '_blank')
        return url
      }
      if (navigator.share) {
        try {
          await navigator.share({ title, text: title, url })
          return url
        } catch (e) {
          if (e?.name === 'AbortError') return url
        }
      }
      await navigator.clipboard.writeText(url)
      useToast().success(`Tautan disalin · berlaku ${res.ttlDays} hari.`)
      return url
    } catch (e) {
      tab?.close()
      useToast().error(e.data?.statusMessage || 'Gagal membuat tautan')
      return null
    } finally {
      busy.value = false
    }
  }

  return { busy, share }
}
