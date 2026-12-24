<script setup>
import { MagnifyingGlassIcon, XMarkIcon } from '@heroicons/vue/24/outline'

// Kotak "Cari menu" di sidebar. Ctrl/⌘ K memfokuskan, Enter membuka menu pertama yang cocok.
const query = defineModel({ type: String, default: '' })
const props = defineProps({ hotkey: { type: Boolean, default: false } })
const emit = defineEmits(['enter'])
const input = ref(null)
const isMac = ref(false)

function onKey(e) {
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') {
    e.preventDefault()
    input.value?.focus()
    input.value?.select()
  }
}
onMounted(() => {
  isMac.value = /Mac|iPhone|iPad/.test(navigator.platform || '')
  if (props.hotkey) window.addEventListener('keydown', onKey)
})
onBeforeUnmount(() => window.removeEventListener('keydown', onKey))

function onEscape() {
  query.value = ''
  input.value?.blur()
}
</script>

<template>
  <div class="px-4 pt-3 pb-1">
    <label class="app-nav-search flex items-center gap-2 h-10 rounded-panel bg-white border border-ink-200 px-3 text-base sm:text-sm focus-within:border-accent-500 focus-within:ring-2 focus-within:ring-accent-200">
      <MagnifyingGlassIcon class="w-4 h-4 text-ink-400 shrink-0" />
      <input
        ref="input"
        v-model="query"
        type="search"
        class="flex-1 min-w-0 bg-transparent outline-none text-ink-900 placeholder:text-ink-400 [&::-webkit-search-cancel-button]:hidden"
        placeholder="Cari menu…"
        aria-label="Cari menu"
        @keydown.enter.prevent="emit('enter')"
        @keydown.esc="onEscape"
      />
      <button v-if="query" type="button" class="text-ink-400 hover:text-ink-900" aria-label="Hapus pencarian" @click="query = ''">
        <XMarkIcon class="w-4 h-4" />
      </button>
      <kbd v-else-if="hotkey" class="hidden md:inline text-[10px] font-medium text-ink-400">{{ isMac ? '⌘' : 'Ctrl' }} K</kbd>
    </label>
  </div>
</template>
