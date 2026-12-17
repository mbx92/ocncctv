<script setup>
// Tab tautan untuk halaman yang digabung dalam satu menu (Stok, Pembelian).
defineProps({ tabs: { type: Array, required: true } })
const route = useRoute()
const { synced: catalogSynced } = useCatalogNotice()
const active = (to) => route.path === to || route.path.startsWith(`${to}/`)
</script>

<template>
  <nav class="flex gap-1 overflow-x-auto border-b border-ink-200 -mt-1" aria-label="Bagian">
    <NuxtLink
      v-for="t in tabs"
      :key="t.to"
      :to="t.to"
      class="relative px-3 py-2 text-sm whitespace-nowrap border-b-2 -mb-px"
      :class="active(t.to) ? 'border-accent-600 text-accent-700 font-medium' : 'border-transparent text-ink-500 hover:text-ink-800'"
    >
      {{ t.label }}
      <span
        v-if="t.syncDot"
        class="inline-block w-1.5 h-1.5 rounded-full align-middle ml-1"
        :class="catalogSynced ? 'bg-emerald-500' : 'bg-amber-500'"
        :title="catalogSynced ? 'Sudah di-sync' : 'Belum di-sync'"
      />
    </NuxtLink>
  </nav>
</template>
