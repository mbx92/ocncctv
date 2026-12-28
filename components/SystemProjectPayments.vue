<script setup>
import { Bars2Icon, PlusIcon, DocumentTextIcon, BanknotesIcon, CheckIcon, ShareIcon, PencilSquareIcon, TrashIcon, ArrowUturnLeftIcon } from '@heroicons/vue/24/outline'
import { PAYMENT_STATUSES } from '~/utils/systemExecution.js'
import { PAY_METHODS } from '~/utils/subscriptions.js'
import { daysBetween, plainText, shortDate } from '~/utils/dateText.js'

// Termin & tagihan proyek: rencana → invoice → lunas (kwitansi).
const props = defineProps({ project: { type: Object, required: true }, today: { type: String, required: true } })
const emit = defineEmits(['changed'])

const exec = computed(() => props.project.execution)
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const { busy: shareBusy, share } = useSystemShare()

function addDays(ymd, days) {
  const d = new Date(`${ymd}T00:00:00Z`)
  d.setUTCDate(d.getUTCDate() + days)
  return d.toISOString().slice(0, 10)
}

const action = ref(null) // { type: 'invoice'|'pay'|'edit'|'add', payment, form }
const saving = ref(false)

function openInvoice(p) {
  action.value = { type: 'invoice', payment: p, form: { date: props.today, dueDate: p.dueDate || addDays(props.today, 14) } }
}
function openPay(p) {
  action.value = { type: 'pay', payment: p, form: { date: props.today, method: 'transfer' } }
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
  if (!(await useConfirm().confirm(`Batalkan pembayaran "${p.label}"? Status kembali ke Ditagihkan; nomor kwitansi ${p.receiptNumber} dipakai lagi saat pembayaran dicatat ulang.`, { title: 'Batalkan pembayaran', confirmText: 'Ya, batalkan', variant: 'warning' }))) return
  try {
    await $fetch(`/api/system-payments/${p.id}/unpay`, { method: 'POST' })
    emit('changed')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal membatalkan')
  }
}

async function voidInvoice(p) {
  if (!(await useConfirm().confirm(`Batalkan invoice ${p.invoiceNumber} untuk "${p.label}"? Termin kembali ke Rencana sehingga bisa diubah atau dihapus. Tautan invoice yang sudah dibagikan tidak bisa dibuka lagi, dan tagihan berikutnya memakai nomor baru.`, { title: 'Batalkan invoice', confirmText: 'Ya, batalkan', variant: 'warning' }))) return
  try {
    await $fetch(`/api/system-payments/${p.id}/void-invoice`, { method: 'POST' })
    emit('changed')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal membatalkan')
  }
}

// Urutan termin: langsung tampil di layar, lalu disimpan. Penyimpanan berjalan bergiliran.
const rows = ref([])
watch(() => exec.value.payments, (list) => { rows.value = [...list] }, { immediate: true })
let saveQueue = Promise.resolve()
let lastSort = 0
function sortRows(from, to) {
  const list = [...rows.value]
  list.splice(to, 0, ...list.splice(from, 1))
  rows.value = list
  const turn = ++lastSort
  const ids = list.map((p) => p.id)
  saveQueue = saveQueue.then(async () => {
    try {
      await $fetch(`/api/system-projects/${props.project.id}/payments/order`, { method: 'PUT', body: { ids } })
    } catch (e) {
      if (turn === lastSort) rows.value = [...exec.value.payments]
      useToast().error(e.data?.statusMessage || 'Gagal menyimpan urutan')
    }
    if (turn === lastSort) emit('changed')
  })
}
const { start: startDrag, onKey: onSortKey, rowStyle, isDragging } = useDragSort(sortRows)

function isOverdue(p) {
  return p.status === 'invoiced' && p.dueDate && p.dueDate < props.today
}

function shareDoc(p, kind, mode = 'share') {
  const title = kind === 'receipt' ? `Kwitansi ${p.receiptNumber}` : `Invoice ${p.invoiceNumber}`
  return share(`/api/system-payments/${p.id}/share`, { title, body: { kind }, mode })
}

