<script setup>
import { ArrowPathIcon, BanknotesIcon, ChevronLeftIcon, DocumentArrowDownIcon } from '@heroicons/vue/24/outline'
import { invoiceDoc } from '~/utils/docModel.js'
import { saleStatus } from '~/utils/saleView.js'
import { shortDate } from '~/utils/dateText.js'

const route = useRoute()
const { data: invoice, error, refresh } = await useFetch(`/api/sales/${route.params.id}`)
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const recallingSale = ref(false)

async function recallSale() {
  if (!invoice.value?.id || recallingSale.value) return
  recallingSale.value = true
  try {
    await $fetch(`/api/sales/${invoice.value.id}/resync`, { method: 'POST' })
    await refresh()
    useToast().success('Perhitungan penjualan diperbarui dari lingkup terbaru.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghitung ulang penjualan')
  } finally {
    recallingSale.value = false
  }
}

async function keepSaleInvoice() {
  if (!invoice.value?.id || recallingSale.value) return
  recallingSale.value = true
  try {
    await $fetch(`/api/sales/${invoice.value.id}/keep-invoice`, { method: 'POST' })
    await refresh()
    useToast().success('Nilai invoice dikunci sesuai yang sudah diterbitkan.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal mengunci nilai invoice')
  } finally {
    recallingSale.value = false
  }
}

const { data: settings } = await useFetch('/api/settings')
const { style, suffix } = useDocStyle(() => settings.value?.docStyle)
const doc = computed(() => invoice.value && invoiceDoc(invoice.value))
useHead({ title: () => (invoice.value ? `Invoice ${invoice.value.invoiceNumber}` : 'Invoice') })
usePrintSheet()
const { busy: pdfBusy, download } = useDownload()

const today = todayStr()
const sale = computed(() => invoice.value?.sale || null)
const paid = computed(() => invoice.value?.paymentStatus === 'paid')
const state = computed(() => (sale.value ? saleStatus(sale.value, today) : null))
const canPay = computed(() => useState('authUser').value?.role !== 'technician')
const showPay = ref(false)
async function afterPay() {
  showPay.value = false
  await refresh()
}
function printInvoice() {
  if (import.meta.client) window.print()
}
</script>

