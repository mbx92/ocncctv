<script setup>
import { ShareIcon, ArrowTopRightOnSquareIcon } from '@heroicons/vue/24/outline'
import { SUB_INVOICE_STATUSES } from '~/utils/subscriptions.js'
import { daysBetween, relativeDay, shortDate } from '~/utils/dateText.js'

// Periode yang sudah ditagih di detail langganan. compact: daftar ringkas tanpa tabel dan halaman.
const props = defineProps({
  periods: { type: Array, required: true },
  today: { type: String, required: true },
  anchorDate: { type: String, required: true },
  busy: { type: Boolean, default: false },
  compact: { type: Boolean, default: false }
})
const emit = defineEmits(['open', 'share', 'receipt', 'pay'])
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd } = usePagination(computed(() => props.periods))
const rows = computed(() => (props.compact ? props.periods : paged.value))

const isLate = (p) => p.invoiceStatus === 'unpaid' && p.dueDate < props.today
const badge = (p) => ({ ...SUB_INVOICE_STATUSES[p.invoiceStatus], ...(isLate(p) ? { badge: 'bg-red-100 text-red-700' } : {}) })
const period = (p) => `${shortDate(p.periodStart, props.today)} sampai ${shortDate(p.periodEnd, props.today)}`
function dueNote(p) {
  if (p.invoiceStatus === 'paid') return p.paidAt ? `dibayar ${shortDate(p.paidAt, props.today)}` : ''
  if (p.invoiceStatus === 'void') return ''
  return isLate(p) ? `telat ${daysBetween(p.dueDate, props.today)} hari` : relativeDay(p.dueDate, props.today)
}
const actions = (p) => (p.invoiceStatus === 'void' ? [] : [
  { label: 'Buka invoice', icon: ArrowTopRightOnSquareIcon, disabled: props.busy, onClick: () => emit('open', p) },
  { label: 'Bagikan invoice', icon: ShareIcon, disabled: props.busy, onClick: () => emit('share', p) }
])
</script>

<template>
  <p v-if="!total" :class="compact ? 'mt-2' : 'panel px-4 py-10 text-center'" class="text-sm text-ink-500">Belum ada invoice. Invoice pertama dibuat otomatis 7 hari sebelum {{ shortDate(anchorDate, today) }}.</p>
  <div v-else :class="compact ? '' : 'panel overflow-hidden'">
    <div v-if="!compact" class="hidden md:block overflow-x-auto">
      <table class="table-std table-roomy">
        <thead>
          <tr><th>Nomor</th><th>Periode</th><th>Jatuh tempo</th><th>Status</th><th class="text-right">Jumlah</th><th><span class="sr-only">Aksi</span></th></tr>
        </thead>
        <tbody>
          <tr v-for="p in rows" :key="`${p.periodIndex}-${p.invoiceId}`" class="hover:bg-ink-50/60">
            <td class="whitespace-nowrap font-medium">{{ p.invoiceNumber }}<p v-if="p.receiptNumber && p.invoiceStatus === 'paid'" class="text-xs font-normal text-ink-500">{{ p.receiptNumber }}</p></td>
            <td class="whitespace-nowrap">{{ period(p) }}</td>
            <td class="whitespace-nowrap">{{ shortDate(p.dueDate, today) }}<p v-if="dueNote(p)" class="text-xs" :class="isLate(p) ? 'text-red-600' : 'text-ink-500'">{{ dueNote(p) }}</p></td>
            <td><span class="badge whitespace-nowrap" :class="badge(p).badge">{{ badge(p).label }}</span></td>
            <td class="num font-medium">{{ formatIDR(p.amount) }}</td>
            <td class="!py-1.5">
              <div class="flex items-center justify-end gap-1">
                <button v-if="p.invoiceStatus === 'unpaid'" type="button" class="btn-secondary whitespace-nowrap" @click="emit('pay', p)">Catat bayar</button>
                <button v-else-if="p.invoiceStatus === 'paid'" type="button" class="btn-secondary" :disabled="busy" @click="emit('receipt', p)">Kwitansi</button>
                <RowMenu :items="actions(p)" :label="`Aksi ${p.invoiceNumber}`" />
              </div>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
    <ul class="divide-y divide-ink-200" :class="compact ? 'mt-1' : 'md:hidden px-4'">
      <li v-for="p in rows" :key="`${p.periodIndex}-${p.invoiceId}`" class="flex items-start gap-2" :class="compact ? 'py-3 last:pb-0' : 'py-3.5'">
        <div class="min-w-0 flex-1">
          <p class="text-sm font-semibold break-words">{{ p.invoiceNumber }}</p>
          <p class="text-xs text-ink-500">{{ period(p) }}</p>
          <p class="text-xs" :class="isLate(p) ? 'text-red-600' : 'text-ink-500'">{{ [`tempo ${shortDate(p.dueDate, today)}`, dueNote(p)].filter(Boolean).join(', ') }}</p>
          <template v-if="!compact">
            <button v-if="p.invoiceStatus === 'unpaid'" type="button" class="btn-secondary mt-2.5" @click="emit('pay', p)">Catat bayar</button>
            <button v-else-if="p.invoiceStatus === 'paid'" type="button" class="btn-secondary mt-2.5" :disabled="busy" @click="emit('receipt', p)">Kwitansi</button>
          </template>
        </div>
        <div class="shrink-0 text-right">
          <p class="text-sm font-semibold">{{ formatIDR(p.amount) }}</p>
          <span class="badge mt-1" :class="badge(p).badge">{{ badge(p).label }}</span>
        </div>
        <RowMenu class="-my-1.5 -mr-2" :items="actions(p)" :label="`Aksi ${p.invoiceNumber}`" />
      </li>
    </ul>
    <AppPagination v-if="!compact" v-model:page="page" v-model:page-size="pageSize" :total="total" :total-pages="totalPages" :range-start="rangeStart" :range-end="rangeEnd" />
  </div>
</template>
