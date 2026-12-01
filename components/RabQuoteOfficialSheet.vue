<script setup>
import { quoteDoc } from '~/utils/docModel.js'

// Surat penawaran harga gaya resmi (kop surat). Isi dari utils/docModel.js.
const props = defineProps({
  quote: { type: Object, required: true }
})
const doc = computed(() => quoteDoc(props.quote))
</script>

<template>
  <DocSheet :doc="doc" mode="resmi" />
</template>
