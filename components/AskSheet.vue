<script setup>
// Tawaran singkat dari aplikasi: lembar bawah di HP, kotak di tengah pada layar lebar.
defineProps({ title: { type: String, required: true }, text: { type: String, default: '' } })
const emit = defineEmits(['close'])
const onKey = (e) => { if (e.key === 'Escape') emit('close') }
onMounted(() => window.addEventListener('keydown', onKey))
onUnmounted(() => window.removeEventListener('keydown', onKey))
</script>

<template>
  <Teleport to="body">
    <div class="fixed inset-0 z-[200] flex items-end justify-center sm:items-center sm:p-4">
      <div class="absolute inset-0 bg-ink-950/60" @click="emit('close')" />
      <div class="panel relative w-full rounded-b-none pb-safe shadow-lg sm:max-w-md sm:rounded-card" role="dialog" aria-modal="true" :aria-label="title">
        <span class="mx-auto mt-3 block h-1 w-10 rounded-full bg-ink-200 sm:hidden" aria-hidden="true" />
        <div class="space-y-5 p-5 sm:p-6">
          <div>
            <h2 class="text-xl font-semibold tracking-[-0.01em]">{{ title }}</h2>
            <p v-if="text" class="mt-1 text-sm text-ink-500">{{ text }}</p>
          </div>
          <slot />
          <div class="flex gap-2 max-sm:[&>*]:flex-1 sm:justify-end"><slot name="actions" /></div>
        </div>
      </div>
    </div>
  </Teleport>
</template>
