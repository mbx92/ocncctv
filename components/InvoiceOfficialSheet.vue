<script setup>
import { invoiceDoc } from '~/utils/docModel.js'

// Invoice gaya resmi (kop surat). Isi dari utils/docModel.js.
const props = defineProps({
  invoice: { type: Object, required: true }
})
const doc = computed(() => invoiceDoc(props.invoice))
</script>

<template>
  <DocSheet :doc="doc" mode="resmi" />
</template>
