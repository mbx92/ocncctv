<script setup>
const STORAGE_KEY = 'ocn-pwa-prompt-dismissed'
const { $pwa } = useNuxtApp()
const { isIos, isStandalone, isPhone } = useDeviceApp()
const authUser = useState('authUser')
const route = useRoute()

const dismissed = ref(true)
const ready = ref(false)
const later = ref(false)
const host = ref('')

// Pelanggan yang membuka tautan tidak perlu ditawari memasang aplikasi.
const canInstall = computed(() => Boolean($pwa?.showInstallPrompt))
const visible = computed(() => ready.value && Boolean(authUser.value) && route.path !== '/login' && !isPublicPath(route.path) && !dismissed.value && !isStandalone.value && (canInstall.value || isIos.value))
const needRefresh = computed(() => Boolean($pwa?.needRefresh) && !later.value && !isPublicPath(route.path))
// Dialog izin notifikasi menunggu sampai yang ini selesai.
const installOpen = useState('pwaInstallOpen', () => false)
watchEffect(() => { installOpen.value = visible.value })

const IOS_STEPS = [
  ['Ketuk tombol Bagikan', 'Di bilah bawah Safari'],
  ['Pilih Tambah ke Layar Utama', 'Geser daftar ke bawah kalau belum terlihat'],
  ['Buka OCN dari ikonnya', 'Notifikasi hanya jalan dari sini']
]

function dismiss() {
  dismissed.value = true
  localStorage.setItem(STORAGE_KEY, '1')
  $pwa?.cancelInstall?.()
}
async function install() {
  await $pwa?.install?.()
  dismiss()
}
onMounted(() => {
  host.value = window.location.host
  dismissed.value = localStorage.getItem(STORAGE_KEY) === '1'
  ready.value = true
})
</script>

<template>
  <div class="contents">
    <div v-if="needRefresh" class="app-float panel-dark z-[91] flex items-center gap-3 p-4 shadow-lg" role="status">
      <div class="min-w-0 flex-1">
        <p class="text-sm font-semibold">Versi baru OCN siap</p>
        <p class="text-xs text-ink-300">Simpan pekerjaan dulu, lalu muat ulang</p>
      </div>
      <button type="button" class="btn-night max-sm:hidden" @click="later = true">Nanti</button>
      <button type="button" class="btn-primary" @click="$pwa?.updateServiceWorker?.(true)">Muat ulang</button>
    </div>

    <AskSheet
      v-if="visible"
      :title="canInstall ? (isPhone ? 'Pasang OCN di HP ini' : 'Pasang OCN di komputer ini') : isPhone ? 'Pasang OCN di iPhone' : 'Pasang OCN di iPad'"
      :text="canInstall ? (isPhone ? 'Buka langsung dari layar utama dan terima pengingat jadwal.' : 'Jalan di jendela sendiri dan terbuka lebih cepat.') : 'Dari Safari, tiga langkah.'"
      @close="dismiss"
    >
      <div v-if="canInstall" class="flex items-center gap-4">
        <img src="/pwa-192x192.png" alt="" class="h-16 w-16 rounded-2xl" />
        <p class="min-w-0"><span class="block font-semibold">OCN</span><span class="block truncate text-sm text-ink-500">{{ host }}</span></p>
      </div>
      <ol v-else class="space-y-4">
        <li v-for="([title, note], i) in IOS_STEPS" :key="title" class="flex items-center gap-3">
          <span class="grid h-9 w-9 shrink-0 place-items-center rounded-full bg-accent-100 text-sm font-semibold text-accent-700">{{ i + 1 }}</span>
          <p><span class="block text-sm font-semibold">{{ title }}</span><span class="block text-xs text-ink-500">{{ note }}</span></p>
        </li>
      </ol>
      <template #actions>
        <template v-if="canInstall">
          <button type="button" class="btn-secondary" @click="dismiss">Nanti</button>
          <button type="button" class="btn-primary" @click="install">Pasang</button>
        </template>
        <button v-else type="button" class="btn-primary" @click="dismiss">Mengerti</button>
      </template>
    </AskSheet>
  </div>
</template>
