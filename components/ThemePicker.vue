<script setup>
import { THEME_MODES } from '~/utils/theme.js'

const { mode, set } = useTheme()
</script>

<template>
  <div class="tab-bar" role="group" aria-label="Tema">
    <button v-for="t in THEME_MODES" :key="t.value" type="button" class="tab" :class="mode === t.value ? 'tab--active' : ''" :aria-pressed="mode === t.value" @click="set(t.value)">{{ t.label }}</button>
  </div>
</template>
