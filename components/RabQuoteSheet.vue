<script setup>
import { quoteDoc } from '~/utils/docModel.js'

// Penawaran / daftar harga paket gaya ringkas (pita kiri). Isi dari utils/docModel.js.
const props = defineProps({
  quote: { type: Object, required: true }
})
const doc = computed(() => quoteDoc(props.quote))
</script>

<template>
  <DocSheet :doc="doc" mode="ringkas" />
</template>
