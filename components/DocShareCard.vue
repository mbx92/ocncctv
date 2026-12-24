<script setup>
import { ShareIcon } from '@heroicons/vue/24/outline'
import { whatsappUrl } from '~/utils/whatsapp.js'

// Kartu "Bagikan ke pelanggan": membuat tautan publik, lalu salin atau kirim lewat WhatsApp.
const props = defineProps({
  endpoint: { type: String, required: true },
  title: { type: String, required: true },
  business: { type: String, default: 'OCN' },
  // '?tampilan=resmi' atau ''
  suffix: { type: String, default: '' }
})
const busy = ref(false)
const share = ref(null)
const url = computed(() => (share.value ? `${window.location.origin}${share.value.path}${props.suffix}` : ''))
const wa = computed(() => whatsappUrl('', `${props.title} dari ${props.business}: ${url.value}`))
const until = computed(() => new Date(share.value.expiresAt).toLocaleString('id-ID', { dateStyle: 'long', timeStyle: 'short' }))

async function create() {
  busy.value = true
  try {
    share.value = await $fetch(props.endpoint, { method: 'POST' })
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Tautan gagal dibuat. Coba lagi.')
  } finally {
    busy.value = false
  }
}
async function copy() {
  try {
    await navigator.clipboard.writeText(url.value)
    useToast().success('Tautan disalin')
  } catch {
    useToast().error('Tautan tidak bisa disalin otomatis. Tekan lama pada tautannya.')
  }
}
</script>

<template>
  <section class="panel p-5 space-y-3">
    <h2 class="panel-title">Bagikan ke pelanggan</h2>
    <template v-if="share">
      <label class="block"><span class="label">Tautan publik</span><input :value="url" readonly class="input" @focus="$event.target.select()" /></label>
      <div class="grid grid-cols-2 gap-2"><button type="button" class="btn-primary" @click="copy">Salin tautan</button><a :href="wa" target="_blank" rel="noopener" class="btn-secondary">WhatsApp</a></div>
      <p class="text-xs text-ink-500">Berlaku sampai {{ until }}</p>
    </template>
    <template v-else>
      <p class="text-sm text-ink-500">Pelanggan bisa membukanya tanpa masuk ke aplikasi.</p>
      <button type="button" class="btn-primary w-full" :disabled="busy" @click="create"><ShareIcon />{{ busy ? 'Membuat…' : 'Buat tautan' }}</button>
    </template>
  </section>
</template>