// Persen ditulis di nama termin, kecuali namanya sudah memuatnya.
const nameOf = (p) => plainText(p.percent && !p.label.includes('%') ? `${p.label} ${formatNumber(p.percent, p.percent % 1 ? 1 : 0)}%` : p.label)
const badgeOf = (p) => (isOverdue(p) ? 'bg-red-100 text-red-700' : PAYMENT_STATUSES[p.status]?.badge)
const dueOf = (p) => shortDate(p.dueDate || (p.status === 'paid' ? p.paidAt : ''), props.today)
function dueNote(p) {
  if (p.status === 'paid') return p.paidAt ? `dibayar ${shortDate(p.paidAt, props.today)}` : ''
  if (!p.dueDate) return ''
  const late = daysBetween(p.dueDate, props.today)
  if (isOverdue(p)) return `telat ${late} hari`
  return late === 0 ? 'hari ini' : ''
}
const metaOf = (p) => [dueOf(p) && `Tempo ${dueOf(p)}`, dueNote(p), p.invoiceNumber].filter(Boolean).join('  /  ')
function mainAction(p) {
  if (p.status === 'planned') return { label: 'Tagihkan', run: () => openInvoice(p) }
  if (p.status === 'invoiced') return { label: 'Catat bayar', run: () => openPay(p) }
  return { label: 'Kwitansi', run: () => shareDoc(p, 'receipt', 'open') }
}
function actions(p) {
  const paid = p.status === 'paid'
  return [
    p.status === 'planned' && { label: 'Catat bayar', icon: BanknotesIcon, hint: 'Invoice ikut dibuat', onClick: () => openPay(p) },
    p.invoiceNumber && { label: 'Buka invoice', icon: DocumentTextIcon, onClick: () => shareDoc(p, 'invoice', 'open') },
    p.invoiceNumber && { label: 'Bagikan invoice', icon: ShareIcon, onClick: () => shareDoc(p, 'invoice') },
    paid && p.receiptNumber && { label: 'Bagikan kwitansi', icon: ShareIcon, onClick: () => shareDoc(p, 'receipt') },
    !paid && { label: 'Ubah termin', icon: PencilSquareIcon, onClick: () => openEdit(p) },
    paid && isAdmin.value && { label: 'Batalkan pembayaran', icon: ArrowUturnLeftIcon, danger: true, onClick: () => unpay(p) },
    p.status === 'invoiced' && { label: 'Batalkan invoice', icon: ArrowUturnLeftIcon, danger: true, onClick: () => voidInvoice(p) },
    p.status === 'planned' && { label: 'Hapus termin', icon: TrashIcon, danger: true, onClick: () => remove(p) }
  ]
}
const SUBMIT = { invoice: 'Terbitkan', pay: 'Lunas', edit: 'Simpan', add: 'Tambah' }
const SUBMIT_ICON = { invoice: DocumentTextIcon, pay: CheckIcon, edit: CheckIcon, add: PlusIcon }
</script>


