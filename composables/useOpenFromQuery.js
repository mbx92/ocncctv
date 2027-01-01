// Buka form tambah saat halaman dituju lewat tombol "Buat baru" (?baru=1),
// boleh dengan proyek/teknisi yang sudah dipilih (&proyek=1&teknisi=2&pelanggan=3),
// lalu bersihkan alamatnya supaya form tidak terbuka lagi ketika dimuat ulang.
export function useOpenFromQuery(open) {
  const route = useRoute()
  const router = useRouter()
  onMounted(async () => {
    if (route.query.baru == null) return
    const { baru, proyek, teknisi, pelanggan, ...query } = route.query
    await router.replace({ query })
    open({ projectId: Number(proyek) || null, technicianId: Number(teknisi) || null, customerId: Number(pelanggan) || null })
  })
}
