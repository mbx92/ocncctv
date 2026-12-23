<script setup>
import { CameraIcon } from '@heroicons/vue/24/outline'

// Pratinjau + unggah gambar untuk satu entitas (material/produk).
// `src` di-cache-bust dengan versi lokal agar gambar baru langsung tampil
// setelah unggah, tanpa terganggu cache browser pada URL yang sama.
const props = defineProps({
  src: { type: String, default: '' },
  hasImage: { type: Boolean, default: false },
  uploadUrl: { type: String, required: true },
  editable: { type: Boolean, default: true },
  size: { type: String, default: 'w-20 h-20' }
})
const emit = defineEmits(['changed'])

const input = ref(null)
const busy = ref(false)
const errorMsg = ref('')
const version = ref(0)
const present = ref(props.hasImage)

const displaySrc = computed(() => (present.value ? `${props.src}?v=${version.value}` : ''))

async function onPick(e) {
  const file = e.target.files?.[0]
  if (!file) return
  busy.value = true
  errorMsg.value = ''
  const form = new FormData()
  form.append('image', file)
  try {
    await $fetch(props.uploadUrl, { method: 'POST', body: form })
    present.value = true
    version.value++
    emit('changed')
  } catch (err) {
    errorMsg.value = err.data?.statusMessage || 'Gagal mengunggah gambar'
  } finally {
    busy.value = false
    if (input.value) input.value.value = ''
  }
}

async function removeImage() {
  if (!(await useConfirm().confirm('Hapus gambar ini?'))) return
  busy.value = true
  try {
    await $fetch(props.uploadUrl, { method: 'DELETE' })
    present.value = false
    emit('changed')
  } catch (err) {
    useToast().error(err.data?.statusMessage || 'Gagal menghapus gambar')
  } finally {
    busy.value = false
  }
}

watch(
  () => props.hasImage,
  (v) => (present.value = v)
)
</script>

<template>
  <div class="flex items-start gap-4">
    <div class="grid shrink-0 place-items-center overflow-hidden rounded-panel bg-ink-200" :class="size">
      <img v-if="present" :src="displaySrc" alt="" class="h-full w-full object-cover" />
      <CameraIcon v-else class="h-6 w-6 text-ink-500" />
    </div>
    <div v-if="editable" class="min-w-0 space-y-2">
      <p class="text-xs text-ink-500"><slot />{{ $slots.default ? ' ' : '' }}JPG, PNG, atau WebP sampai 5 MB.</p>
      <div class="flex flex-wrap gap-2">
        <label class="btn-secondary cursor-pointer focus-within:ring-2 focus-within:ring-accent-200">
          {{ busy ? 'Memproses…' : present ? 'Ganti foto' : 'Tambah foto' }}
          <input ref="input" type="file" accept="image/jpeg,image/png,image/webp,image/gif" class="sr-only" :disabled="busy" @change="onPick" />
        </label>
        <button v-if="present" type="button" class="btn-danger" :disabled="busy" @click="removeImage">Hapus foto</button>
      </div>
      <p v-if="errorMsg" class="text-xs text-red-600">{{ errorMsg }}</p>
    </div>
  </div>
</template>
