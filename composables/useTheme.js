import { THEME_MODES, themeIsDark } from '~/utils/theme.js'

export function useTheme() {
  const router = useRouter()
  const cookie = useCookie('ocn-tema', { maxAge: 60 * 60 * 24 * 365, sameSite: 'lax', default: () => 'terang' })
  const mode = computed(() => (THEME_MODES.some((t) => t.value === cookie.value) ? cookie.value : 'terang'))
  // Diisi setelah halaman hidup, supaya HTML server sama dengan render pertama di browser.
  const isDark = useState('themeDark', () => false)

  function apply() {
    if (!import.meta.client) return
    isDark.value = themeIsDark(mode.value, window.matchMedia('(prefers-color-scheme: dark)').matches, router.currentRoute.value.path)
    document.documentElement.classList.toggle('dark', isDark.value)
  }
  function set(value) {
    cookie.value = value
    apply()
  }
  /** Dipanggil sekali di app.vue. */
  function start() {
    const route = useRoute()
    onMounted(() => {
      apply()
      const media = window.matchMedia('(prefers-color-scheme: dark)')
      media.addEventListener('change', apply)
      onUnmounted(() => media.removeEventListener('change', apply))
    })
    watch(() => route.path, apply)
  }
  return { mode, isDark, set, start }
}
