// Buka form tambah saat halaman dituju lewat tombol "Buat baru" (?baru=1),
// lalu bersihkan alamatnya supaya form tidak terbuka lagi ketika dimuat ulang.
export function useOpenFromQuery(open) {
  const route = useRoute()
  const router = useRouter()
  onMounted(async () => {
    if (route.query.baru == null) return
    const { baru, ...query } = route.query
    await router.replace({ query })
    open()
  })
}
