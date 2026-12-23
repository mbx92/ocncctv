<script setup>
import { QUOTE_STYLES, quoteStyleLabel } from '~/utils/quoteStyle.js'

const style = defineModel({ type: String, default: 'ringkas' })
</script>

<template>
  <section class="panel p-5 space-y-3">
    <h2 class="panel-title">Tampilan dokumen</h2>
    <div class="tab-bar" role="group" aria-label="Tampilan dokumen">
      <button v-for="s in QUOTE_STYLES" :key="s" type="button" class="tab" :class="style === s ? 'tab--active' : ''" :aria-pressed="style === s" @click="style = s">{{ quoteStyleLabel[s] }}</button>
    </div>
    <p class="text-xs text-ink-500">Resmi memakai format surat dengan sapaan, keterangan, dan tanda tangan.</p>
  </section>
</template>
