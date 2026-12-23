<script setup>
import { ArrowRightStartOnRectangleIcon, ChevronRightIcon } from '@heroicons/vue/24/outline'
import { filterNavigation, navigationForRole, navItemActive } from '~/utils/navigation.js'
import { roleLabel } from '~/utils/roles.js'

// Halaman "Menu" di HP: semua menu dalam kartu per kelompok.
const emit = defineEmits(['close', 'logout'])
const route = useRoute()
const authUser = useState('authUser')
const query = ref('')
const groups = computed(() => filterNavigation(navigationForRole(authUser.value?.role), query.value))
const { synced } = useCatalogNotice()

let prevOverflow = ''
const onKey = (e) => { if (e.key === 'Escape') emit('close') }
onMounted(() => {
  prevOverflow = document.body.style.overflow
  document.body.style.overflow = 'hidden'
  window.addEventListener('keydown', onKey)
})
onUnmounted(() => {
  document.body.style.overflow = prevOverflow
  window.removeEventListener('keydown', onKey)
})
function openFirst() {
  const item = groups.value[0]?.items[0]
  if (item) navigateTo(item.to)
}
const rowClass = 'flex w-full items-center gap-3 py-3 text-left text-sm font-medium'
</script>

<template>
  <div class="md:hidden fixed inset-0 z-[45] overflow-y-auto overscroll-contain bg-canvas pt-safe pb-bottom-nav" role="dialog" aria-label="Menu">
    <div class="px-4 pt-5">
      <h1 class="page-title">Menu</h1>
      <p v-if="authUser" class="text-sm text-ink-500">{{ authUser.username }}, {{ roleLabel[authUser.role] || authUser.role }}</p>
    </div>
    <AppNavSearch v-model="query" @enter="openFirst" />
    <div class="px-3 pt-2 space-y-3">
      <section v-for="g in groups" :key="g.id" class="panel px-4 pt-3 pb-1">
        <h2 class="panel-title">{{ g.label }}</h2>
        <ul class="divide-y divide-ink-200">
          <li v-for="i in g.items" :key="i.to">
            <NuxtLink :to="i.to" :class="rowClass" :aria-current="navItemActive(i, route.path) ? 'page' : undefined" @click="emit('close')">
              <component :is="i.icon" class="w-5 h-5 shrink-0 text-accent-500" />
              <span class="flex-1 truncate">{{ i.label }}</span>
              <span v-if="i.syncDot && !synced" class="badge bg-amber-100 text-amber-700">Katalog belum di-sync</span>
              <ChevronRightIcon class="w-4 h-4 shrink-0 text-ink-400" />
            </NuxtLink>
          </li>
        </ul>
      </section>
      <p v-if="!groups.length" class="px-2 py-4 text-sm text-ink-500" role="status">Menu tidak ditemukan.</p>
      <section v-if="!query.trim()" class="panel p-4 space-y-3">
        <h2 class="panel-title">Tema</h2>
        <ThemePicker />
      </section>
      <section v-if="!query.trim()" class="panel px-4 py-1">
        <button type="button" :class="rowClass" @click="emit('logout')">
          <ArrowRightStartOnRectangleIcon class="w-5 h-5 shrink-0 text-accent-500" />Keluar
        </button>
      </section>
    </div>
  </div>
</template>
