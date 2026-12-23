<script setup>
import { ShareIcon, ArrowTopRightOnSquareIcon, XMarkIcon, ArrowUturnLeftIcon, DocumentTextIcon, MagnifyingGlassIcon } from '@heroicons/vue/24/outline'
import { SUB_INVOICE_STATUSES } from '~/utils/subscriptions.js'
import { daysBetween, relativeDay, shortDate } from '~/utils/dateText.js'

// Tagihan langganan (gabungan per klien per jatuh tempo). Slot: tab halaman.
const props = defineProps({
  invoices: { type: Array, required: true },
  today: { type: String, required: true }
})
const emit = defineEmits(['changed'])
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const { busy: shareBusy, share } = useSystemShare()

const FILTERS = [{ id: 'all', label: 'Semua' }, { id: 'unpaid', label: 'Belum dibayar' }, { id: 'paid', label: 'Lunas' }, { id: 'void', label: 'Batal' }]
const status = ref('all')
const count = (id) => (id === 'all' ? props.invoices.length : props.invoices.filter((i) => i.status === id).length)
const search = ref('')
// Yang belum dibayar di atas, mulai dari yang paling lama; sisanya terbaru dulu.
const filtered = computed(() => {
  const q = search.value.trim().toLowerCase()
  return props.invoices
    .filter((i) => (status.value === 'all' || i.status === status.value) && (!q || `${i.number} ${i.customerName} ${i.receiptNumber || ''} ${i.subscriptions.map((s) => s.name).join(' ')}`.toLowerCase().includes(q)))
    .sort((a, b) => (b.status === 'unpaid') - (a.status === 'unpaid') || (a.status === 'unpaid' ? a.dueDate.localeCompare(b.dueDate) : b.dueDate.localeCompare(a.dueDate)) || b.id - a.id)
})
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd } = usePagination(filtered)
watch([status, search], () => { page.value = 1 })

const badge = (i) => (i.overdue ? { label: 'Terlambat', badge: 'bg-red-100 text-red-700' } : SUB_INVOICE_STATUSES[i.status])
const period = (i) => (i.periodStart ? `${shortDate(i.periodStart, props.today)} sampai ${shortDate(i.periodEnd, props.today)}` : '')
function dueNote(i) {
  if (i.status === 'void') return 'dibatalkan'
  if (i.status === 'paid') return i.paidAt ? `dibayar ${shortDate(i.paidAt, props.today)}` : ''
  return i.overdue ? `telat ${daysBetween(i.dueDate, props.today)} hari` : relativeDay(i.dueDate, props.today)
}

