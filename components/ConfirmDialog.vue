<script setup>
const { state, respond } = useConfirm()
const confirmClass = computed(() => (state.variant === 'danger' ? 'bg-red-600 text-white hover:bg-red-700' : 'bg-accent-600 text-white hover:bg-accent-700'))

const box = ref(null)
let opener = null
watch(() => state.visible, async (open) => {
  if (open) {
    opener = document.activeElement
    await nextTick()
    box.value?.querySelector('[data-confirm]')?.focus()
  } else {
    opener?.focus?.()
    opener = null
  }
})
function onKeydown(e) {
  if (!state.visible) return
  if (e.key === 'Escape') {
    e.stopImmediatePropagation()
    respond(false)
  } else if (e.key === 'Tab') {
    // Hanya dua tombol: fokus berpindah di antara keduanya.
    e.preventDefault()
    const buttons = [...box.value.querySelectorAll('button')]
    buttons[(buttons.indexOf(document.activeElement) + 1) % buttons.length].focus()
  }
}
onMounted(() => window.addEventListener('keydown', onKeydown, true))
onUnmounted(() => window.removeEventListener('keydown', onKeydown, true))
</script>

<template>
  <Teleport to="body">
    <div v-if="state.visible" class="app-overlay fixed inset-0 z-[200] flex items-end justify-center p-3 pb-[max(0.75rem,env(safe-area-inset-bottom))] sm:items-center sm:p-4">
      <div class="absolute inset-0 bg-ink-950/60" @click="respond(false)"></div>
      <div ref="box" role="alertdialog" aria-modal="true" aria-labelledby="confirm-title" :aria-describedby="state.message ? 'confirm-message' : undefined" class="relative w-full max-w-md rounded-card bg-white p-5 sm:p-6">
        <h2 id="confirm-title" class="text-lg font-semibold tracking-[-0.015em]">{{ state.title }}</h2>
        <p v-if="state.message" id="confirm-message" class="mt-1 max-h-[50dvh] overflow-y-auto whitespace-pre-line text-sm text-ink-600">{{ state.message }}</p>
        <div class="mt-5 grid grid-cols-2 gap-2 sm:flex sm:justify-end">
          <button type="button" class="btn-secondary" @click="respond(false)">{{ state.cancelText }}</button>
          <button type="button" data-confirm class="btn" :class="confirmClass" @click="respond(true)">{{ state.confirmText }}</button>
        </div>
      </div>
    </div>
  </Teleport>
</template>
