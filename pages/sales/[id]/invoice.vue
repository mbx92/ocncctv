<script setup>
import { ArrowPathIcon, BanknotesIcon, ChevronLeftIcon, DocumentArrowDownIcon, ShareIcon } from '@heroicons/vue/24/outline'
import { QUOTE_STYLES, parseQuoteStyle, quoteStyleLabel } from '~/utils/quoteStyle.js'
import { saleStatus } from '~/utils/saleView.js'
import { shortDate } from '~/utils/dateText.js'

const route = useRoute()
const router = useRouter()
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

const invoiceStyle = computed({
  get: () => parseQuoteStyle(route.query.tampilan),
  set(value) {
    const query = { ...route.query }
    if (value === 'resmi') query.tampilan = 'resmi'
    else delete query.tampilan
    router.replace({ query })
  }
})

useHead({
  title: computed(() => (invoice.value ? `Invoice ${invoice.value.invoiceNumber}` : 'Invoice')),
  // Yang tercetak hanya lembar dokumennya, tanpa menu dan panel samping.
  style: [{
    innerHTML: `@media print {
      @page { size: A4; margin: 0; }
      .app-topbar, .app-sidebar, .no-print { display: none !important; }
      .app-shell, .invoice-grid { display: block !important; margin: 0 !important; }
      .app-main { padding: 0 !important; }
    }`
  }]
})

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
const whatsappUrl = computed(() => {
  if (!shareInfo.value) return ''
  const text = `Invoice ${invoice.value?.invoiceNumber || ''} dari ${invoice.value?.business?.name || 'OCN'}: ${shareInfo.value.url}`
  return `https://wa.me/?text=${encodeURIComponent(text)}`
})

const pdfBusy = ref(false)
const shareBusy = ref(false)
const shareInfo = ref(null)

function printInvoice() {
  if (import.meta.client) window.print()
}

async function downloadPdf(url, filename) {
  pdfBusy.value = true
  try {
    const blob = await $fetch(url, { responseType: 'blob' })
    const href = URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.href = href
    a.download = filename
    document.body.appendChild(a)
    a.click()
    a.remove()
    URL.revokeObjectURL(href)
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal mengunduh PDF')
  } finally {
    pdfBusy.value = false
  }
}

async function shareInvoice() {
  shareBusy.value = true
  try {
    const res = await $fetch(`/api/sales/${route.params.id}/share`, { method: 'POST' })
    const qs = invoiceStyle.value === 'resmi' ? '?tampilan=resmi' : ''
    const url = `${window.location.origin}${res.path}${qs}`
    shareInfo.value = { url, expiresAt: res.expiresAt, reused: res.reused }
    if (navigator.share) {
      try {
        await navigator.share({
          title: `Invoice ${invoice.value?.invoiceNumber || ''}`,
          text: `Invoice ${invoice.value?.invoiceNumber || ''}`,
          url
        })
        return
      } catch (e) {
        if (e?.name === 'AbortError') return
      }
    }
    await navigator.clipboard.writeText(url)
    useToast().success('Tautan invoice disalin.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal membuat tautan')
  } finally {
    shareBusy.value = false
  }
}

function formatShareExpiry(value) {
  const dt = new Date(value)
  if (Number.isNaN(dt.getTime())) return formatDate(value)
  return dt.toLocaleString('id-ID', { dateStyle: 'medium', timeStyle: 'short' })
}

async function copyShareUrl() {
  if (!shareInfo.value?.url) return
  await navigator.clipboard.writeText(shareInfo.value.url)
  useToast().success('Tautan disalin.')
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
          @click="downloadPdf(`/api/sales/${route.params.id}/pdf${invoiceStyle === 'resmi' ? '?tampilan=resmi' : ''}`, `${invoice.invoiceNumber || 'invoice'}.pdf`)"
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

    <div v-if="invoice" class="invoice-grid grid grid-cols-1 items-start gap-4 lg:grid-cols-[minmax(0,1fr)_20rem] xl:grid-cols-[minmax(0,1fr)_22.5rem]">
      <FitSheet>
        <InvoiceOfficialSheet v-if="invoiceStyle === 'resmi'" :invoice="invoice" />
        <InvoiceSheet v-else :invoice="invoice" />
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

        <section class="panel p-5 space-y-3">
          <h2 class="panel-title">Bagikan ke pelanggan</h2>
          <template v-if="shareInfo">
            <label class="block">
              <span class="label">Tautan publik</span>
              <input :value="shareInfo.url" readonly class="input" @focus="$event.target.select()" />
            </label>
            <div class="grid grid-cols-2 gap-2">
              <button type="button" class="btn-secondary" @click="copyShareUrl">Salin tautan</button>
              <a :href="whatsappUrl" target="_blank" rel="noopener" class="btn-secondary">WhatsApp</a>
            </div>
            <p class="text-xs text-ink-500">Berlaku sampai {{ formatShareExpiry(shareInfo.expiresAt) }}.</p>
          </template>
          <template v-else>
            <p class="text-sm text-ink-500">Pelanggan bisa membuka invoice ini tanpa masuk ke aplikasi.</p>
            <button class="btn-secondary w-full" type="button" :disabled="shareBusy" @click="shareInvoice"><ShareIcon />{{ shareBusy ? 'Membuat…' : 'Bagikan tautan' }}</button>
          </template>
        </section>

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

        <section class="panel p-5 space-y-3">
          <h2 class="panel-title">Tampilan dokumen</h2>
          <div class="tab-bar" role="group" aria-label="Tampilan dokumen">
            <button v-for="s in QUOTE_STYLES" :key="s" type="button" class="tab" :class="invoiceStyle === s ? 'tab--active' : ''" :aria-pressed="invoiceStyle === s" @click="invoiceStyle = s">{{ quoteStyleLabel[s] }}</button>
          </div>
        </section>
        <button class="btn-secondary w-full sm:hidden" type="button" @click="printInvoice">Cetak</button>
      </aside>
    </div>

    <SalePayModal v-if="showPay && sale" :sale="sale" @close="showPay = false" @saved="afterPay" />
  </div>
</template>
