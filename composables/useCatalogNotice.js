const STORAGE_KEY = 'ocn.catalogNoticeSeenAt'
const NOTICE_KEY = 'catalog-notice'
let pollStarted = false

export function useCatalogNotice() {
  const isTechnician = computed(() => useState('authUser').value?.role === 'technician')
  const { data, refresh } = useFetch('/api/catalog/notice', {
    key: NOTICE_KEY,
    default: () => null,
    immediate: !isTechnician.value
  })

  // seenAt tersimpan di localStorage (hanya ada di browser). Agar HTML server dan
  // render pertama client sama (tanpa hydration mismatch), status "belum dibaca"
  // baru dihitung setelah app ter-mount; sebelum itu titik notifikasi disembunyikan.
  const seenAt = useState('catalogNoticeSeenAt', () => '')
  const ready = useState('catalogNoticeReady', () => false)
  if (import.meta.client && !ready.value) {
    onNuxtReady(() => {
      try {
        const stored = localStorage.getItem(STORAGE_KEY) || ''
        if (stored && (!seenAt.value || new Date(stored).getTime() > new Date(seenAt.value).getTime())) seenAt.value = stored
      } catch {
        /* ignore */
      }
      ready.value = true
    })
  }

  const synced = computed(() => Boolean(data.value?.lastSyncedAt))

  const unread = computed(() => {
    if (!ready.value) return false
    const at = data.value?.lastSyncedAt
    if (!at) return false
    if (!seenAt.value) return true
    const next = new Date(at).getTime()
    const seen = new Date(seenAt.value).getTime()
    if (!Number.isFinite(next)) return false
    if (!Number.isFinite(seen)) return true
    return next > seen
  })

  function markSeen() {
    const at = data.value?.lastSyncedAt
    if (!at) return
    seenAt.value = at
    if (import.meta.client) {
      try {
        localStorage.setItem(STORAGE_KEY, at)
      } catch {
        /* ignore quota / private mode */
      }
    }
  }

  if (import.meta.client && !pollStarted) {
    pollStarted = true
    setInterval(() => {
      if (useState('authUser').value?.role === 'technician') return
      refreshNuxtData(NOTICE_KEY)
    }, 5 * 60 * 1000)
  }

  return { notice: data, synced, unread, refresh, markSeen }
}

export function formatCatalogSyncTime(iso) {
  if (!iso) return ''
  const d = new Date(iso)
  if (Number.isNaN(d.getTime())) return ''
  return d.toLocaleString('id-ID', { dateStyle: 'medium', timeStyle: 'short' })
}
