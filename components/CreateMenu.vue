<script setup>
import { BanknotesIcon, CalendarDaysIcon, ClipboardDocumentListIcon, FolderIcon, PlusIcon, ShoppingCartIcon } from '@heroicons/vue/24/outline'

const { open, trigger, panel, panelStyle, toggle, close } = useAnchoredPanel()
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const items = computed(() => [
  { to: '/rab?baru=1', label: 'RAB', icon: ClipboardDocumentListIcon },
  ...(isAdmin.value ? [{ to: '/projects?baru=1', label: 'Proyek', icon: FolderIcon }] : []),
  { to: '/calendar?baru=1', label: 'Jadwal', icon: CalendarDaysIcon },
  { to: '/sales?baru=1', label: 'Penjualan', icon: ShoppingCartIcon },
  { to: '/expenses?baru=1', label: 'Pengeluaran', icon: BanknotesIcon }
])
</script>

<template>
  <div ref="trigger" class="shrink-0" @keydown.esc="close">
    <button type="button" class="btn-primary" :aria-expanded="open" @click="toggle"><PlusIcon />Buat baru</button>
    <Teleport to="body">
      <nav v-if="open" ref="panel" class="panel !border-ink-200 p-1.5 shadow-lg" :style="{ ...panelStyle, width: '13rem', left: `calc(${panelStyle.left || '0px'} + ${panelStyle.width || '13rem'} - 13rem)` }" aria-label="Buat baru">
        <NuxtLink v-for="i in items" :key="i.to" :to="i.to" class="flex h-10 items-center gap-3 rounded-panel px-3 text-sm font-medium hover:bg-ink-100" @click="close">
          <component :is="i.icon" class="w-5 h-5 text-accent-500" />{{ i.label }}
        </NuxtLink>
      </nav>
    </Teleport>
  </div>
</template>
