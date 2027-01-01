<script setup>
import { ArrowPathIcon, ArrowRightStartOnRectangleIcon, Cog6ToothIcon, MoonIcon, SunIcon } from '@heroicons/vue/24/outline'
import { roleLabel } from '~/utils/roles.js'

const authUser = useState('authUser')
const isTechnician = computed(() => authUser.value?.role === 'technician')

const menuOpen = ref(false)
const route = useRoute()
const { isDark, set: setTheme } = useTheme()
const { failed, shown: failedShown, retrying, retry } = useLoadFailed()
// Halaman berikutnya belum siap setelah sepertiga detik: tampilkan bentuknya dulu.
const { isLoading: slowPage } = useLoadingIndicator({ throttle: 350, hideDelay: 0, resetDelay: 0 })
const navQuery = ref('')
const desktopNav = ref(null)
watch(() => route.fullPath, () => {
  menuOpen.value = false
  navQuery.value = ''
})
function openFirstMatch(nav) {
  const item = nav?.firstMatch()
  if (item) navigateTo(item.to)
}

// Beranda di HP dibuka dengan jadwal gelap, jadi bilah atasnya ikut gelap.
const darkTop = computed(() => route.path === '/' && !isTechnician.value && !menuOpen.value)
useHead({
  meta: [{ name: 'theme-color', media: '(max-width: 767px)', content: () => (darkTop.value ? (isDark.value ? '#232c33' : '#171c20') : isDark.value ? '#0e1215' : '#edf0f2') }]
})

async function logout() {
  await $fetch('/api/auth/logout', { method: 'POST' })
  authUser.value = null
  await navigateTo('/login')
}
</script>

<template>
  <div class="app-shell min-h-screen md:flex max-w-full">
    <header
      class="app-topbar print:hidden md:hidden sticky top-0 z-40 flex items-center gap-2 px-4 pt-safe min-h-topbar-safe"
      :class="darkTop ? 'app-topbar--dark bg-ink-900 text-white' : 'bg-canvas/95 text-ink-900 backdrop-blur-md'"
    >
      <NuxtLink to="/" class="flex items-center gap-2 font-semibold" aria-label="OCN, ke beranda">
        <OcnMark class="w-7 h-7" />OCN
      </NuxtLink>
      <div v-if="authUser && !isTechnician" class="ml-auto flex items-center gap-1.5 app-topbar-actions">
        <CatalogSyncBanner />
        <RemindersBanner />
      </div>
      <span v-else-if="authUser" class="ml-auto text-sm text-ink-500 truncate max-w-[10rem]">{{ authUser.username }}</span>
    </header>

    <aside class="app-sidebar hidden print:!hidden md:flex w-60 h-screen sticky top-0 shrink-0 flex-col pt-safe pb-safe">
      <NuxtLink to="/" class="app-brand px-5 pt-6 pb-2 flex items-center gap-2.5 font-semibold text-ink-900">
        <OcnMark class="w-8 h-8" />OCN
      </NuxtLink>
      <AppNavSearch v-model="navQuery" hotkey @enter="openFirstMatch(desktopNav)" />
      <div class="flex-1 overflow-y-auto min-h-0 scrollbar-sidebar">
        <AppSidebarNav ref="desktopNav" :query="navQuery" />
      </div>
      <div v-if="authUser" class="app-account shrink-0 flex items-center gap-2.5 px-5 py-4">
        <AppAvatar :name="authUser.username" />
        <div class="min-w-0 flex-1">
          <p class="text-sm font-semibold truncate leading-5">{{ authUser.username }}</p>
          <p class="text-xs text-ink-500">{{ roleLabel[authUser.role] || authUser.role }}</p>
        </div>
        <button v-if="isTechnician" type="button" class="p-1.5 rounded-lg text-ink-600 hover:bg-ink-200 hover:text-ink-900" :title="isDark ? 'Tema terang' : 'Tema gelap'" :aria-label="isDark ? 'Pakai tema terang' : 'Pakai tema gelap'" @click="setTheme(isDark ? 'terang' : 'gelap')">
          <component :is="isDark ? SunIcon : MoonIcon" class="w-5 h-5" />
        </button>
        <NuxtLink v-if="!isTechnician" to="/settings" active-class="!bg-white !text-accent-500" class="p-1.5 rounded-lg text-ink-600 hover:bg-ink-200 hover:text-ink-900" title="Pengaturan" aria-label="Pengaturan">
          <Cog6ToothIcon class="w-5 h-5" />
        </NuxtLink>
        <button class="p-1.5 -mr-1.5 rounded-lg text-ink-600 hover:bg-ink-200 hover:text-ink-900" title="Keluar" aria-label="Keluar" @click="logout">
          <ArrowRightStartOnRectangleIcon class="w-5 h-5" />
        </button>
      </div>
    </aside>

    <main class="app-main flex-1 w-full min-w-0 max-w-full px-3 pt-3 sm:px-4 md:p-6 md:pl-2 md:pt-page-safe pb-bottom-nav">
      <PageSkeleton v-if="slowPage" />
      <div v-show="!slowPage">
        <p v-if="failed && !failedShown" class="note-box mb-4 flex flex-wrap items-center gap-x-3 gap-y-2 bg-red-100 text-red-700" role="alert">
          <span class="min-w-0 flex-1">Sebagian data gagal dimuat. Data Anda tetap aman.</span>
          <button type="button" class="btn-secondary" :disabled="retrying" @click="retry"><ArrowPathIcon />{{ retrying ? 'Memuat…' : 'Coba lagi' }}</button>
        </p>
        <slot />
      </div>
    </main>

    <AppMenuSheet v-if="menuOpen" @close="menuOpen = false" @logout="logout" />
    <AppBottomNav v-model:menu-open="menuOpen" />
  </div>
</template>
