<script setup>
import { EllipsisHorizontalIcon } from '@heroicons/vue/24/outline'
import { bottomNavForRole, navItemActive } from '~/utils/navigation.js'

// Bilah menu bawah di HP. Disembunyikan saat mengetik supaya tidak naik di atas keyboard.
const menuOpen = defineModel('menuOpen', { type: Boolean, default: false })
const route = useRoute()
const authUser = useState('authUser')
const items = computed(() => bottomNavForRole(authUser.value?.role))
const typing = ref(false)

const isField = (el) => el instanceof HTMLElement && el.matches('textarea, select, input:not([type=checkbox], [type=radio], [type=file], [type=range], [readonly])')
const onIn = (e) => { typing.value = isField(e.target) }
const onOut = () => { typing.value = false }
onMounted(() => {
  document.addEventListener('focusin', onIn)
  document.addEventListener('focusout', onOut)
})
onUnmounted(() => {
  document.removeEventListener('focusin', onIn)
  document.removeEventListener('focusout', onOut)
})
const itemClass = (on) => ['flex-1 min-w-0 flex flex-col items-center justify-center gap-1 text-xs font-medium touch-manipulation', on ? 'text-accent-500' : 'text-ink-600']
</script>

<template>
  <nav v-show="!typing" class="md:hidden fixed inset-x-0 bottom-0 z-50 bg-white border-t border-ink-200 pb-safe print:hidden" aria-label="Menu utama">
    <div class="flex h-16 px-1">
      <NuxtLink
        v-for="i in items"
        :key="i.to"
        :to="i.to"
        :class="itemClass(!menuOpen && navItemActive(i, route.path))"
        @click="menuOpen = false"
      >
        <component :is="i.icon" class="w-6 h-6" /><span class="truncate max-w-full">{{ i.label }}</span>
      </NuxtLink>
      <button type="button" :class="itemClass(menuOpen)" :aria-expanded="menuOpen" @click="menuOpen = !menuOpen">
        <EllipsisHorizontalIcon class="w-6 h-6" />Menu
      </button>
    </div>
  </nav>
</template>
