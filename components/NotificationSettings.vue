<script setup>
import { BellIcon } from '@heroicons/vue/24/outline'
const {
  supported,
  checked,
  blocked,
  active,
  busy,
  lastError,
  items,
  enable,
  disable,
  testNotification,
  syncPermission,
  refreshItems
} = useReminders()

const isIos = ref(false)
const isStandalone = ref(false)
const testing = ref(false)

onMounted(() => {
  const ua = navigator.userAgent || ''
  isIos.value = /iphone|ipad|ipod/i.test(ua)
  isStandalone.value =
    window.matchMedia('(display-mode: standalone)').matches || window.navigator.standalone === true
  syncPermission()
  refreshItems().catch(() => [])
})

const toast = useToast()

async function onToggle() {
  if (busy.value) return
  if (active.value) await disable()
  else await enable()
}

async function onTest() {
  testing.value = true
  try {
    const result = await testNotification()
    if (!result?.ok) return
    if (result.via === 'push') {
      toast.success('Notifikasi uji dikirim ke HP. Bisa muncul meski aplikasi tertutup.')
    } else {
      toast.info('Notifikasi uji ditampilkan di perangkat ini. Di production harusnya lewat push, bukan ini.')
    }
  } finally {
    testing.value = false
  }
}

const toggleDisabled = computed(() => busy.value || !supported.value || blocked.value)
const hint = computed(() => {
  if (!checked.value) return 'Memeriksa izin…'
  if (blocked.value) return 'Izin ditolak. Buka pengaturan situs di browser untuk mengizinkannya.'
  if (!supported.value) return 'Browser ini tidak mendukung notifikasi'
  if (!active.value) return 'Belum aktif di perangkat ini'
  return items.value.length ? `Aktif, ${items.value.length} pengingat hari ini` : 'Aktif di perangkat ini'
})
</script>

<template>
  <section class="set-card">
    <h2 class="panel-title">Notifikasi</h2>
    <AppSwitch :model-value="active" :disabled="toggleDisabled" label="Pengingat di perangkat ini" :hint="hint" @update:model-value="onToggle" />
    <p class="text-xs text-ink-500">Dikirim sekitar pukul 07.00 WIB untuk jadwal dan tagihan, dan saat jadwal baru disimpan. Tetap masuk walau aplikasi tertutup.</p>
    <p v-if="isIos && !isStandalone" class="note-box bg-accent-100 text-accent-700">Di iPhone, pasang OCN dulu: buka di Safari, Bagikan, Tambah ke Layar Utama. Lalu aktifkan dari ikon itu.</p>
    <p v-if="lastError" class="text-sm text-red-600">{{ lastError }}</p>
    <button type="button" class="btn-secondary w-full" :disabled="busy || testing || !active" @click="onTest"><BellIcon />{{ testing || busy ? 'Mengirim…' : 'Uji notifikasi' }}</button>
  </section>
</template>
