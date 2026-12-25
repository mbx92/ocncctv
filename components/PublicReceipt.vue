<script setup>
defineProps({
  receipt: { type: Object, default: null },
  failed: { type: Boolean, default: false },
  pdfUrl: { type: String, required: true }
})
usePrintSheet('A5 landscape')
</script>

<template>
  <PublicDocShell
    :failed="failed"
    :business="receipt?.business"
    :subtitle="receipt ? `Kwitansi untuk ${receipt.from}` : ''"
    :message="receipt ? `Halo, saya mau bertanya tentang kwitansi ${receipt.number}.` : ''"
    :pdf-url="pdfUrl"
    :pdf-name="`Kwitansi-${receipt?.number || ''}.pdf`"
  >
    <p v-if="receipt?.voided" class="no-print note-box mx-auto mb-4 max-w-[794px] bg-amber-100 text-amber-800">Kwitansi ini sudah dibatalkan dan tidak berlaku sebagai bukti pembayaran.</p>
    <FitSheet center fixed><ReceiptSheet v-if="receipt" :receipt="receipt" /></FitSheet>
  </PublicDocShell>
</template>
