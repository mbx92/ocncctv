<script setup>
import { parseDocDesign } from '~/utils/docDesign.js'

// Lembar kwitansi beserta pengecilannya. Desainnya ikut Pengaturan > Dokumen (receipt.business.design).
// Legacy berukuran tetap 794 px, jadi di HP ikut dikecilkan; New design sudah cair di HP.
const props = defineProps({
  receipt: { type: Object, required: true },
  center: { type: Boolean, default: false }
})
const isNew = computed(() => parseDocDesign(props.receipt.business?.design) === 'new')
</script>

<template>
  <FitSheet :center="center" :fixed="!isNew">
    <ReceiptSheetNew v-if="isNew" :receipt="receipt" />
    <ReceiptSheetLegacy v-else :receipt="receipt" />
  </FitSheet>
</template>
