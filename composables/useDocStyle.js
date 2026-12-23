import { parseQuoteStyle } from '~/utils/quoteStyle.js'

// Tampilan dokumen (ringkas atau resmi) disimpan di alamat halaman: ?tampilan=resmi.
// Tanpa itu dipakai tampilan bawaan dari Pengaturan (fallback), bila halamannya mengirimkannya.
export function useDocStyle(fallback = () => 'ringkas') {
  const route = useRoute()
  const router = useRouter()
  const style = computed({
    get: () => parseQuoteStyle(route.query.tampilan || fallback()),
    set: (value) => router.replace({ query: { ...route.query, tampilan: value } })
  })
  const suffix = computed(() => (style.value === 'resmi' ? '?tampilan=resmi' : ''))
  return { style, suffix }
}