const payForm = ref(null)
function onPaid() {
  payForm.value = null
  emit('changed')
}
async function post(inv, path, message, done) {
  const opts = { title: path === 'void' ? 'Batalkan invoice' : 'Batalkan pembayaran', confirmText: 'Ya, batalkan', variant: 'warning' }
  if (!(await useConfirm().confirm(message, opts))) return
  try {
    await $fetch(`/api/subscription-invoices/${inv.id}/${path}`, { method: 'POST' })
    useToast().success(done)
    emit('changed')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal')
  }
}
function shareDoc(inv, kind, mode) {
  return share(`/api/subscription-invoices/${inv.id}/share`, {
    body: { kind },
    mode,
    title: kind === 'receipt' ? `Kwitansi ${inv.receiptNumber}` : `Invoice ${inv.number}`
  })
}
function actions(inv) {
  if (inv.status === 'void') return []
  const busy = shareBusy.value
  return [
    { label: 'Buka invoice', icon: ArrowTopRightOnSquareIcon, disabled: busy, onClick: () => shareDoc(inv, 'invoice', 'open') },
    { label: 'Bagikan invoice', icon: ShareIcon, disabled: busy, onClick: () => shareDoc(inv, 'invoice', 'share') },
    inv.status === 'paid' && { label: 'Bagikan kwitansi', icon: DocumentTextIcon, disabled: busy, onClick: () => shareDoc(inv, 'receipt', 'share') },
    inv.status === 'paid' && isAdmin.value && { label: 'Batalkan pembayaran', icon: ArrowUturnLeftIcon, danger: true, onClick: () => post(inv, 'unpay', `Batalkan pembayaran ${inv.number}? Nomor kwitansi tetap dicadangkan.`, 'Pembayaran dibatalkan') },
    inv.status === 'unpaid' && { label: 'Batalkan invoice', icon: XMarkIcon, danger: true, onClick: () => post(inv, 'void', `Batalkan invoice ${inv.number}? Periodenya tidak akan ditagih ulang otomatis.`, 'Invoice dibatalkan') }
  ]
}
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex flex-col gap-2 lg:flex-row lg:items-center lg:justify-between">
      <div class="order-last lg:order-first min-w-0"><slot /></div>
      <div class="relative lg:w-56">
        <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-400 pointer-events-none" />
        <input v-model="search" class="input pl-9" type="search" enterkeyhint="search" autocomplete="off" placeholder="Klien atau nomor invoice" aria-label="Cari tagihan" />
      </div>
    </div>
    <div class="tab-bar" role="group" aria-label="Filter status tagihan">
      <button v-for="f in FILTERS" :key="f.id" type="button" class="tab" :class="status === f.id ? 'tab--active' : ''" :aria-pressed="status === f.id" @click="status = f.id">
        {{ f.label }}<span class="text-xs font-medium" :class="status === f.id ? 'text-accent-500' : 'text-ink-500'">{{ count(f.id) }}</span>
      </button>
    </div>

    <p v-if="!total" class="panel px-4 py-10 text-center text-sm text-ink-500">{{ invoices.length ? 'Tidak ada tagihan yang cocok.' : 'Belum ada tagihan.' }}</p>
    <div v-else class="panel overflow-hidden">
      <div class="hidden md:block overflow-x-auto">
        <table class="table-std table-roomy">
          <thead>
            <tr>
              <th>Invoice</th>
              <th>Klien dan layanan</th>
              <th>Jatuh tempo</th>
              <th>Status</th>
              <th class="text-right">Jumlah</th>
              <th><span class="sr-only">Aksi</span></th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="inv in paged" :key="inv.id" class="hover:bg-ink-50/60">
              <td class="whitespace-nowrap">{{ inv.number }}<p class="text-xs text-ink-500">terbit {{ shortDate(inv.issueDate, today) }}</p></td>
              <td>
                <p class="font-medium">{{ inv.customerName }}</p>
                <p class="text-xs text-ink-500">
                  <template v-for="s in inv.subscriptions" :key="s.id"><NuxtLink v-if="s.id" :to="`/subscriptions/${s.id}`" class="hover:text-accent-600">{{ s.name }}</NuxtLink><template v-else>{{ s.name }}</template>, </template>{{ period(inv) }}
                </p>
              </td>
              <td class="whitespace-nowrap">{{ shortDate(inv.dueDate, today) }}<p class="text-xs" :class="inv.overdue ? 'text-red-600' : 'text-ink-500'">{{ dueNote(inv) }}</p></td>
              <td><span class="badge whitespace-nowrap" :class="badge(inv).badge">{{ badge(inv).label }}</span><p v-if="inv.receiptNumber && inv.status === 'paid'" class="mt-0.5 text-xs text-ink-500 whitespace-nowrap">{{ inv.receiptNumber }}</p></td>
              <td class="num font-medium">{{ formatIDR(inv.total) }}</td>
              <td class="!py-1.5">
                <div class="flex items-center justify-end gap-1">
                  <button v-if="inv.status === 'unpaid'" type="button" class="btn-secondary whitespace-nowrap" @click="payForm = inv">Catat bayar</button>
                  <button v-else-if="inv.status === 'paid'" type="button" class="btn-secondary" :disabled="shareBusy" @click="shareDoc(inv, 'receipt', 'open')">Kwitansi</button>
                  <RowMenu :items="actions(inv)" :label="`Aksi ${inv.number}`" />
                </div>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <ul class="md:hidden divide-y divide-ink-200 px-4">
        <li v-for="inv in paged" :key="inv.id" class="py-3.5">
          <div class="flex items-start justify-between gap-3">
            <div class="min-w-0">
              <p class="text-sm font-semibold break-words">{{ inv.customerName }}</p>
              <p class="text-xs text-ink-500">{{ [inv.number, ...inv.subscriptions.map((s) => s.name), period(inv)].filter(Boolean).join(', ') }}</p>
              <p class="mt-1 text-xs" :class="inv.overdue ? 'text-red-600' : 'text-ink-600'">{{ [shortDate(inv.dueDate, today), dueNote(inv)].filter(Boolean).join(', ') }}</p>
            </div>
            <div class="shrink-0 text-right">
              <p class="text-sm font-semibold">{{ formatIDR(inv.total) }}</p>
              <span class="badge mt-1" :class="badge(inv).badge">{{ badge(inv).label }}</span>
            </div>
          </div>
          <div v-if="inv.status !== 'void'" class="mt-2.5 flex items-center justify-between">
            <button v-if="inv.status === 'unpaid'" type="button" class="btn-secondary" @click="payForm = inv">Catat bayar</button>
            <button v-else type="button" class="btn-secondary" :disabled="shareBusy" @click="shareDoc(inv, 'receipt', 'open')">Kwitansi</button>
            <RowMenu class="-mr-2" :items="actions(inv)" :label="`Aksi ${inv.number}`" />
          </div>
        </li>
      </ul>
      <AppPagination v-model:page="page" v-model:page-size="pageSize" :total="total" :total-pages="totalPages" :range-start="rangeStart" :range-end="rangeEnd" />
    </div>

    <SubscriptionPayModal v-if="payForm" :invoice="payForm" @close="payForm = null" @paid="onPaid" />
  </div>
</template>
