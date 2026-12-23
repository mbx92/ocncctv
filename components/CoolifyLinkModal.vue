<script setup>
// Hubungkan satu aplikasi Coolify ke langganan yang sudah ada.
const props = defineProps({ app: { type: Object, required: true } })
const emit = defineEmits(['close', 'linked'])
const { data: subs, pending } = useFetch('/api/subscriptions', { server: false, lazy: true, default: () => [] })
const options = computed(() => subs.value.filter((s) => s.status !== 'ended').map((s) => ({ value: s.id, label: s.customerName, hint: s.name })))
const picked = ref(null)
const saving = ref(false)
async function save() {
  saving.value = true
  try {
    await $fetch(`/api/subscriptions/${picked.value}/service/apps`, { method: 'POST', body: { uuid: props.app.uuid } })
    useToast().success(`${props.app.name} terhubung`)
    emit('linked')
  } catch (e) {
    useToast().error(e.data?.data?.message || e.data?.statusMessage || 'Gagal menghubungkan')
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <AppModal title="Hubungkan langganan" @close="$emit('close')">
    <form class="space-y-4" @submit.prevent="save">
      <p class="text-sm text-ink-600">Aplikasi <b class="text-ink-900">{{ app.name }}</b> akan ikut aturan blokir langganan ini bila tagihannya telat.</p>
      <div v-if="pending || options.length">
        <label class="label">Langganan</label>
        <AppSelect v-model="picked" :options="options" placeholder="Pilih klien…" aria-label="Langganan" searchable />
      </div>
      <p v-else class="text-sm text-ink-600">Belum ada langganan. <NuxtLink to="/subscriptions" class="font-semibold text-accent-700 hover:underline">Buat dulu di menu Langganan</NuxtLink>.</p>
      <div class="flex justify-end gap-2">
        <button type="button" class="btn-secondary" @click="$emit('close')">Batal</button>
        <button class="btn-primary" :disabled="!picked || saving">{{ saving ? 'Menghubungkan…' : 'Hubungkan' }}</button>
      </div>
    </form>
  </AppModal>
</template>
