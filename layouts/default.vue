<script setup>
import { UserIcon, Bars3Icon, XMarkIcon, ArrowRightStartOnRectangleIcon } from '@heroicons/vue/24/outline'
import { roleLabel } from '~/utils/roles.js'

const { theme } = useTheme()
const authUser = useState('authUser')
const isAdmin = computed(() => authUser.value?.role === 'admin')

const drawerOpen = ref(false)
const route = useRoute()
const navQuery = ref('')
const desktopNav = ref(null)
const mobileNav = ref(null)
watch(() => route.fullPath, () => {
  drawerOpen.value = false
  navQuery.value = ''
})
function openFirstMatch(nav) {
  const item = nav?.firstMatch()
  if (item) navigateTo(item.to)
}
watch(drawerOpen, (open) => {
  if (import.meta.client) document.body.style.overflow = open ? 'hidden' : ''
})
onUnmounted(() => {
  if (import.meta.client) document.body.style.overflow = ''
})

async function logout() {
  await $fetch('/api/auth/logout', { method: 'POST' })
  authUser.value = null
  await navigateTo('/login')
}
</script>

<template>
  <NetworkingWorkspace v-if="theme === 'professional'"><slot /></NetworkingWorkspace>
  <div v-else class="app-shell min-h-screen md:flex max-w-full">
    <header
      class="app-topbar md:hidden sticky top-0 z-40 flex items-center gap-2 px-3 pt-safe min-h-topbar-safe bg-ink-900 text-ink-100 border-b border-ink-700"
    >
      <button class="p-2 -ml-2 rounded hover:bg-ink-800" aria-label="Buka menu" @click="drawerOpen = true">
        <Bars3Icon class="w-6 h-6" />
      </button>
      <img src="/logo-mark.png" alt="" class="w-6 h-6 object-contain" />
      <span class="font-bold tracking-wide">OCN</span>
      <div v-if="authUser && authUser.role !== 'technician'" class="ml-auto flex items-center gap-1.5 app-topbar-actions">
        <CatalogSyncBanner />
        <RemindersBanner />
      </div>
      <span v-else-if="authUser" class="ml-auto text-xs text-ink-400 truncate max-w-[8rem]">{{ authUser.username }}</span>
    </header>

    <Teleport to="body">
      <div v-if="drawerOpen" class="md:hidden fixed inset-0 z-50 flex">
        <div class="absolute inset-0 bg-ink-950/60" @click="drawerOpen = false"></div>
        <aside class="app-sidebar relative bg-ink-900 text-ink-100 w-72 max-w-[85vw] h-full flex flex-col pt-safe pb-safe">
          <div class="app-brand px-4 py-4 flex items-center gap-2 border-b border-ink-700">
            <img src="/logo-mark.png" alt="" class="w-6 h-6 object-contain" />
            <span class="font-bold tracking-wide">OCN</span>
            <button class="ml-auto p-1 rounded hover:bg-ink-800" aria-label="Tutup menu" @click="drawerOpen = false">
              <XMarkIcon class="w-5 h-5" />
            </button>
          </div>
          <AppNavSearch v-model="navQuery" @enter="openFirstMatch(mobileNav)" />
          <div class="flex-1 overflow-y-auto scrollbar-sidebar">
            <AppSidebarNav ref="mobileNav" :query="navQuery" />
          </div>
          <div class="app-account border-t border-ink-700">
            <div v-if="authUser" class="flex items-center gap-3 px-4 py-3">
              <div
                class="w-9 h-9 shrink-0 rounded-full bg-ink-800 border border-ink-700 flex items-center justify-center text-ink-300"
              >
                <UserIcon class="w-5 h-5" />
              </div>
              <div class="min-w-0 flex-1">
                <p class="text-sm font-medium text-ink-100 truncate">{{ authUser.username }}</p>
                <span
                  class="badge text-[10px] mt-0.5"
                  :class="isAdmin ? 'bg-accent-500/20 text-accent-300' : 'bg-ink-700 text-ink-300'"
                >
                  {{ roleLabel[authUser.role] || authUser.role }}
                </span>
              </div>
              <button
                class="shrink-0 inline-flex items-center gap-1.5 px-2 py-1.5 rounded text-xs text-ink-300 hover:text-white hover:bg-ink-800 transition-colors"
                title="Keluar"
                @click="logout"
              >
                <ArrowRightStartOnRectangleIcon class="w-5 h-5" />
                <span class="hidden sm:inline">Keluar</span>
              </button>
            </div>
          </div>
        </aside>
      </div>
    </Teleport>

    <aside class="app-sidebar app-sidebar--desktop hidden md:flex bg-ink-900 text-ink-100 w-56 h-screen sticky top-0 shrink-0 flex-col pt-safe pb-safe">
      <div class="app-brand px-4 py-4 flex items-center gap-2 border-b border-ink-700">
        <img src="/logo-mark.png" alt="" class="w-6 h-6 object-contain" />
        <span class="font-bold tracking-wide">OCN</span>
        <span class="text-[10px] uppercase tracking-widest text-ink-400 ml-auto">Workshop</span>
      </div>
      <AppNavSearch v-model="navQuery" hotkey @enter="openFirstMatch(desktopNav)" />
      <div class="flex-1 overflow-y-auto min-h-0 scrollbar-sidebar">
        <AppSidebarNav ref="desktopNav" :query="navQuery" />
      </div>
      <div class="app-account shrink-0 bg-ink-900 border-t border-ink-700">
        <div v-if="authUser" class="flex items-center gap-2 px-3 py-3">
          <div
            class="w-9 h-9 shrink-0 rounded-full bg-ink-800 border border-ink-700 flex items-center justify-center text-ink-300"
          >
            <UserIcon class="w-5 h-5" />
          </div>
          <div class="min-w-0 flex-1">
            <p class="text-sm font-medium text-ink-100 truncate">{{ authUser.username }}</p>
            <span
              class="badge text-[10px] mt-0.5"
              :class="isAdmin ? 'bg-accent-500/20 text-accent-300' : 'bg-ink-700 text-ink-300'"
            >
              {{ roleLabel[authUser.role] || authUser.role }}
            </span>
          </div>
          <button
            class="shrink-0 p-1.5 rounded text-ink-300 hover:text-white hover:bg-ink-800 transition-colors"
            title="Keluar"
            @click="logout"
          >
            <ArrowRightStartOnRectangleIcon class="w-5 h-5" />
          </button>
        </div>
      </div>
    </aside>

    <main class="app-main flex-1 w-full min-w-0 max-w-full p-3 sm:p-4 md:p-6 pb-safe">
      <slot />
    </main>
  </div>
</template>
