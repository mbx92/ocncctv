<script setup>
// Sakelar on/off dengan label; pakai v-model boolean.
defineProps({
  modelValue: { type: Boolean, default: false },
  label: { type: String, required: true },
  hint: { type: String, default: '' },
  disabled: { type: Boolean, default: false }
})
defineEmits(['update:modelValue'])
</script>

<template>
  <div class="flex items-start justify-between gap-3">
    <div class="min-w-0">
      <div class="text-sm font-medium">{{ label }}</div>
      <p v-if="hint" class="text-xs text-ink-500 mt-0.5">{{ hint }}</p>
    </div>
    <button
      type="button"
      role="switch"
      class="relative inline-flex h-6 w-11 shrink-0 items-center rounded-full transition-colors disabled:opacity-50 disabled:cursor-not-allowed"
      :class="modelValue ? 'bg-accent-500' : 'bg-ink-300'"
      :aria-checked="modelValue"
      :aria-label="label"
      :disabled="disabled"
      @click="$emit('update:modelValue', !modelValue)"
    >
      <span class="pointer-events-none inline-block h-5 w-5 rounded-full bg-white shadow transform transition" :class="modelValue ? 'translate-x-[1.35rem]' : 'translate-x-0.5'" />
    </button>
  </div>
</template>
