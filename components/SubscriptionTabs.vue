<script setup>
// Tab Langganan / Tagihan di halaman Langganan.
const tab = defineModel({ type: String, required: true })
const props = defineProps({ subs: { type: Number, default: 0 }, invoices: { type: Number, default: 0 } })
const tabs = computed(() => [
  { id: 'langganan', label: 'Langganan', count: props.subs },
  { id: 'tagihan', label: 'Tagihan', count: props.invoices }
])
</script>

<template>
  <div class="tab-bar" role="group" aria-label="Bagian langganan">
    <button v-for="t in tabs" :key="t.id" type="button" class="tab" :class="tab === t.id ? 'tab--active' : ''" :aria-pressed="tab === t.id" @click="tab = t.id">
      {{ t.label }}<span class="text-xs font-medium" :class="tab === t.id ? 'text-accent-500' : 'text-ink-500'">{{ t.count }}</span>
    </button>
  </div>
</template>
