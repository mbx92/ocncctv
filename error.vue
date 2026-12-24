<script setup>
import { ArrowPathIcon, HomeIcon } from '@heroicons/vue/24/outline'

const props = defineProps({ error: { type: Object, default: () => ({}) } })
const missing = computed(() => props.error?.statusCode === 404)
const denied = computed(() => [401, 403].includes(props.error?.statusCode))
const isPublic = isPublicPath(useRequestURL().pathname)
useHead({ title: () => (missing.value ? 'Halaman tidak ditemukan' : 'Gagal memuat halaman') })
useTheme().start()

const view = computed(() => {
  if (missing.value) return { title: 'Halaman tidak ditemukan', text: isPublic ? 'Tautan ini salah atau sudah tidak berlaku. Minta tautan baru ke pengirimnya.' : 'Data ini mungkin sudah dihapus, atau alamatnya salah.' }
  if (denied.value) return { title: 'Tidak bisa dibuka', text: 'Akun Anda tidak punya akses ke halaman ini.' }
  return { title: 'Gagal memuat halaman', text: 'Server tidak menjawab. Data Anda tetap aman, coba lagi sebentar.' }
})
const reload = () => window.location.reload()
</script>

<template>
  <main class="grid min-h-[100dvh] place-items-center bg-canvas p-6 text-center text-ink-900">
    <div class="w-full max-w-sm">
      <OcnMark class="mx-auto h-16 w-16 text-ink-300" />
      <h1 class="page-title mt-6">{{ view.title }}</h1>
      <p class="mt-2 text-sm text-ink-500 text-balance">{{ view.text }}</p>
      <div class="mt-6 flex justify-center gap-2">
        <button v-if="!missing && !denied" type="button" class="btn-primary" @click="reload"><ArrowPathIcon />Coba lagi</button>
        <button v-if="!isPublic" type="button" :class="missing || denied ? 'btn-primary' : 'btn-secondary'" @click="clearError({ redirect: '/' })"><HomeIcon />Ke beranda</button>
      </div>
    </div>
  </main>
</template>
