<script setup>
import { BellIcon } from '@heroicons/vue/24/outline'

const SESSION_KEY = 'ocn-notif-modal-dismissed'
const ready = ref(false)
const dismissed = ref(false)
const {
  supported,
  granted,
  blocked,
  secure,
  busy,
  lastError,
  enable,
  subscribePush,
  syncPermission,
  refreshItems,
  wanted
} = useReminders()

const authUser = useState('authUser')
const route = useRoute()
const { isIos, isStandalone } = useDeviceApp()
const installOpen = useState('pwaInstallOpen', () => false)

const canAsk = computed(() => supported.value && secure.value && !blocked.value)

// Yang menghalangi izin; kosong = bisa langsung diminta.
const obstacle = computed(() => {
  if (!secure.value) return 'Browser hanya memberi izin lewat HTTPS. Buka OCN dari alamat resminya.'
  if (isIos.value && !isStandalone.value) return 'Di iPhone, pasang OCN ke Layar Utama dulu, lalu buka dari ikonnya.'
  if (!supported.value) return 'Browser ini tidak mendukung notifikasi.'
  if (blocked.value) return 'Notifikasi diblokir. Buka pengaturan situs di browser, izinkan notifikasi untuk OCN, lalu kembali ke sini.'
  return ''
})
const showPrompt = computed(() => {
  if (!ready.value || !authUser.value || installOpen.value || route.path === '/login' || isPublicPath(route.path) || granted.value || dismissed.value) return false
  if (authUser.value.role === 'technician') return false
  if (import.meta.client && localStorage.getItem('ocn-notifications-enabled') === '0') return false
  return true
})

function dismiss() {
  dismissed.value = true
  if (import.meta.client) sessionStorage.setItem(SESSION_KEY, '1')
}

async function onEnable() {
  const ok = await enable()
  if (ok) dismiss()
}

let timer = null

async function tick() {
  if (!authUser.value) return
  if (authUser.value.role === 'technician') return
  syncPermission()
  if (!granted.value || !wanted.value) return
  try {
    await subscribePush({ confirm: sessionStorage.getItem('ocn-push-confirmed') !== '1' })
    sessionStorage.setItem('ocn-push-confirmed', '1')
  } catch (e) {
    lastError.value = e?.data?.statusMessage || e?.message || 'Push latar belakang belum tersambung.'
  }
  await refreshItems().catch(() => [])
}

function readDismissed() {
  dismissed.value = sessionStorage.getItem(SESSION_KEY) === '1'
}

onMounted(async () => {
  syncPermission()
  readDismissed()
  ready.value = true
  if (authUser.value) {
    await refreshItems().catch(() => [])
    if (granted.value) await tick()
  }
  timer = setInterval(tick, 15 * 60 * 1000)
  document.addEventListener('visibilitychange', onVisible)
})

watch(authUser, (user) => {
  if (!user) return
  syncPermission()
  if (!granted.value) dismissed.value = sessionStorage.getItem(SESSION_KEY) === '1'
})

function onVisible() {
  if (document.visibilityState === 'visible') tick()
}

onUnmounted(() => {
  if (timer) clearInterval(timer)
  document.removeEventListener('visibilitychange', onVisible)
})
</script>

<template>
  <AskSheet v-if="showPrompt" title="Dapat pengingat di perangkat ini?" text="Jadwal hari ini, invoice jatuh tempo, dan langganan yang telat, sekitar pukul 07.00 WIB." @close="dismiss">
    <p v-if="obstacle" class="note-box bg-amber-100 text-amber-700">{{ obstacle }}</p>
    <p v-if="lastError" class="note-box bg-red-100 text-red-600" role="alert">{{ lastError }}</p>
    <template #actions>
      <button type="button" class="btn-secondary" @click="dismiss">Nanti</button>
      <button type="button" class="btn-primary" :disabled="busy || !canAsk" @click="onEnable"><BellIcon />{{ busy ? 'Menunggu izin…' : 'Izinkan notifikasi' }}</button>
    </template>
  </AskSheet>
</template>
