<script setup>
import { CheckIcon, PhotoIcon } from '@heroicons/vue/24/outline'
import { SALE_METHOD_OPTIONS, discountedTotal } from '~/utils/saleView.js'

// Catat pelunasan satu penjualan. Dipakai daftar Penjualan dan halaman invoice.
const props = defineProps({ sale: { type: Object, required: true } })
const emit = defineEmits(['close', 'saved'])

const s = props.sale
const form = ref({
  paymentMethod: s.paymentMethod === 'marketplace' ? 'other' : s.paymentMethod || 'cash',
  paidAt: (s.paymentStatus === 'paid' && String(s.paidAt || '').slice(0, 10)) || todayStr(),
  discountKind: s.discountKind === 'percent' ? 'percent' : 'amount',
  discountAmount: s.discountAmount || 0,
  discountPercent: s.discountPercent || 0,
  paymentNotes: s.paymentNotes || ''
})
const errorMsg = ref('')
const saving = ref(false)
const gross = computed(() => (props.sale.salePricePerUnit || 0) * (props.sale.quantity || 0))
const totals = computed(() => discountedTotal(gross.value, form.value, props.sale.downPaymentAmount))
const subtitle = computed(() => [props.sale.invoiceNumber, props.sale.customerName].filter(Boolean).join(', '))

async function submit() {
  saving.value = true
  errorMsg.value = ''
  try {
    await $fetch(`/api/sales/${props.sale.id}/payment`, { method: 'PUT', body: { paymentStatus: 'paid', ...form.value } })
    useToast().success('Pembayaran dicatat.')
    emit('saved')
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal mencatat pembayaran'
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <AppModal :title="sale.paymentStatus === 'paid' ? 'Ubah pembayaran' : 'Catat pembayaran'" :subtitle="subtitle" @close="emit('close')">
    <form class="space-y-4" @submit.prevent="submit">
      <div class="flex items-center gap-3">
        <div class="grid h-12 w-12 shrink-0 place-items-center overflow-hidden rounded-panel bg-ink-100">
          <img v-if="sale.productId && sale.imageKey" :src="`/api/products/${sale.productId}/image`" alt="" class="h-full w-full object-cover" />
          <PhotoIcon v-else class="h-5 w-5 text-ink-400" />
        </div>
        <p class="min-w-0 flex-1 text-sm font-medium break-words">{{ sale.productName }}</p>
      </div>
      <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
        <div class="date-field">
          <label class="label">Tanggal bayar</label>
          <DateInput v-model="form.paidAt" required />
        </div>
        <div>
          <label class="label">Cara bayar</label>
          <AppSelect v-model="form.paymentMethod" :options="SALE_METHOD_OPTIONS" required aria-label="Cara bayar" />
        </div>
      </div>
      <DiscountInput :form="form" :gross="gross" @update="Object.assign(form, $event)" />
      <label class="block">
        <span class="label">Catatan pembayaran</span>
        <textarea v-model="form.paymentNotes" class="input min-h-[4rem]" rows="2" placeholder="Opsional"></textarea>
      </label>
      <dl class="sum-box">
        <div><dt>Nilai penjualan</dt><dd>{{ formatIDR(totals.gross) }}</dd></div>
        <div v-if="totals.discount"><dt>Diskon</dt><dd>- {{ formatIDR(totals.discount) }}</dd></div>
        <div v-if="totals.downPayment"><dt>Uang muka</dt><dd>- {{ formatIDR(totals.downPayment) }}</dd></div>
        <div class="sum-box__total"><dt>Diterima</dt><dd class="text-green-600">{{ formatIDR(totals.due) }}</dd></div>
      </dl>
      <p v-if="sale.paymentStatus !== 'paid'" class="note-box bg-green-100 text-green-700">Setelah disimpan, invoice ini lunas dan kwitansi pelunasan dibuat.</p>
      <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
      <div class="flex justify-end gap-2">
        <button type="button" class="btn-secondary" @click="emit('close')">Batal</button>
        <button type="submit" class="btn-primary flex-1 sm:flex-none" :disabled="saving"><CheckIcon />{{ saving ? 'Menyimpan…' : 'Simpan pembayaran' }}</button>
      </div>
    </form>
  </AppModal>
</template>
