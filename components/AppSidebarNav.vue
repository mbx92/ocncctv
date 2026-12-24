<script setup>
import { ChevronDownIcon } from '@heroicons/vue/24/outline'
import { filterNavigation, navigationForRole, navItemActive } from '~/utils/navigation.js'

const props = defineProps({ query: { type: String, default: '' } })
defineEmits(['navigate'])
const route = useRoute()
const authUser = useState('authUser')
const groups = computed(() => navigationForRole(authUser.value?.role))
const { synced: catalogSynced } = useCatalogNotice()
// Pengaturan sudah ada di sebelah nama akun; di daftar hanya muncul saat dicari.
const visibleGroups = computed(() => filterNavigation(groups.value, props.query).filter((g) => g.id !== 'sistem' || props.query.trim()))

function groupHasActive(group) {
  return group.items.some((item) => navItemActive(item, route.path))
}

defineExpose({ firstMatch: () => visibleGroups.value[0]?.items[0] || null })

const expanded = ref({})

watch(
  groups,
  (list) => {
    const next = { ...expanded.value }
    for (const group of list) {
      if (next[group.id] == null) next[group.id] = true
    }
    expanded.value = next
  },
  { immediate: true }
)

watch(
  () => route.path,
  () => {
    for (const group of groups.value) {
      if (groupHasActive(group)) expanded.value[group.id] = true
    }
  },
  { immediate: true }
)

function toggle(id) {
  expanded.value[id] = !expanded.value[id]
}

function linkClass(item) {
  return [
    'app-nav-link flex items-center gap-2.5 h-9 px-3 rounded-panel text-sm transition-colors',
    navItemActive(item, route.path)
      ? 'app-nav-link--active bg-white text-ink-900 font-semibold [&_svg]:text-accent-500'
      : 'text-ink-600 hover:text-ink-900 hover:bg-ink-200/60'
  ]
}
</script>

<template>
  <nav class="app-nav flex flex-col gap-1 px-4 py-2">
    <section v-for="group in visibleGroups" :key="group.id">
      <button
        v-if="group.id !== 'utama'"
        type="button"
        class="app-nav-group group/nav w-full flex items-center gap-2 px-3 pt-3 pb-1.5 text-xs text-ink-500 hover:text-ink-900"
        :aria-expanded="Boolean(query.trim()) || expanded[group.id]"
        @click="toggle(group.id)"
      >
        <span class="flex-1 text-left truncate">{{ group.label }}</span>
        <ChevronDownIcon
          class="w-3.5 h-3.5 shrink-0 transition duration-150"
          :class="query.trim() || expanded[group.id] ? 'opacity-0 group-hover/nav:opacity-100 group-focus-visible/nav:opacity-100' : '-rotate-90'"
        />
      </button>
      <div v-show="group.id === 'utama' || query.trim() || expanded[group.id]" class="flex flex-col">
        <NuxtLink v-for="item in group.items" :key="item.to" :to="item.to" :class="linkClass(item)" @click="$emit('navigate')">
          <span class="relative shrink-0">
            <component :is="item.icon" class="w-5 h-5" />
            <span
              v-if="item.syncDot"
              class="app-nav-sync-dot"
              :class="catalogSynced ? 'app-nav-sync-dot--ok' : 'app-nav-sync-dot--pending'"
              :title="catalogSynced ? 'Katalog supplier sudah di-sync' : 'Katalog supplier belum di-sync'"
            />
          </span>
          <span class="truncate flex-1">{{ item.label }}</span>
        </NuxtLink>
      </div>
    </section>
    <p v-if="!visibleGroups.length" class="px-3 py-4 text-sm text-ink-400" role="status">Menu tidak ditemukan.</p>
  </nav>
</template>
