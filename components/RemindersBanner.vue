<script setup>
import { BellIcon } from '@heroicons/vue/24/outline'

const { open, trigger, panel, panelStyle, toggle, close } = useAnchoredPanel()
const { items, refreshItems } = useReminders()

function onToggle() {
  toggle()
  if (open.value) refreshItems().catch(() => [])
}

onMounted(() => {
  refreshItems().catch(() => [])
})
</script>

<template>
  <div ref="trigger" class="relative shrink-0">
    <button
      type="button"
      class="btn-secondary relative !px-2.5"
      aria-label="Pengingat"
      :aria-expanded="open"
      @click.stop="onToggle"
    >
      <BellIcon class="w-4 h-4" />
      <span
        v-if="items.length"
        class="app-bell-count absolute -top-1 -right-1 min-w-[1.05rem] h-4 px-0.5 rounded-full bg-red-600 text-white text-[10px] font-semibold leading-4 text-center"
      >
        {{ items.length > 9 ? '9+' : items.length }}
      </span>
    </button>

    <Teleport to="body">
      <div
        v-if="open"
        ref="panel"
        class="panel !border-ink-200 p-0 shadow-lg overflow-hidden overflow-y-auto"
        :style="panelStyle"
        @click.stop
      >
        <div class="px-4 pt-3 pb-2 border-b border-ink-200">
          <div class="text-sm font-semibold">Pengingat</div>
          <div class="text-xs text-ink-500">Jadwal dan tagihan hari ini</div>
        </div>
        <ul v-if="items.length" class="divide-y divide-ink-100">
          <li v-for="item in items" :key="item.id">
            <NuxtLink
              :to="item.url"
              class="block px-4 py-2.5 hover:bg-ink-50"
              @click="close"
            >
              <div class="text-sm font-medium text-ink-900">{{ item.title }}</div>
              <div class="text-xs text-ink-500 mt-0.5 break-words">{{ item.body }}</div>
            </NuxtLink>
          </li>
        </ul>
        <p v-else class="px-4 py-6 text-sm text-ink-400 text-center">Tidak ada pengingat hari ini.</p>
      </div>
    </Teleport>
  </div>
</template>
