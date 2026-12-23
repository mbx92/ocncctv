// Data halaman yang gagal diambil karena server atau jaringan (bukan 4xx, yang punya pesannya sendiri).
export function useLoadFailed() {
  const nuxtApp = useNuxtApp()
  const failed = computed(() => Object.values(nuxtApp.payload._errors || {}).some((e) => e && (!e.statusCode || e.statusCode >= 500)))
  // Berapa EmptyState yang sudah menampilkan pesan gagal; layout tidak perlu mengulanginya.
  const shown = useState('loadFailedShown', () => 0)
  const retrying = useState('loadFailedRetrying', () => false)
  async function retry() {
    retrying.value = true
    try {
      await refreshNuxtData()
    } finally {
      retrying.value = false
    }
  }
  return { failed, shown, retrying, retry }
}