<template>
  <div class="space-y-3 md:space-y-4">
    <p v-if="!exec.payments.length" class="panel px-4 py-10 text-center text-sm text-ink-500">Belum ada termin. Termin dibuat otomatis saat kontrak dibuat dari penawaran yang disetujui.</p>
    <div v-else class="panel overflow-hidden">
      <div class="hidden md:block overflow-x-auto">
        <table class="table-std table-roomy">
          <thead><tr><th>Termin</th><th>Jatuh tempo</th><th>Invoice</th><th>Status</th><th class="text-right">Nilai</th><th><span class="sr-only">Aksi</span></th></tr></thead>
          <tbody>
            <tr v-for="(p, i) in rows" :key="p.id" data-sort-item :style="rowStyle(i)" :class="isDragging(i) && 'bg-white shadow-lg'">
              <td><div class="flex items-center gap-2"><button v-if="rows.length > 1" type="button" class="-ml-2 grid w-9 h-9 shrink-0 place-items-center rounded-lg text-ink-400 hover:bg-ink-100 hover:text-ink-900 cursor-grab active:cursor-grabbing touch-none select-none" :aria-label="`Geser urutan ${p.label}`" title="Seret untuk mengurutkan" @pointerdown.prevent="startDrag($event, i)" @keydown="onSortKey($event, i, rows.length)" @contextmenu.prevent><Bars2Icon class="w-5 h-5" /></button><div class="min-w-0"><span class="font-medium">{{ nameOf(p) }}</span><p v-if="p.trigger" class="text-xs text-ink-500">{{ p.trigger }}</p></div></div></td>
              <td class="whitespace-nowrap">{{ dueOf(p) || '–' }}<p v-if="dueNote(p)" class="text-xs" :class="isOverdue(p) ? 'text-red-600' : 'text-ink-500'">{{ dueNote(p) }}</p></td>
              <td class="whitespace-nowrap">{{ p.invoiceNumber || '–' }}<p v-if="p.receiptNumber && p.status === 'paid'" class="text-xs text-ink-500">{{ p.receiptNumber }}</p></td>
              <td><span class="badge" :class="badgeOf(p)">{{ PAYMENT_STATUSES[p.status]?.label }}</span></td>
              <td class="num font-medium">{{ formatIDR(p.amount) }}</td>
              <td class="whitespace-nowrap"><div class="flex items-center justify-end gap-1"><button type="button" class="btn-secondary" :disabled="shareBusy" @click="mainAction(p).run()">{{ mainAction(p).label }}</button><RowMenu :items="actions(p)" :label="`Aksi ${p.label}`" /></div></td>
            </tr>
          </tbody>
        </table>
      </div>
      <ul class="md:hidden divide-y divide-ink-200 px-4">
        <li v-for="(p, i) in rows" :key="p.id" class="py-3.5" data-sort-item :style="rowStyle(i)" :class="isDragging(i) && 'bg-white shadow-lg'">
          <div class="flex items-start justify-between gap-3">
            <div class="min-w-0"><p class="text-sm font-semibold break-words">{{ nameOf(p) }}</p><p v-if="p.trigger" class="text-xs text-ink-500">{{ p.trigger }}</p></div>
            <div class="shrink-0 text-right"><p class="text-sm font-medium">{{ formatIDR(p.amount) }}</p><span class="badge mt-1" :class="badgeOf(p)">{{ PAYMENT_STATUSES[p.status]?.label }}</span></div>
          </div>
          <p v-if="metaOf(p)" class="mt-1.5 text-xs" :class="isOverdue(p) ? 'text-red-600' : 'text-ink-600'">{{ metaOf(p) }}</p>
          <div class="mt-2.5 flex items-center justify-between gap-2"><button type="button" class="btn-secondary" :disabled="shareBusy" @click="mainAction(p).run()">{{ mainAction(p).label }}</button><div class="flex items-center gap-1 -mr-2"><button v-if="rows.length > 1" type="button" class="grid w-9 h-9 shrink-0 place-items-center rounded-lg text-ink-400 hover:bg-ink-100 hover:text-ink-900 cursor-grab active:cursor-grabbing touch-none select-none" :aria-label="`Geser urutan ${p.label}`" title="Seret untuk mengurutkan" @pointerdown.prevent="startDrag($event, i)" @keydown="onSortKey($event, i, rows.length)" @contextmenu.prevent><Bars2Icon class="w-5 h-5" /></button><RowMenu :items="actions(p)" :label="`Aksi ${p.label}`" /></div></div>
        </li>
      </ul>
    </div>
    <div class="flex flex-wrap items-center justify-between gap-x-6 gap-y-3">
      <p class="text-sm text-ink-500">
        <template v-if="exec.payments.length">Terbayar {{ formatIDR(exec.summary.paid) }} dari {{ formatIDR(exec.summary.contractValue) }}, sisa {{ formatIDR(exec.summary.remaining) }}.</template>
        <span v-if="exec.summary.unscheduled" class="text-amber-700">{{ ' ' }}{{ formatIDR(exec.summary.unscheduled) }} belum masuk termin.</span>
      </p>
      <button type="button" class="btn-secondary" @click="openAdd"><PlusIcon />Tambah termin</button>
    </div>

    <AppModal v-if="action" :title="TITLES[action.type]" :subtitle="action.payment ? `${plainText(action.payment.label)}, ${formatIDR(action.payment.amount)}` : `${project.name}, ${project.customerName}`" @close="action = null">
      <form class="space-y-4" @submit.prevent="submit">
        <template v-if="action.type === 'invoice'">
          <div class="grid grid-cols-2 gap-4">
            <div class="date-field min-w-0"><span class="label">Tanggal invoice</span><DateInput v-model="action.form.date" required /></div>
            <div class="date-field min-w-0"><span class="label">Jatuh tempo</span><DateInput v-model="action.form.dueDate" /></div>
          </div>
          <p class="text-xs text-ink-500">Nomor invoice dibuat otomatis.</p>
        </template>
        <template v-else-if="action.type === 'pay'">
          <div class="grid grid-cols-2 gap-4">
            <div class="date-field min-w-0"><span class="label">Tanggal bayar</span><DateInput v-model="action.form.date" required /></div>
            <div class="min-w-0"><span class="label">Metode</span><AppSelect v-model="action.form.method" :options="PAY_METHODS" required aria-label="Metode" /></div>
          </div>
          <p class="text-xs text-ink-500">Kwitansi diterbitkan otomatis.<template v-if="action.payment.status === 'planned'"> Invoice juga dibuat karena termin ini belum ditagihkan.</template></p>
        </template>
        <template v-else>
          <label class="block"><span class="label">Nama termin</span><input v-model="action.form.label" class="input" required placeholder="Pelunasan" /></label>
          <label class="block"><span class="label">Pemicu</span><input v-model="action.form.trigger" class="input" placeholder="Selesai UAT" /></label>
          <div class="grid grid-cols-2 gap-4">
            <label class="block min-w-0"><span class="label">Nominal</span><IdrInput v-model="action.form.amount" :disabled="action.type === 'edit' && action.payment.status !== 'planned'" required /></label>
            <div class="date-field min-w-0"><span class="label">Jatuh tempo</span><DateInput v-model="action.form.dueDate" /></div>
          </div>
          <p v-if="action.type === 'edit' && action.payment.status !== 'planned'" class="text-xs text-ink-500">Nominal terkunci karena invoicenya sudah terbit. Batalkan invoicenya dulu untuk mengubah nominal.</p>
        </template>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="action = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><component :is="SUBMIT_ICON[action.type]" />{{ SUBMIT[action.type] }}</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
