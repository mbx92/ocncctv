<script setup>
import { EyeIcon } from '@heroicons/vue/24/outline'
import { UNLOCK_REASONS } from '~/utils/deviceAccess.js'

const props = defineProps({ projectId: { type: [Number, String], required: true } })
const emit = defineEmits(['close', 'unlocked'])
const password = ref('')
const reason = ref(UNLOCK_REASONS[0])
const busy = ref(false)
const error = ref('')
async function submit() {
  busy.value = true
  error.value = ''
  try {
    const { until } = await $fetch('/api/device-access/unlock', { method: 'POST', body: { productId: Number(props.projectId), password: password.value, reason: reason.value } })
    emit('unlocked', until)
  } catch (e) {
    error.value = e.data?.statusMessage || 'Belum bisa dibuka. Coba lagi.'
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <AppModal title="Buka password" subtitle="Password perangkat bisa dilihat dan dikirim selama 10 menit." @close="$emit('close')">
    <form class="space-y-3" @submit.prevent="submit">
      <div><label class="label" for="unlock-pass">Password akun OCN Anda</label><input id="unlock-pass" v-model="password" type="password" class="input" required autocomplete="current-password" /></div>
      <div><label class="label">Alasan</label><AppSelect v-model="reason" :options="UNLOCK_REASONS.map((r) => ({ value: r, label: r }))" /></div>
      <p class="text-xs text-ink-500">Nama Anda, waktu, dan alasannya masuk ke riwayat proyek.</p>
      <p v-if="error" class="note-box bg-red-100 text-red-600" role="alert">{{ error }}</p>
      <div class="flex justify-end gap-2 pt-1">
        <button type="button" class="btn-secondary" @click="$emit('close')">Batal</button>
        <button type="submit" class="btn-primary" :disabled="busy"><EyeIcon />{{ busy ? 'Memeriksa…' : 'Buka' }}</button>
      </div>
    </form>
  </AppModal>
</template>
