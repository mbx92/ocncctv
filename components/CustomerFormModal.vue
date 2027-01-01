<script setup>
import { CheckIcon, XMarkIcon } from '@heroicons/vue/24/outline'
import { customerNameKey } from '~/utils/customers.js'

const props = defineProps({ customer: { type: Object, default: null } })
const emit = defineEmits(['close', 'saved'])

const c = props.customer
const form = ref({
  name: c?.name || '', contactName: c?.contactName || '', phone: c?.phone || '', address: c?.address || '',
  payerNames: [...(c?.payerNames || [])], notes: c?.notes || ''
})
const payer = ref('')
const payerInput = ref(null)
function addPayer() {
  const name = payer.value.trim().replace(/,$/, '').trim()
  payer.value = ''
  if (name && !form.value.payerNames.some((n) => customerNameKey(n) === customerNameKey(name))) form.value.payerNames.push(name)
}
function onKey(e) {
  if (e.key === ',' || (e.key === 'Enter' && payer.value.trim())) {
    e.preventDefault()
    addPayer()
  } else if (e.key === 'Backspace' && !payer.value) form.value.payerNames.pop()
}

const saving = ref(false)
const errorMsg = ref('')
async function save() {
  addPayer()
  saving.value = true
  errorMsg.value = ''
  try {
    const row = await $fetch(c ? `/api/customers/${c.id}` : '/api/customers', { method: c ? 'PUT' : 'POST', body: form.value })
    emit('saved', row)
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <AppModal :title="c ? 'Ubah data pelanggan' : 'Tambah pelanggan'" @close="emit('close')">
    <form class="space-y-4" @submit.prevent="save">
      <label class="block"><span class="label">Nama pelanggan atau usaha</span><input v-model="form.name" class="input" required maxlength="200" /></label>
      <label class="block"><span class="label">Nama kontak</span><input v-model="form.contactName" class="input" maxlength="200" placeholder="Opsional" /></label>
      <label class="block"><span class="label">Nomor WhatsApp</span><input v-model="form.phone" class="input" type="tel" maxlength="50" placeholder="Opsional" /></label>
      <label class="block"><span class="label">Alamat</span><input v-model="form.address" class="input" maxlength="500" placeholder="Opsional" /></label>
      <div>
        <label class="label" for="customer-payer">Nama pengirim transfer</label>
        <div class="flex min-h-10 flex-wrap items-center gap-1.5 rounded-panel border border-ink-200 bg-white p-1.5 focus-within:border-accent-500 focus-within:ring-2 focus-within:ring-accent-200" @click="payerInput?.focus()">
          <span v-for="(n, i) in form.payerNames" :key="n" class="inline-flex min-w-0 items-center gap-1 rounded-md bg-ink-200 py-0.5 pl-2 text-sm">
            <span class="min-w-0 break-words">{{ n }}</span>
            <button type="button" class="grid h-6 w-6 shrink-0 place-items-center rounded-md text-ink-600 hover:text-ink-900" :aria-label="`Hapus ${n}`" @click.stop="form.payerNames.splice(i, 1)"><XMarkIcon class="h-3.5 w-3.5" /></button>
          </span>
          <input id="customer-payer" ref="payerInput" v-model="payer" class="h-7 min-w-[8rem] flex-1 bg-transparent px-1.5 text-base outline-none sm:text-sm" maxlength="200" :placeholder="form.payerNames.length ? 'Tambah nama lain' : 'Ketik nama, lalu Enter'" @keydown="onKey" @blur="addPayer" />
        </div>
        <p class="mt-1 text-xs text-ink-500">Tulis seperti di mutasi bank. Boleh lebih dari satu, dan satu nama boleh dipakai dua pelanggan.</p>
      </div>
      <label class="block"><span class="label">Catatan</span><textarea v-model="form.notes" class="input" rows="2" placeholder="Opsional" /></label>
      <p v-if="errorMsg" class="note-box bg-red-100 text-red-600" role="alert">{{ errorMsg }}</p>
      <div class="flex justify-end gap-2">
        <button type="button" class="btn-secondary" @click="emit('close')">Batal</button>
        <button type="submit" class="btn-primary" :disabled="saving"><CheckIcon />{{ saving ? 'Menyimpan…' : 'Simpan' }}</button>
      </div>
    </form>
  </AppModal>
</template>
