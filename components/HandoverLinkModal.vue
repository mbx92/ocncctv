<script setup>
import { ChevronRightIcon } from '@heroicons/vue/24/outline'
import { whatsappUrl } from '~/utils/whatsapp.js'

// Tautan dan kode hanya tampil sekali; di server yang tersimpan cuma hash-nya.
const props = defineProps({
  token: { type: String, required: true },
  code: { type: String, required: true },
  handover: { type: Object, required: true },
  projectName: { type: String, default: '' }
})
defineEmits(['close'])
const url = computed(() => `${useRequestURL().origin}/a/${props.token}`)
const shownCode = computed(() => props.code.replace(/(\d{3})(\d{3})/, '$1 $2'))
const days = computed(() => Math.max(1, Math.round((new Date(props.handover.linkExpiresAt) - Date.now()) / 86400000)))
const linkMessage = computed(() => `Halo ${props.handover.recipientName}, ini akses perangkat untuk ${props.projectName}:\n${url.value}\n\nKodenya saya kirim di pesan terpisah.`)
const codeMessage = computed(() => `Kode untuk membuka tautan akses: ${shownCode.value}`)
</script>

<template>
  <AppModal title="Tautan siap dikirim" subtitle="Kirim tautan dan kodenya lewat dua pesan terpisah." @close="$emit('close')">
    <div class="space-y-3">
      <div>
        <span class="label">Tautan</span>
        <div class="input flex items-center justify-between gap-3"><span class="min-w-0 truncate">{{ url.replace(/^https?:\/\//, '') }}</span><button type="button" class="link-action shrink-0" @click="copyText(url, 'Tautan disalin')">Salin</button></div>
        <p class="mt-1 text-xs text-ink-500">Berlaku {{ days }} hari. Tautan sebelumnya tidak bisa dipakai lagi.</p>
      </div>
      <div>
        <span class="label">Kode</span>
        <div class="input flex items-center justify-between gap-3"><span class="text-base font-semibold">{{ shownCode }}</span><button type="button" class="link-action shrink-0" @click="copyText(code, 'Kode disalin')">Salin</button></div>
      </div>
      <div class="grid gap-2 sm:grid-cols-2">
        <a :href="whatsappUrl(handover.phone, linkMessage)" target="_blank" rel="noopener" class="btn-primary"><ChevronRightIcon />Kirim tautan</a>
        <a :href="whatsappUrl(handover.phone, codeMessage)" target="_blank" rel="noopener" class="btn-secondary"><ChevronRightIcon />Kirim kode</a>
      </div>
      <p class="text-xs text-ink-500">Keduanya tidak ditampilkan lagi setelah jendela ini ditutup. Kalau hilang, buat yang baru lewat Kirim ulang.</p>
      <div class="flex justify-end"><button type="button" class="btn-secondary" @click="$emit('close')">Selesai</button></div>
    </div>
  </AppModal>
</template>