<template>
  <div class="space-y-4">
    <div class="no-print flex items-start justify-between gap-3">
      <div class="min-w-0">
        <NuxtLink to="/sales" class="inline-flex items-center gap-0.5 text-sm font-medium text-accent-500 hover:text-accent-700"><ChevronLeftIcon class="w-4 h-4 -ml-1" />Penjualan</NuxtLink>
        <h1 class="page-title break-words">{{ invoice?.invoiceNumber || 'Invoice' }}</h1>
        <p v-if="invoice" class="mt-0.5 flex flex-wrap items-center gap-2 text-sm text-ink-500">
          {{ invoice.customerName }}
          <span class="badge" :class="state.class">{{ state.label }}</span>
          <span v-if="state.due" class="text-xs" :class="state.bad ? 'text-red-600' : ''">{{ state.due }}</span>
        </p>
      </div>
      <div v-if="invoice" class="flex shrink-0 gap-2 pt-5">
        <button class="btn-secondary hidden sm:inline-flex" type="button" @click="printInvoice">Cetak</button>
        <button
          class="btn-primary"
          type="button"
          :disabled="pdfBusy"
          @click="download(`/api/sales/${route.params.id}/pdf${suffix}`, `${invoice.invoiceNumber || 'invoice'}.pdf`)"
        >
          <DocumentArrowDownIcon /><template v-if="pdfBusy">Mengunduh…</template><template v-else><span class="hidden sm:inline -mr-1">Unduh</span> PDF</template>
        </button>
      </div>
    </div>

    <p v-if="error" class="panel px-4 py-10 text-center text-sm text-red-600">{{ error.data?.statusMessage || 'Invoice tidak ditemukan' }}</p>

    <div v-if="invoice?.saleOutOfSync" class="no-print note-box flex flex-col gap-3 bg-amber-100 text-amber-800 lg:flex-row lg:items-center lg:justify-between">
      <p>
        Lingkup proyek berubah setelah invoice ini dicatat ({{ formatIDR(invoice.saleRecorded) }}).
        Tagihan dari item yang dipakai sekarang {{ formatIDR(invoice.subtotal) }}.
        Kunci nilai invoice jika sudah dibayar, atau hitung ulang jika belum ditagih.
      </p>
      <div v-if="isAdmin" class="flex shrink-0 flex-wrap gap-2">
        <button type="button" class="btn-secondary" :disabled="recallingSale" @click="keepSaleInvoice">Tetap nilai invoice</button>
        <button type="button" class="btn-secondary" :disabled="recallingSale" @click="recallSale">
          <ArrowPathIcon :class="recallingSale ? 'animate-spin' : ''" />{{ recallingSale ? 'Menyimpan…' : 'Hitung ulang' }}
        </button>
      </div>
    </div>

    <div v-if="invoice" class="sheet-grid grid grid-cols-1 items-start gap-4 lg:grid-cols-[minmax(0,1fr)_20rem] xl:grid-cols-[minmax(0,1fr)_22.5rem]">
      <FitSheet>
        <DocSheet :doc="doc" :mode="style" />
      </FitSheet>

      <aside class="no-print space-y-3 lg:space-y-4">
        <section class="panel-dark p-5">
          <div class="flex items-baseline justify-between gap-3">
            <h2 class="font-semibold">Pembayaran</h2>
            <button v-if="paid && canPay" type="button" class="text-sm font-medium text-accent-400 hover:text-white" @click="showPay = true">Ubah</button>
          </div>
          <dl class="mt-3 space-y-2.5 text-sm [&>div]:flex [&>div]:justify-between [&>div]:gap-3 [&_dt]:text-ink-300 [&_dd]:text-right [&_dd]:font-medium">
            <div><dt>Nilai invoice</dt><dd>{{ formatIDR(invoice.subtotal) }}</dd></div>
            <div v-if="invoice.discount"><dt>{{ invoice.discountLabel }}</dt><dd>- {{ formatIDR(invoice.discount) }}</dd></div>
            <div v-if="invoice.downPayment"><dt>Uang muka</dt><dd>- {{ formatIDR(invoice.downPayment) }}</dd></div>
            <div><dt>{{ paid ? 'Dilunasi' : 'Sisa' }}</dt><dd>{{ formatIDR(invoice.total) }}</dd></div>
            <div v-if="paid && state.note"><dt>Dibayar</dt><dd>{{ state.note }}</dd></div>
            <div v-else-if="invoice.dueDate"><dt>Jatuh tempo</dt><dd :class="state.bad ? 'text-red-300' : ''">{{ shortDate(invoice.dueDate, today) }}</dd></div>
          </dl>
        </section>
        <button v-if="!paid && canPay" type="button" class="btn-primary w-full" @click="showPay = true"><BanknotesIcon />Catat pembayaran</button>

        <DocShareCard :endpoint="`/api/sales/${route.params.id}/share`" :title="`Invoice ${invoice.invoiceNumber || ''}`" :business="invoice.business?.name" :suffix="suffix" />

        <section v-if="invoice.receipts?.length" class="panel p-5">
          <h2 class="panel-title">Kwitansi</h2>
          <ul class="mt-2 divide-y divide-ink-200">
            <li v-for="r in invoice.receipts" :key="r.number" class="flex items-center justify-between gap-3 py-2 text-sm">
              <div class="min-w-0">
                <NuxtLink v-if="r.id" :to="`/receipts/${r.id}`" class="link-action">{{ r.number }}</NuxtLink>
                <span v-else>{{ r.number }}</span>
                <p class="text-xs text-ink-500">{{ r.kind === 'dp' ? 'Uang muka' : 'Pelunasan' }}, {{ shortDate(r.date, today) }}</p>
              </div>
              <span class="shrink-0 font-medium">{{ formatIDR(r.amount) }}</span>
            </li>
          </ul>
        </section>

        <DocStyleCard v-model="style" />
        <button class="btn-secondary w-full sm:hidden" type="button" @click="printInvoice">Cetak</button>
      </aside>
    </div>

    <SalePayModal v-if="showPay && sale" :sale="sale" @close="showPay = false" @saved="afterPay" />
  </div>
</template>
