<script setup>
import { PlusIcon, DocumentTextIcon, BanknotesIcon, ShareIcon, ArrowTopRightOnSquareIcon, PencilSquareIcon, TrashIcon, ArrowUturnLeftIcon } from '@heroicons/vue/24/outline'
import { PAYMENT_STATUSES } from '~/utils/systemExecution.js'

// Termin & tagihan proyek: rencana → invoice → lunas (kwitansi).
const props = defineProps({ project: { type: Object, required: true } })
const emit = defineEmits(['changed'])

const exec = computed(() => props.project.execution)
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const { busy: shareBusy, share } = useSystemShare()
const today = () => new Date().toISOString().slice(0, 10)

function addDays(ymd, days) {
  const d = new Date(`${ymd}T00:00:00`)
  d.setDate(d.getDate() + days)
  return d.toISOString().slice(0, 10)
}

const action = ref(null) // { type: 'invoice'|'pay'|'edit'|'add', payment, form }
const saving = ref(false)

function openInvoice(p) {
  action.value = { type: 'invoice', payment: p, form: { date: today(), dueDate: p.dueDate || addDays(today(), 14) } }
}
function openPay(p) {
  action.value = { type: 'pay', payment: p, form: { date: today(), method: 'transfer' } }
}
function openEdit(p) {
  action.value = { type: 'edit', payment: p, form: { label: p.label, trigger: p.trigger || '', amount: p.amount, dueDate: p.dueDate || '', notes: p.notes || '' } }
}
function openAdd() {
  action.value = { type: 'add', payment: null, form: { label: '', trigger: '', amount: exec.value.summary.unscheduled || 0, dueDate: '' } }
}

// Aksi dari panel kanan / Ringkasan: ?aksi=pay-12 atau ?aksi=invoice-12.
const route = useRoute()
const router = useRouter()
watch(() => [route.query.aksi, exec.value?.payments], () => {
  if (!import.meta.client) return
  const m = /^(pay|invoice)-(\d+)$/.exec(String(route.query.aksi || ''))
  if (!m) return
  const payment = exec.value?.payments.find((p) => p.id === Number(m[2]))
  router.replace({ query: { ...route.query, aksi: undefined } })
  if (!payment) return
  if (m[1] === 'pay' && payment.status === 'invoiced') openPay(payment)
  else if (m[1] === 'invoice' && payment.status === 'planned') openInvoice(payment)
}, { immediate: true })

const TITLES = { invoice: 'Terbitkan invoice', pay: 'Catat pembayaran', edit: 'Ubah termin', add: 'Tambah termin' }

async function submit() {
  const { type, payment, form } = action.value
  saving.value = true
  try {
    if (type === 'invoice') await $fetch(`/api/system-payments/${payment.id}/invoice`, { method: 'POST', body: form })
    else if (type === 'pay') await $fetch(`/api/system-payments/${payment.id}/pay`, { method: 'POST', body: form })
    else if (type === 'edit') await $fetch(`/api/system-payments/${payment.id}`, { method: 'PUT', body: form })
    else await $fetch(`/api/system-projects/${props.project.id}/payments`, { method: 'POST', body: form })
    action.value = null
    emit('changed')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan')
  } finally {
    saving.value = false
  }
}

