<script setup>
import { PrinterIcon, ArrowDownTrayIcon, ChatBubbleLeftRightIcon, ArrowLeftIcon } from '@heroicons/vue/24/outline'

// Bingkai halaman kwitansi (admin & publik): toolbar + lembar A5 mendatar.
const props = defineProps({
  receipt: { type: Object, default: null },
  error: { type: Object, default: null },
  pdfUrl: { type: String, required: true },
  // Admin saja: membuat tautan publik lalu membuka WhatsApp.
  shareUrl: { type: String, default: '' },
  backTo: { type: String, default: '' }
})

const pdfBusy = ref(false)
const shareBusy = ref(false)

function printReceipt() {
  if (import.meta.client) window.print()
}

async function downloadPdf() {
  if (!props.receipt) return
  pdfBusy.value = true
  try {
    const blob = await $fetch(props.pdfUrl, { responseType: 'blob' })
    const href = URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.href = href
    a.download = `Kwitansi-${props.receipt.number.replace(/[^0-9A-Za-z]+/g, '-')}.pdf`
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

async function shareWhatsApp() {
  if (!props.receipt || !props.shareUrl) return
  // Buka jendela dulu (sinkron dengan klik) agar tidak diblokir popup blocker.
  const win = window.open('', '_blank')
  shareBusy.value = true
  try {
    const link = await $fetch(props.shareUrl, { method: 'POST', body: {} })
    const url = `${window.location.origin}${link.path}`
    const r = props.receipt
    const text = `Kwitansi ${r.number} dari ${r.business?.name || 'OCN'} — ${r.kind === 'settlement' ? 'pelunasan' : 'uang muka'} ${formatIDR(r.amount)}.\nLihat & unduh PDF: ${url}`
    const wa = `https://wa.me/?text=${encodeURIComponent(text)}`
    if (win) win.location.href = wa
    else window.location.href = wa
  } catch (e) {
    win?.close()
    useToast().error(e.data?.statusMessage || 'Gagal membuat tautan kwitansi')
  } finally {
    shareBusy.value = false
  }
}

// Lewat useHead: aturan @page di blok gaya komponen ikut terbawa ke halaman lain
// sehingga invoice dan penawaran tercetak A5.
useHead({ style: [{ innerHTML: '@media print { @page { size: A5 landscape !important; margin: 0 !important; } }' }] })
</script>

<template>
  <div class="min-h-screen bg-ink-100 print:bg-white">
    <div class="sticky top-0 z-10 flex flex-wrap items-center gap-2 px-3 py-2.5 sm:px-4 sm:py-3 bg-ink-900 text-ink-100 print:hidden">
      <NuxtLink v-if="backTo" :to="backTo" class="btn-secondary !text-ink-800 mr-auto">
        <ArrowLeftIcon class="w-4 h-4" />Kembali
      </NuxtLink>
      <span v-else class="mr-auto"></span>
      <span v-if="receipt" class="hidden sm:inline tabular-nums text-sm text-ink-300">{{ receipt.number }}</span>
      <button class="btn-secondary !text-ink-800" type="button" :disabled="!receipt" @click="printReceipt">
        <PrinterIcon class="w-4 h-4" />Cetak
      </button>
      <button class="btn-secondary !text-ink-800" type="button" :disabled="pdfBusy || !receipt" @click="downloadPdf">
        <ArrowDownTrayIcon class="w-4 h-4" />{{ pdfBusy ? 'Mengunduh…' : 'PDF' }}
      </button>
      <button v-if="shareUrl" class="btn-primary" type="button" :disabled="shareBusy || !receipt || receipt.voided" @click="shareWhatsApp">
        <ChatBubbleLeftRightIcon class="w-4 h-4" />{{ shareBusy ? 'Menyiapkan…' : 'Kirim WhatsApp' }}
      </button>
    </div>
    <p v-if="error" class="p-6 text-sm text-red-600">{{ error.data?.statusMessage || 'Kwitansi tidak ditemukan' }}</p>
    <p v-if="receipt?.voided" class="mx-auto max-w-[794px] mt-4 px-3 text-sm text-amber-800 print:hidden">
      Kwitansi ini sudah dibatalkan (DP dihapus atau invoice tidak lagi lunas). Nomornya tidak dipakai ulang.
    </p>
    <div class="overflow-x-auto py-4 sm:py-8 print:p-0">
      <ReceiptSheet v-if="receipt" :receipt="receipt" />
    </div>
  </div>
</template>
