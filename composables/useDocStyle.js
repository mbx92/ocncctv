import { parseQuoteStyle } from '~/utils/quoteStyle.js'

// Tampilan dokumen (ringkas atau resmi) disimpan di alamat halaman: ?tampilan=resmi.
export function useDocStyle() {
  const route = useRoute()
  const router = useRouter()
  const style = computed({
    get: () => parseQuoteStyle(route.query.tampilan),
    set(value) {
      const query = { ...route.query }
      if (value === 'resmi') query.tampilan = 'resmi'
      else delete query.tampilan
      router.replace({ query })
    }
  })
  const suffix = computed(() => (style.value === 'resmi' ? '?tampilan=resmi' : ''))
  return { style, suffix }
}
