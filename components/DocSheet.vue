<script setup>
import { parseDocDesign } from '~/utils/docDesign.js'

// Lembar invoice / penawaran. Desainnya ikut Pengaturan > Dokumen (doc.business.design).
// `doc` dari utils/docModel.js; mode 'ringkas' atau 'resmi'. PDF-nya server/utils/docPdf.js.
const props = defineProps({
  doc: { type: Object, required: true },
  mode: { type: String, default: 'ringkas' }
})
const isNew = computed(() => parseDocDesign(props.doc.business?.design) === 'new')
</script>

<template>
  <DocSheetNew v-if="isNew" :doc="doc" :mode="mode" />
  <DocSheetLegacy v-else :doc="doc" :mode="mode" />
</template>
