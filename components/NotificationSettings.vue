<script setup>
import { ArrowPathIcon, BellIcon } from '@heroicons/vue/24/outline'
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

const { isIos, isStandalone } = useDeviceApp()
const testing = ref(false)

onMounted(() => {
  syncPermission()
  refreshItems().catch(() => [])
})

const UNBLOCK_STEPS = [
  ['Buka pengaturan', 'Di HP: Aplikasi, OCN atau browser Anda. Di komputer: ikon di kiri alamat situs.'],
  ['Nyalakan Notifikasi', 'Untuk OCN'],
  ['Kembali ke sini', 'Lalu tekan Periksa lagi']
]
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
  if (blocked.value) return 'Diblokir di pengaturan perangkat'
  if (!supported.value) return 'Browser ini tidak mendukung notifikasi'
  if (!active.value) return 'Belum aktif di perangkat ini'
  return items.value.length ? `Aktif, ${items.value.length} pengingat hari ini` : 'Aktif di perangkat ini'
})
</script>

<template>
  <section class="set-card">
    <h2 class="panel-title">Notifikasi</h2>
    <AppSwitch :model-value="active" :disabled="toggleDisabled" label="Pengingat di perangkat ini" :hint="hint" @update:model-value="onToggle" />
    <template v-if="blocked">
      <p class="note-box bg-red-100 text-red-600">Notifikasi diblokir di perangkat ini, jadi pengingat tidak terkirim.</p>
      <ol class="divide-y divide-ink-200">
        <li v-for="[title, note] in UNBLOCK_STEPS" :key="title" class="py-2.5"><span class="block text-sm font-medium">{{ title }}</span><span class="block text-xs text-ink-500">{{ note }}</span></li>
      </ol>
      <button type="button" class="btn-primary w-full" @click="syncPermission"><ArrowPathIcon />Periksa lagi</button>
    </template>
    <p v-else class="text-xs text-ink-500">Dikirim sekitar pukul 07.00 WIB untuk jadwal dan tagihan, dan saat jadwal baru disimpan. Tetap masuk walau aplikasi tertutup.</p>
    <p v-if="isIos && !isStandalone" class="note-box bg-accent-100 text-accent-700">Di iPhone, pasang OCN dulu: buka di Safari, Bagikan, Tambah ke Layar Utama. Lalu aktifkan dari ikon itu.</p>
    <p v-if="lastError" class="text-sm text-red-600">{{ lastError }}</p>
    <button v-if="!blocked" type="button" class="btn-secondary w-full" :disabled="busy || testing || !active" @click="onTest"><BellIcon />{{ testing || busy ? 'Mengirim…' : 'Uji notifikasi' }}</button>
  </section>
</template>
