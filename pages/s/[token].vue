<script setup>
import { PrinterIcon, ArrowDownTrayIcon } from '@heroicons/vue/24/outline'
import { parseQuoteStyle } from '~/utils/quoteStyle.js'
import { systemQuoteDoc, systemInvoiceDoc, subscriptionInvoiceDoc, rateNoticeDoc } from '~/utils/systemDocs.js'

// Dokumen klien Proyek Sistem & Langganan: penawaran (hanya per modul), invoice termin/langganan,
// kwitansi, atau surat pemberitahuan perubahan tarif.
definePageMeta({ layout: 'print' })

const route = useRoute()
const router = useRouter()
const token = route.params.token
const { data, error } = await useFetch(`/api/public/system/${token}`)

const style = computed({
  get: () => parseQuoteStyle(route.query.tampilan),
  set(value) {
    const query = { ...route.query }
    if (value === 'resmi') query.tampilan = 'resmi'
    else delete query.tampilan
    router.replace({ query })
  }
})

const isReceipt = computed(() => data.value?.kind === 'receipt' || data.value?.kind === 'sub_receipt')

const doc = computed(() => {
  const d = data.value
  if (!d || isReceipt.value) return null
  if (d.kind === 'quote') return systemQuoteDoc(d.payload)
  if (d.kind === 'sub_invoice') return subscriptionInvoiceDoc(d.payload)
  if (d.kind === 'notice') return rateNoticeDoc(d.payload)
  return systemInvoiceDoc(d.payload)
})

useHead({
  title: computed(() => {
    const d = data.value
    if (!d) return 'Dokumen'
    if (d.kind === 'quote') return `Penawaran ${d.payload.number}`
    if (d.kind === 'invoice' || d.kind === 'sub_invoice') return `Invoice ${d.payload.invoiceNumber}`
    if (d.kind === 'notice') return `Pemberitahuan ${d.payload.number}`
    return `Kwitansi ${d.payload.number}`
  })
})

function printDoc() {
  if (import.meta.client) window.print()
}

const pdfBusy = ref(false)
async function downloadPdf() {
  if (!doc.value) return
  pdfBusy.value = true
  try {
    const blob = await $fetch(`/api/public/system/${token}/pdf${style.value === 'resmi' ? '?tampilan=resmi' : ''}`, { responseType: 'blob' })
    const href = URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.href = href
    a.download = `${doc.value.number.replace(/[^\w.-]+/g, '-')}.pdf`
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
</script>

<template>
  <ReceiptViewer
    v-if="isReceipt"
    :receipt="data.payload"
    :error="error"
    :pdf-url="`/api/public/system/${token}/pdf`"
  />
  <div v-else class="min-h-screen bg-ink-100 print:bg-white">
    <div class="no-print sticky top-0 z-10 flex flex-wrap items-center justify-end gap-2 px-3 py-2.5 sm:px-4 sm:py-3 bg-ink-900 text-ink-100 print:hidden">
      <QuoteStyleToggle v-model="style" />
      <button class="btn-secondary !text-ink-800" type="button" @click="printDoc">
        <PrinterIcon class="w-4 h-4" />Cetak
      </button>
      <button class="btn-primary" type="button" :disabled="pdfBusy || !doc" @click="downloadPdf">
        <ArrowDownTrayIcon class="w-4 h-4" />{{ pdfBusy ? 'Mengunduh…' : 'PDF' }}
      </button>
    </div>
    <p v-if="error" class="p-6 text-sm text-red-600">{{ error.data?.statusMessage || 'Tautan tidak valid atau sudah kedaluwarsa' }}</p>
    <DocSheet v-if="doc" :doc="doc" :mode="style === 'resmi' ? 'resmi' : 'ringkas'" />
  </div>
</template>
