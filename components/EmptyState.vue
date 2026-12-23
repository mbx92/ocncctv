<script setup>
import { ArrowPathIcon, MagnifyingGlassIcon, PlusIcon, ServerIcon } from '@heroicons/vue/24/outline'

// Isi daftar yang kosong: belum ada data, tidak ada yang cocok, atau gagal dimuat.
const props = defineProps({
  icon: { type: [Object, Function], default: null },
  title: { type: String, default: '' },
  text: { type: String, default: '' },
  action: { type: String, default: '' },
  filtered: { type: Boolean, default: false },
  none: { type: String, default: 'Tidak ada yang cocok' }
})
const emit = defineEmits(['action', 'reset'])

const { failed, shown, retrying, retry } = useLoadFailed()
let counted = false
function count(on) {
  if (on === counted) return
  counted = on
  shown.value += on ? 1 : -1
}
onMounted(() => count(failed.value))
watch(failed, count)
onUnmounted(() => count(false))

const view = computed(() => {
  if (failed.value) return { icon: ServerIcon, title: 'Gagal memuat data', text: 'Server tidak menjawab. Data Anda tetap aman, coba lagi sebentar.' }
  if (props.filtered) return { icon: MagnifyingGlassIcon, title: props.none, text: 'Coba kata lain, atau hapus saringan untuk melihat semuanya.' }
  return { icon: props.icon, title: props.title, text: props.text }
})
</script>

<template>
  <div class="panel grid justify-items-center px-6 py-14 text-center md:py-20" :role="failed ? 'alert' : undefined">
    <span v-if="view.icon" class="mb-4 grid h-16 w-16 place-items-center rounded-full" :class="failed ? 'bg-red-100 text-red-600' : 'bg-ink-50 text-ink-600'"><component :is="view.icon" class="h-6 w-6" /></span>
    <p class="panel-title">{{ view.title }}</p>
    <p v-if="view.text" class="mt-1 max-w-sm text-sm text-ink-500 text-balance">{{ view.text }}</p>
    <button v-if="failed" type="button" class="btn-secondary mt-4" :disabled="retrying" @click="retry"><ArrowPathIcon />{{ retrying ? 'Memuat…' : 'Coba lagi' }}</button>
    <button v-else-if="filtered" type="button" class="btn-secondary mt-4" @click="emit('reset')">Hapus saringan</button>
    <button v-else-if="action" type="button" class="btn-primary mt-4" @click="emit('action')"><PlusIcon />{{ action }}</button>
  </div>
</template>
