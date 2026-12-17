<script setup>
import { BanknotesIcon, ShareIcon, ArrowTopRightOnSquareIcon, XMarkIcon, ArrowUturnLeftIcon, DocumentTextIcon } from '@heroicons/vue/24/outline'
import { SUB_INVOICE_STATUSES } from '~/utils/subscriptions.js'

// Tagihan langganan (gabungan per klien per jatuh tempo).
const emit = defineEmits(['changed'])
const status = ref('unpaid')
const { data: invoices, refresh } = await useFetch('/api/subscription-invoices', { query: { status }, default: () => [] })
defineExpose({ refresh })

const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const { busy: shareBusy, share } = useSystemShare()
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd } = usePagination(invoices)

const payForm = ref(null)
const saving = ref(false)
function openPay(inv) {
  payForm.value = { invoice: inv, date: new Date().toISOString().slice(0, 10), method: 'transfer' }
}
async function savePay() {
  saving.value = true
  try {
    const { invoice, ...body } = payForm.value
    const r = await $fetch(`/api/subscription-invoices/${invoice.id}/pay`, { method: 'POST', body })
    payForm.value = null
    useToast().success(`Lunas · kwitansi ${r.receiptNumber}`)
    await refresh()
    emit('changed')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal mencatat pembayaran')
  } finally {
    saving.value = false
  }
}
async function post(inv, path, message, done) {
  if (!(await useConfirm().confirm(message))) return
  try {
    await $fetch(`/api/subscription-invoices/${inv.id}/${path}`, { method: 'POST' })
    useToast().success(done)
    await refresh()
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
</script>

<template>
  <div class="space-y-3">
    <div class="flex flex-wrap gap-2">
      <button
        v-for="opt in [{ value: 'unpaid', label: 'Belum dibayar' }, { value: 'paid', label: 'Lunas' }, { value: 'void', label: 'Batal' }, { value: 'all', label: 'Semua' }]"
        :key="opt.value"
        type="button"
        class="px-3 py-1 rounded-full text-xs font-medium border"
        :class="status === opt.value ? 'bg-ink-900 text-white border-ink-900' : 'bg-white text-ink-600 border-ink-200 hover:border-ink-400'"
        @click="status = opt.value; page = 1"
      >
        {{ opt.label }}
      </button>
    </div>

    <div class="panel">
      <div class="overflow-x-auto">
        <table class="table-std">
          <thead>
            <tr>
              <th>Invoice</th>
              <th>Klien & layanan</th>
              <th>Jatuh tempo</th>
              <th class="text-right">Total</th>
              <th>Status</th>
              <th class="text-right">Aksi</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="inv in paged" :key="inv.id">
              <td>
                <div class="font-mono text-xs">{{ inv.number }}</div>
                <div class="text-xs text-ink-500">terbit {{ formatDate(inv.issueDate) }}</div>
              </td>
              <td>
                <div class="font-medium">{{ inv.customerName }}</div>
                <div class="text-xs text-ink-500">
                  <template v-for="(s, i) in inv.subscriptions" :key="s.id">
                    <span v-if="i">, </span>
                    <NuxtLink v-if="s.id" :to="`/subscriptions/${s.id}`" class="hover:underline">{{ s.name }}</NuxtLink>
                    <span v-else>{{ s.name }}</span>
                  </template>
                  <span v-if="inv.periodStart"> · {{ formatDate(inv.periodStart) }} – {{ formatDate(inv.periodEnd) }}</span>
                </div>
              </td>
              <td class="text-sm" :class="inv.overdue ? 'text-red-600 font-medium' : ''">{{ formatDate(inv.dueDate) }}</td>
              <td class="num">{{ formatIDR(inv.total) }}</td>
              <td>
                <span class="badge" :class="inv.overdue ? 'bg-red-50 text-red-700' : SUB_INVOICE_STATUSES[inv.status].badge">
                  {{ inv.overdue ? 'Lewat jatuh tempo' : SUB_INVOICE_STATUSES[inv.status].label }}
                </span>
                <div v-if="inv.receiptNumber && inv.status === 'paid'" class="text-xs text-ink-500 font-mono mt-0.5">{{ inv.receiptNumber }}</div>
              </td>
              <td>
                <div class="btn-actions justify-end">
                  <template v-if="inv.status !== 'void'">
                    <button type="button" class="btn-action" title="Buka invoice" :disabled="shareBusy" @click="shareDoc(inv, 'invoice', 'open')"><ArrowTopRightOnSquareIcon class="w-4 h-4" /></button>
                    <button type="button" class="btn-action" title="Bagikan invoice" :disabled="shareBusy" @click="shareDoc(inv, 'invoice', 'share')"><ShareIcon class="w-4 h-4" /></button>
                  </template>
                  <template v-if="inv.status === 'paid'">
                    <button type="button" class="btn-action" title="Kwitansi" :disabled="shareBusy" @click="shareDoc(inv, 'receipt', 'open')"><DocumentTextIcon class="w-4 h-4" /></button>
                    <button v-if="isAdmin" type="button" class="btn-action-danger" title="Batalkan pembayaran" @click="post(inv, 'unpay', `Batalkan pembayaran ${inv.number}? Nomor kwitansi tetap dicadangkan.`, 'Pembayaran dibatalkan')"><ArrowUturnLeftIcon class="w-4 h-4" /></button>
                  </template>
                  <template v-if="inv.status === 'unpaid'">
                    <button type="button" class="btn-action" title="Catat bayar" @click="openPay(inv)"><BanknotesIcon class="w-4 h-4" /></button>
                    <button type="button" class="btn-action-danger" title="Batalkan invoice" @click="post(inv, 'void', `Batalkan invoice ${inv.number}? Periodenya tidak akan ditagih ulang otomatis.`, 'Invoice dibatalkan')"><XMarkIcon class="w-4 h-4" /></button>
                  </template>
                </div>
              </td>
            </tr>
            <tr v-if="!total">
              <td colspan="6" class="text-center text-ink-500 py-6">Tidak ada tagihan.</td>
            </tr>
          </tbody>
        </table>
      </div>
      <AppPagination
        v-model:page="page"
        v-model:page-size="pageSize"
        :total="total"
        :total-pages="totalPages"
        :range-start="rangeStart"
        :range-end="rangeEnd"
      />
    </div>

    <AppModal v-if="payForm" title="Catat pembayaran" @close="payForm = null">
      <form class="space-y-3" @submit.prevent="savePay">
        <p class="text-sm text-ink-600">{{ payForm.invoice.number }} · {{ payForm.invoice.customerName }} · <b class="num">{{ formatIDR(payForm.invoice.total) }}</b></p>
        <div class="grid grid-cols-2 gap-3">
          <div><label class="label">Tanggal bayar</label><DateInput v-model="payForm.date" /></div>
          <div>
            <label class="label">Metode</label>
            <select v-model="payForm.method" class="input">
              <option value="transfer">Transfer</option>
              <option value="cash">Tunai</option>
              <option value="other">Lainnya</option>
            </select>
          </div>
        </div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="payForm = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><BanknotesIcon class="w-4 h-4" />Lunas</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
