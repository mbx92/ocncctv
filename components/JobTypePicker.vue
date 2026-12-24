<script setup>
import { JOB_TYPES, jobTypeLabel } from '~/utils/jobType.js'

defineProps({
  disabled: { type: Boolean, default: false }
})

const model = defineModel({ type: String, default: 'install' })
</script>

<template>
  <div>
    <span class="label">Tipe pekerjaan</span>
    <div class="tab-bar !w-full" role="group" aria-label="Tipe pekerjaan">
      <button
        v-for="t in JOB_TYPES"
        :key="t"
        type="button"
        class="tab flex-1 justify-center disabled:opacity-50"
        :class="model === t ? 'tab--active' : ''"
        :aria-pressed="model === t"
        :disabled="disabled"
        @click="model = t"
      >
        {{ jobTypeLabel[t] }}
      </button>
    </div>
  </div>
</template>
