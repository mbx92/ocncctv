<script setup>
import { buildProjectInvoicePreview } from '~/utils/invoiceItems.js'
import { invoiceDoc } from '~/utils/docModel.js'
import { consumableLotItem } from '~/utils/consumableLot.js'

const route = useRoute()
const id = route.params.id
const { data: product, error } = await useFetch(`/api/products/${id}`)
const { data: settings } = await useFetch('/api/settings')
const { data: projectSales } = await useFetch(`/api/sales?productId=${id}`)

const { style } = useDocStyle(() => settings.value?.docStyle)
usePrintSheet()

const materialCost = computed(() =>
  (product.value?.materialUsages || []).reduce((sum, row) => sum + (Number(row.amount) || 0), 0)
)

const invoice = computed(() => {
  return buildProjectInvoicePreview({
    product: product.value,
    settings: settings.value,
    rabLines: product.value?.rab?.lines || [],
    extraLines: product.value?.extraLines || [],
    sale: (projectSales.value || [])[0] || null,
    downPayment: product.value?.downPaymentTotal,
    date: todayStr(),
    consumableLot: consumableLotItem(materialCost.value, settings.value, product.value?.consumableLotSale)
  })
})

const doc = computed(() => invoice.value && invoiceDoc(invoice.value))

useHead({
  title: computed(() =>
    invoice.value?.invoiceNumber && !invoice.value.preview
      ? `Invoice ${invoice.value.invoiceNumber}`
      : `Pratinjau invoice ${product.value?.name || ''}`
  )
})

function printInvoice() {
  if (import.meta.client) window.print()
}
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="no-print flex items-start justify-between gap-3">
      <div class="min-w-0">
        <NuxtLink :to="`/projects/${id}?tab=invoice`" class="link-action">‹ {{ product?.name || 'Proyek' }}</NuxtLink>
        <h1 class="page-title">Cetak invoice</h1>
        <p v-if="invoice?.preview" class="mt-0.5 text-sm text-ink-500">Pratinjau, nomor dibuat saat proyek dicatat terjual</p>
      </div>
      <button v-if="invoice" type="button" class="btn-primary mt-5 shrink-0" @click="printInvoice">Cetak</button>
    </div>
    <p v-if="error" class="panel px-4 py-10 text-center text-sm text-red-600">{{ error.data?.statusMessage || 'Proyek tidak ditemukan' }}</p>
    <div v-else-if="doc" class="sheet-grid grid grid-cols-1 items-start gap-3 md:gap-4 lg:grid-cols-[minmax(0,1fr)_20rem]">
      <FitSheet><DocSheet :doc="doc" :mode="style" /></FitSheet>
      <aside class="no-print"><DocStyleCard v-model="style" /></aside>
    </div>
  </div>
</template>
