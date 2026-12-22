<script setup>
import { BanknotesIcon } from '@heroicons/vue/24/outline'
import { PAY_METHODS } from '~/utils/subscriptions.js'

// Catat pelunasan invoice langganan. invoice: { id, number, total, customerName }.
const props = defineProps({ invoice: { type: Object, required: true } })
const emit = defineEmits(['close', 'paid'])
const form = ref({ date: todayStr(), method: 'transfer' })
const saving = ref(false)

async function save() {
  saving.value = true
  try {
    const r = await $fetch(`/api/subscription-invoices/${props.invoice.id}/pay`, { method: 'POST', body: form.value })
    useToast().success(`Lunas · kwitansi ${r.receiptNumber}`)
    emit('paid', r)
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal mencatat pembayaran')
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <AppModal title="Catat pembayaran" @close="emit('close')">
    <form class="space-y-3" @submit.prevent="save">
      <p class="text-sm text-ink-600">{{ invoice.number }} · {{ invoice.customerName }} · <b class="num">{{ formatIDR(invoice.total) }}</b></p>
      <div class="grid grid-cols-2 gap-3">
        <div><label class="label">Tanggal bayar</label><DateInput v-model="form.date" /></div>
        <div>
          <label class="label">Metode</label>
          <AppSelect v-model="form.method" :options="PAY_METHODS" />
        </div>
      </div>
      <div class="flex justify-end gap-2">
        <button type="button" class="btn-secondary" @click="emit('close')">Batal</button>
        <button type="submit" class="btn-primary" :disabled="saving"><BanknotesIcon class="w-4 h-4" />Lunas</button>
      </div>
    </form>
  </AppModal>
</template>
