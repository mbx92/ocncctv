<script setup>
import { XMarkIcon } from '@heroicons/vue/24/outline'

// Panel samping kanan; memenuhi layar di HP. Slot `title` untuk judul, default untuk isi.
defineProps({ label: { type: String, required: true } })
const emit = defineEmits(['close'])
const panel = ref(null)
const { state: confirmState } = useConfirm()
let prevOverflow = ''
let opener = null

function onKey(e) {
  if (e.key === 'Escape' && !confirmState.visible) emit('close')
}
onMounted(() => {
  opener = document.activeElement
  prevOverflow = document.body.style.overflow
  document.body.style.overflow = 'hidden'
  window.addEventListener('keydown', onKey)
  panel.value?.focus({ preventScroll: true })
})
onUnmounted(() => {
  document.body.style.overflow = prevOverflow
  window.removeEventListener('keydown', onKey)
  opener?.focus?.({ preventScroll: true })
})
</script>

<template>
  <Teleport to="body">
    <div class="app-overlay fixed inset-0 z-[90] flex justify-end">
      <div class="absolute inset-0 bg-ink-950/50" @click="emit('close')"></div>
      <div ref="panel" role="dialog" aria-modal="true" :aria-label="label" tabindex="-1" class="relative w-full sm:max-w-[560px] h-full bg-white shadow-xl overflow-y-auto overscroll-contain pb-safe outline-none">
        <div class="sticky top-0 z-10 bg-white px-4 sm:px-6 pb-4 pt-[calc(1rem+env(safe-area-inset-top,0px))] flex items-start gap-3">
          <div class="flex-1 min-w-0"><slot name="title" /></div>
          <button type="button" class="p-1 -m-1 text-ink-500 hover:text-ink-900" aria-label="Tutup" @click="emit('close')"><XMarkIcon class="w-5 h-5" /></button>
        </div>
        <div class="px-4 sm:px-6 py-5 space-y-6"><slot /></div>
      </div>
    </div>
  </Teleport>
</template>
