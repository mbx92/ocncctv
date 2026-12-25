<script setup>
import { DocumentArrowDownIcon } from '@heroicons/vue/24/outline'
import { docCase, docText } from '~/utils/docModel.js'
import { whatsappUrl } from '~/utils/whatsapp.js'

const id = useRoute().params.id
const { data: receipt, error } = await useFetch(`/api/receipts/${id}`)
useHead({ title: () => (receipt.value ? `Kwitansi ${receipt.value.number}` : 'Kwitansi') })
usePrintSheet('A5 landscape')

const { busy, download } = useDownload()
const sharing = ref(false)
async function shareWhatsApp() {
  // Buka jendela dulu (sinkron dengan klik) agar tidak diblokir popup blocker.
  const win = window.open('', '_blank')
  sharing.value = true
  try {
    const link = await $fetch(`/api/receipts/${id}/share`, { method: 'POST', body: {} })
    const r = receipt.value
    const kind = r.kind === 'settlement' ? 'pelunasan' : 'uang muka'
    const wa = whatsappUrl('', `Kwitansi ${r.number} dari ${r.business?.name || 'OCN'}, ${kind} ${formatIDR(r.amount)}.\nLihat dan unduh PDF: ${window.location.origin}${link.path}`)
    if (win) win.location.href = wa
    else window.location.href = wa
  } catch (e) {
    win?.close()
    useToast().error(e.data?.statusMessage || 'Tautan kwitansi gagal dibuat. Coba lagi.')
  } finally {
    sharing.value = false
  }
}
const print = () => window.print()
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="no-print flex items-start justify-between gap-3">
      <div class="min-w-0">
        <NuxtLink :to="receipt ? `/projects/${receipt.productId}` : '/sales'" class="link-action">‹ {{ receipt?.projectName || 'Penjualan' }}</NuxtLink>
        <h1 class="page-title break-words">Kwitansi {{ receipt?.number }}</h1>
        <p v-if="receipt" class="mt-0.5 text-sm text-ink-500">{{ docCase(receipt.kindLabel) }}, {{ receipt.from }}</p>
      </div>
      <div v-if="receipt" class="flex shrink-0 gap-2 pt-5">
        <button type="button" class="btn-secondary max-sm:!hidden" @click="print">Cetak</button>
        <button type="button" class="btn-primary" :disabled="busy" @click="download(`/api/receipts/${id}/pdf`, `Kwitansi-${receipt.number}.pdf`)"><DocumentArrowDownIcon />{{ busy ? 'Mengunduh…' : 'Unduh PDF' }}</button>
      </div>
    </div>
    <p v-if="error" class="panel px-4 py-10 text-center text-sm text-red-600">{{ error.data?.statusMessage || 'Kwitansi tidak ditemukan' }}</p>
    <p v-if="receipt?.voided" class="no-print note-box bg-amber-100 text-amber-800">Kwitansi ini sudah dibatalkan karena DP dihapus atau invoice tidak lagi lunas. Nomornya tidak dipakai ulang.</p>
    <div v-if="receipt" class="sheet-grid grid grid-cols-1 items-start gap-3 md:gap-4 lg:grid-cols-[minmax(0,1fr)_20rem]">
      <FitSheet fixed><ReceiptSheet :receipt="receipt" /></FitSheet>
      <aside class="no-print space-y-3">
        <section v-if="receipt.summary?.rows?.length" class="panel p-5">
          <h2 class="panel-title">{{ docCase(receipt.summaryTitle || 'Ringkasan proyek') }}</h2>
          <dl class="mt-3 space-y-2.5 text-sm"><div v-for="r in receipt.summary.rows" :key="r.label" class="flex justify-between gap-3"><dt class="text-ink-500">{{ docText(r.label) }}</dt><dd class="shrink-0 font-semibold">{{ formatIDR(r.value) }}</dd></div></dl>
        </section>
        <button type="button" class="btn-secondary w-full" :disabled="sharing || receipt.voided" @click="shareWhatsApp">{{ sharing ? 'Menyiapkan…' : 'Bagikan lewat WhatsApp' }}</button>
        <button type="button" class="btn-secondary w-full sm:hidden" @click="print">Cetak</button>
      </aside>
    </div>
  </div>
</template>
