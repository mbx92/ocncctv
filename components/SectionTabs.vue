<script setup>
// Tab tautan untuk halaman yang digabung dalam satu menu (Stok, Pembelian).
defineProps({ tabs: { type: Array, required: true } })
const route = useRoute()
const { synced: catalogSynced } = useCatalogNotice()
const active = (to) => route.path === to || route.path.startsWith(`${to}/`)
// Di HP tab aktif bisa berada di luar layar.
const bar = ref(null)
onMounted(() => {
  const el = bar.value?.querySelector('.tab--active')
  if (el) bar.value.scrollLeft = el.offsetLeft + el.offsetWidth - bar.value.clientWidth + 4
})
</script>

<template>
  <nav ref="bar" class="tab-bar relative" aria-label="Bagian">
    <NuxtLink
      v-for="t in tabs"
      :key="t.to"
      :to="t.to"
      class="tab"
      :class="active(t.to) ? 'tab--active' : ''"
    >
      {{ t.label }}
      <span v-if="t.count != null" class="text-xs font-medium" :class="active(t.to) ? 'text-accent-500' : 'text-ink-500'">{{ t.count }}</span>
      <span
        v-if="t.syncDot"
        class="inline-block w-1.5 h-1.5 rounded-full"
        :class="catalogSynced ? 'bg-emerald-500' : 'bg-amber-500'"
        :title="catalogSynced ? 'Sudah di-sync' : 'Belum di-sync'"
      />
    </NuxtLink>
  </nav>
</template>
