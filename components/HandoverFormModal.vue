<script setup>
import { ChevronRightIcon } from '@heroicons/vue/24/outline'

const props = defineProps({
  accesses: { type: Array, required: true },
  subtitle: { type: String, default: '' },
  last: { type: Object, default: null },
  saving: { type: Boolean, default: false },
  error: { type: String, default: '' }
})
const emit = defineEmits(['close', 'link', 'onsite'])
const due = computed(() => props.accesses.filter((a) => a.handover))
const form = reactive({
  recipientName: props.last?.recipientName || '', recipientRole: props.last?.recipientRole || '', recipientPhone: props.last?.phone || '',
  accessIds: due.value.map((a) => a.id), keepCopy: props.last ? props.last.keepCopy : true
})
const noPassword = computed(() => due.value.filter((a) => form.accessIds.includes(a.id) && !a.hasPassword && a.passwordClearedAt))
const local = ref('')
function send(kind) {
  local.value = form.accessIds.length ? '' : 'Pilih paling sedikit satu akses.'
  if (!local.value) emit(kind, { ...form })
}
</script>

<template>
  <AppModal title="Serahkan ke pelanggan" :subtitle="subtitle" size="md" @close="$emit('close')">
    <form class="space-y-3" @submit.prevent="send('link')">
      <div class="grid gap-3 sm:grid-cols-2">
        <div><label class="label" for="ho-name">Nama penerima</label><input id="ho-name" v-model="form.recipientName" class="input" required maxlength="120" /></div>
        <div><label class="label" for="ho-role">Jabatan</label><input id="ho-role" v-model="form.recipientRole" class="input" maxlength="120" placeholder="Opsional" /></div>
      </div>
      <div><label class="label" for="ho-phone">Nomor WhatsApp</label><input id="ho-phone" v-model="form.recipientPhone" type="tel" class="input" maxlength="40" placeholder="0812 0000 0000" /></div>
      <fieldset class="rounded-panel bg-ink-50 p-4">
        <legend class="contents"><span class="text-sm font-medium">Yang diserahkan</span></legend>
        <label v-for="a in due" :key="a.id" class="mt-2.5 flex cursor-pointer items-center gap-3 text-sm"><input v-model="form.accessIds" type="checkbox" class="check" :value="a.id" /><span class="min-w-0 break-words">{{ a.name }}</span></label>
      </fieldset>
      <p v-if="noPassword.length" class="note-box bg-amber-100 text-amber-800">Password {{ noPassword.map((a) => a.name).join(', ') }} tidak disimpan OCN. Isi password barunya dulu kalau pelanggan perlu menerimanya.</p>
      <AppSwitch v-model="form.keepCopy" label="OCN menyimpan salinan untuk perawatan" hint="Kalau dimatikan, password dihapus dari OCN setelah diterima. Pelanggan masih bisa membacanya paling lama 24 jam, lalu tidak bisa dikirim ulang." />
      <p v-if="local || error" class="note-box bg-red-100 text-red-600" role="alert">{{ local || error }}</p>
      <div class="flex flex-col-reverse gap-2 pt-1 sm:flex-row sm:justify-end">
        <button type="button" class="btn-secondary" :disabled="saving" @click="send('onsite')">Tanda tangan di sini</button>
        <button type="submit" class="btn-primary" :disabled="saving"><ChevronRightIcon />{{ saving ? 'Membuat…' : 'Buat tautan' }}</button>
      </div>
    </form>
  </AppModal>
</template>
