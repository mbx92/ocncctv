<script setup>
import { BanknotesIcon, ShareIcon, ArrowTopRightOnSquareIcon, DocumentTextIcon } from '@heroicons/vue/24/outline'
import { SUB_INVOICE_STATUSES, diffDays } from '~/utils/subscriptions.js'

// Daftar periode yang sudah ditagih di detail langganan.
const props = defineProps({
  title: { type: String, required: true },
  periods: { type: Array, required: true },
  today: { type: String, required: true },
  anchorDate: { type: String, required: true },
  busy: { type: Boolean, default: false }
})
defineEmits(['open', 'share', 'receipt', 'pay'])

function status(p) {
  if (p.invoiceStatus === 'unpaid' && p.dueDate < props.today) return { label: `Terlambat ${diffDays(p.dueDate, props.today)} hr`, badge: 'bg-red-100 text-red-700' }
  const s = SUB_INVOICE_STATUSES[p.invoiceStatus]
  return p.invoiceStatus === 'paid' && p.paidAt ? { ...s, label: `Lunas ${formatDate(p.paidAt)}` } : s
}
</script>

<template>
  <div class="panel">
    <div class="panel-header"><span class="panel-title">{{ title }}</span><slot name="action" /></div>
    <div class="overflow-x-auto">
      <table class="table-std">
        <thead>
          <tr><th>Periode</th><th>No. invoice</th><th class="text-right">Nominal</th><th>Status</th><th class="text-right">Aksi</th></tr>
        </thead>
        <tbody>
          <tr v-for="p in periods" :key="`${p.periodIndex}-${p.invoiceId}`">
            <td class="text-sm"><span class="whitespace-nowrap">{{ formatDate(p.periodStart) }} –</span> <span class="whitespace-nowrap">{{ formatDate(p.periodEnd) }}</span></td>
            <td class="tabular-nums text-xs whitespace-nowrap">{{ p.invoiceNumber }}</td>
            <td class="num">{{ formatIDR(p.amount) }}</td>
            <td><span class="badge whitespace-nowrap" :class="status(p).badge">{{ status(p).label }}</span></td>
            <td>
              <div v-if="p.invoiceStatus !== 'void'" class="btn-actions !flex-nowrap justify-end">
                <button v-if="p.invoiceStatus === 'unpaid'" type="button" class="btn-action" title="Catat bayar" @click="$emit('pay', p)"><BanknotesIcon class="w-4 h-4" /></button>
                <button v-else type="button" class="btn-action" title="Kwitansi" :disabled="busy" @click="$emit('receipt', p)"><DocumentTextIcon class="w-4 h-4" /></button>
                <button type="button" class="btn-action" title="Buka invoice" :disabled="busy" @click="$emit('open', p)"><ArrowTopRightOnSquareIcon class="w-4 h-4" /></button>
                <button type="button" class="btn-action" title="Bagikan" :disabled="busy" @click="$emit('share', p)"><ShareIcon class="w-4 h-4" /></button>
              </div>
            </td>
          </tr>
          <tr v-if="!periods.length">
            <td colspan="5" class="text-center text-ink-500 py-6">Belum ada invoice. Invoice pertama dibuat otomatis 7 hari sebelum {{ formatDate(anchorDate) }}.</td>
          </tr>
        </tbody>
      </table>
    </div>
    <div v-if="$slots.footer" class="px-4 py-2 text-xs text-ink-500 border-t border-ink-100"><slot name="footer" /></div>
  </div>
</template>