async function remove(p) {
  if (!(await useConfirm().confirm(`Hapus termin "${p.label}"?`))) return
  try {
    await $fetch(`/api/system-payments/${p.id}`, { method: 'DELETE' })
    emit('changed')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}

async function unpay(p) {
  if (!(await useConfirm().confirm(`Batalkan pembayaran "${p.label}"? Status kembali ke Ditagihkan; nomor kwitansi ${p.receiptNumber} dipakai lagi saat pembayaran dicatat ulang.`))) return
  try {
    await $fetch(`/api/system-payments/${p.id}/unpay`, { method: 'POST' })
    emit('changed')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal membatalkan')
  }
}

function isOverdue(p) {
  return p.status === 'invoiced' && p.dueDate && p.dueDate < today()
}

function shareDoc(p, kind, mode = 'share') {
  const title = kind === 'receipt' ? `Kwitansi ${p.receiptNumber}` : `Invoice ${p.invoiceNumber}`
  return share(`/api/system-payments/${p.id}/share`, { title, body: { kind }, mode })
}
</script>

<template>
  <div class="space-y-4">
    <div class="panel">
      <div class="panel-header">
        <span class="panel-title">Termin pembayaran</span>
        <button type="button" class="btn-secondary" @click="openAdd"><PlusIcon class="w-4 h-4" />Termin</button>
      </div>

      <!-- HP: kartu -->
      <div class="md:hidden divide-y divide-ink-100">
        <div v-for="(p, i) in exec.payments" :key="p.id" class="p-3 space-y-2" :class="p.status === 'invoiced' ? 'bg-accent-50/40' : ''">
          <div class="flex items-start justify-between gap-2">
            <div class="min-w-0">
              <div class="font-medium">{{ i + 1 }} · {{ p.label }}<span v-if="p.percent" class="ml-1 text-xs text-ink-400">{{ p.percent }}%</span></div>
              <div v-if="p.trigger" class="text-xs text-ink-500">{{ p.trigger }}</div>
            </div>
            <span class="font-mono text-sm tabular-nums font-semibold shrink-0">{{ formatIDR(p.amount) }}</span>
          </div>
          <div class="flex items-center gap-2 flex-wrap text-xs">
            <span class="badge" :class="isOverdue(p) ? 'bg-red-50 text-red-700' : PAYMENT_STATUSES[p.status]?.badge">{{ isOverdue(p) ? 'Lewat jatuh tempo' : PAYMENT_STATUSES[p.status]?.label }}</span>
            <span v-if="p.invoiceNumber" class="font-mono text-ink-500">{{ p.invoiceNumber }}</span>
            <span v-if="p.status === 'paid'" class="text-ink-500">dibayar {{ formatDate(p.paidAt) }}</span>
            <span v-else-if="p.dueDate" :class="isOverdue(p) ? 'text-red-600' : 'text-ink-500'">jatuh tempo {{ formatDate(p.dueDate) }}</span>
          </div>
          <div class="btn-actions">
            <template v-if="p.status === 'planned'">
              <button type="button" class="btn-action" @click="openInvoice(p)"><DocumentTextIcon class="w-3.5 h-3.5" />Tagihkan</button>
              <button type="button" class="btn-action" @click="openPay(p)"><BanknotesIcon class="w-3.5 h-3.5" />Bayar</button>
              <button type="button" class="btn-action" title="Ubah" @click="openEdit(p)"><PencilSquareIcon class="w-3.5 h-3.5" /></button>
              <button type="button" class="btn-action-danger" title="Hapus" @click="remove(p)"><TrashIcon class="w-3.5 h-3.5" /></button>
            </template>
            <template v-else-if="p.status === 'invoiced'">
              <button type="button" class="btn-action" :disabled="shareBusy" @click="shareDoc(p, 'invoice', 'open')"><ArrowTopRightOnSquareIcon class="w-3.5 h-3.5" />Invoice</button>
              <button type="button" class="btn-action" :disabled="shareBusy" title="Bagikan invoice" @click="shareDoc(p, 'invoice')"><ShareIcon class="w-3.5 h-3.5" /></button>
              <button type="button" class="btn-action" @click="openPay(p)"><BanknotesIcon class="w-3.5 h-3.5" />Bayar</button>
            </template>
            <template v-else>
              <button type="button" class="btn-action" :disabled="shareBusy" @click="shareDoc(p, 'receipt', 'open')"><ArrowTopRightOnSquareIcon class="w-3.5 h-3.5" />Kwitansi</button>
              <button type="button" class="btn-action" :disabled="shareBusy" title="Bagikan kwitansi" @click="shareDoc(p, 'receipt')"><ShareIcon class="w-3.5 h-3.5" /></button>
            </template>
          </div>
        </div>
      </div>

      <!-- Desktop: tabel -->
      <div class="hidden md:block overflow-x-auto">
        <table class="table-std">
          <thead>
            <tr>
              <th>Termin / pemicu</th>
              <th class="text-right">Nominal</th>
              <th>Jatuh tempo</th>
              <th>Status</th>
              <th>Dokumen &amp; aksi</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="(p, i) in exec.payments" :key="p.id" :class="p.status === 'invoiced' ? 'bg-accent-50/40' : ''">
              <td>
                <div class="font-medium">{{ i + 1 }} · {{ p.label }}<span v-if="p.percent" class="ml-1 text-ink-400 font-normal">{{ p.percent }}%</span></div>
                <div v-if="p.trigger" class="text-xs text-ink-500">{{ p.trigger }}</div>
              </td>
              <td class="num">{{ formatIDR(p.amount) }}</td>
              <td class="text-sm whitespace-nowrap">
                <span v-if="p.status === 'paid'" class="text-ink-500">dibayar {{ formatDate(p.paidAt) }}</span>
                <span v-else-if="p.dueDate" :class="isOverdue(p) ? 'text-red-600 font-medium' : ''">{{ formatDate(p.dueDate) }}</span>
                <span v-else class="text-ink-400">—</span>
              </td>
              <td>
                <span class="badge" :class="isOverdue(p) ? 'bg-red-50 text-red-700' : PAYMENT_STATUSES[p.status]?.badge">
                  {{ isOverdue(p) ? 'Lewat jatuh tempo' : PAYMENT_STATUSES[p.status]?.label }}
                </span>
              </td>
              <td class="text-xs whitespace-nowrap">
                <div v-if="p.invoiceNumber" class="flex items-center gap-1.5">
                  <span class="font-mono">{{ p.invoiceNumber }}</span>
                  <button type="button" class="text-accent-700 hover:underline" :disabled="shareBusy" @click="shareDoc(p, 'invoice', 'open')">Lihat</button>
                  <button type="button" class="text-ink-400 hover:text-ink-700" :disabled="shareBusy" title="Bagikan invoice" @click="shareDoc(p, 'invoice')"><ShareIcon class="w-3.5 h-3.5" /></button>
                </div>
                <div v-if="p.receiptNumber && p.status === 'paid'" class="flex items-center gap-1.5 mt-0.5">
                  <span class="font-mono text-ink-500">{{ p.receiptNumber }}</span>
                  <button type="button" class="text-accent-700 hover:underline" :disabled="shareBusy" @click="shareDoc(p, 'receipt', 'open')">Kwitansi</button>
                  <button type="button" class="text-ink-400 hover:text-ink-700" :disabled="shareBusy" title="Bagikan kwitansi" @click="shareDoc(p, 'receipt')"><ShareIcon class="w-3.5 h-3.5" /></button>
                  <button v-if="isAdmin" type="button" class="text-ink-400 hover:text-red-600" title="Batalkan pembayaran" @click="unpay(p)"><ArrowUturnLeftIcon class="w-3.5 h-3.5" /></button>
                </div>
                <div v-if="p.status !== 'paid'" class="flex items-center gap-2" :class="p.invoiceNumber ? 'mt-0.5' : ''">
                  <button v-if="p.status === 'planned'" type="button" class="text-accent-700 hover:underline font-medium" @click="openInvoice(p)">Tagihkan</button>
                  <button type="button" class="text-accent-700 hover:underline" :class="p.status === 'invoiced' ? 'font-medium' : ''" @click="openPay(p)">Catat bayar</button>
                  <button type="button" class="text-ink-400 hover:text-ink-700" title="Ubah termin" @click="openEdit(p)"><PencilSquareIcon class="w-3.5 h-3.5" /></button>
                  <button v-if="p.status === 'planned'" type="button" class="text-ink-400 hover:text-red-600" title="Hapus termin" @click="remove(p)"><TrashIcon class="w-3.5 h-3.5" /></button>
                </div>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <p v-if="!exec.payments.length" class="p-6 text-center text-sm text-ink-500">
        Belum ada termin. Termin dibuat otomatis saat kontrak dibuat dari penawaran yang disetujui.
      </p>

      <div v-if="exec.payments.length" class="flex flex-wrap items-center gap-x-4 gap-y-2 border-t border-ink-100 bg-ink-50/70 px-4 py-2.5 text-sm">
        <span>
          Total <span class="font-mono tabular-nums">{{ formatIDR(exec.summary.contractValue) }}</span>
          · terbayar <span class="font-mono tabular-nums text-emerald-700">{{ formatIDR(exec.summary.paid) }}</span>
          · sisa <span class="font-mono tabular-nums">{{ formatIDR(exec.summary.remaining) }}</span>
        </span>
        <span v-if="exec.summary.overdue" class="text-red-600 text-xs">{{ formatIDR(exec.summary.overdue) }} lewat jatuh tempo</span>
        <span v-if="exec.summary.unscheduled" class="text-amber-700 text-xs">{{ formatIDR(exec.summary.unscheduled) }} belum masuk termin</span>
        <div class="ml-auto w-40 h-1.5 rounded-full bg-ink-200 overflow-hidden">
          <div class="h-full bg-teal-600" :style="{ width: `${Math.min(exec.summary.paidPercent, 100)}%` }" />
        </div>
      </div>
    </div>

    <AppModal v-if="action" :title="TITLES[action.type]" @close="action = null">
      <form class="space-y-3" @submit.prevent="submit">
        <p v-if="action.payment" class="text-sm text-ink-600">
          {{ action.payment.label }} · <span class="num font-semibold">{{ formatIDR(action.payment.amount) }}</span>
        </p>
        <template v-if="action.type === 'invoice'">
          <div class="grid grid-cols-2 gap-3">
            <div><label class="label">Tanggal invoice</label><DateInput v-model="action.form.date" required /></div>
            <div><label class="label">Jatuh tempo</label><DateInput v-model="action.form.dueDate" /></div>
          </div>
          <p class="text-xs text-ink-500">Nomor invoice INVS-… dibuat otomatis dan tidak berubah lagi.</p>
        </template>
        <template v-else-if="action.type === 'pay'">
          <div class="grid grid-cols-2 gap-3">
            <div><label class="label">Tanggal bayar</label><DateInput v-model="action.form.date" required /></div>
            <div>
              <label class="label">Cara bayar</label>
              <select v-model="action.form.method" class="input">
                <option value="transfer">Transfer</option>
                <option value="cash">Tunai</option>
                <option value="other">Lainnya</option>
              </select>
            </div>
          </div>
          <p class="text-xs text-ink-500">Kwitansi (nomor KWT/…) diterbitkan otomatis. Jika belum ditagihkan, invoice juga dibuat.</p>
        </template>
        <template v-else>
          <div><label class="label">Nama termin</label><input v-model="action.form.label" class="input" required /></div>
          <div><label class="label">Pemicu</label><input v-model="action.form.trigger" class="input" placeholder="Selesai UAT" /></div>
          <div class="grid grid-cols-2 gap-3">
            <div>
              <label class="label">Nominal</label>
              <IdrInput v-model="action.form.amount" :disabled="action.type === 'edit' && action.payment.status !== 'planned'" required />
            </div>
            <div><label class="label">Jatuh tempo</label><DateInput v-model="action.form.dueDate" /></div>
          </div>
        </template>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="action = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving">Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
