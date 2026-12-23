<script setup>
import { EllipsisHorizontalIcon } from '@heroicons/vue/24/outline'
import { NuxtLink } from '#components'

// Tombol "…" dengan daftar aksi. Item: { label, icon?, to?, href?, danger?, disabled?, hint?, onClick? }
const props = defineProps({
  items: { type: Array, default: () => [] },
  label: { type: String, default: 'Aksi lain' }
})
const { open, trigger, panel, panelStyle, toggle, close } = useAnchoredPanel()
const shown = computed(() => props.items.filter(Boolean))
const boxStyle = computed(() => {
  const { left = '0px', width = '14rem', ...rest } = panelStyle.value
  return { ...rest, width: '14rem', left: `max(12px, calc(${left} + ${width} - 14rem))` }
})
function pick(item) {
  close()
  item.onClick?.()
}
watch(open, async (v) => {
  if (!v) return
  await nextTick()
  panel.value?.querySelector('a, button:not(:disabled)')?.focus({ preventScroll: true })
})
function escape() {
  close()
  trigger.value?.querySelector('button')?.focus()
}
function move(dir) {
  const list = [...(panel.value?.querySelectorAll('a, button:not(:disabled)') || [])]
  const i = list.indexOf(document.activeElement)
  list[(i + dir + list.length) % list.length]?.focus()
}
</script>

<template>
  <div v-if="shown.length" ref="trigger" class="inline-block shrink-0" @keydown.esc="escape">
    <slot name="trigger" :toggle="toggle" :open="open">
      <button type="button" class="grid place-items-center w-9 h-9 rounded-lg text-ink-600 hover:bg-ink-100 hover:text-ink-900 touch-manipulation" :aria-label="label" :title="label" aria-haspopup="menu" :aria-expanded="open" @click.stop.prevent="toggle">
        <EllipsisHorizontalIcon class="w-5 h-5" />
      </button>
    </slot>
    <Teleport to="body">
      <div v-if="open" ref="panel" role="menu" class="panel !border-ink-200 p-1.5 shadow-lg overflow-y-auto" :style="boxStyle" @keydown.esc="escape" @keydown.down.prevent="move(1)" @keydown.up.prevent="move(-1)">
        <component
          :is="item.to ? NuxtLink : 'button'"
          v-for="item in shown"
          :key="item.label"
          role="menuitem"
          v-bind="item.to ? { to: item.to } : { type: 'button', disabled: item.disabled }"
          class="flex w-full min-h-10 items-center gap-3 rounded-panel px-3 py-2 text-left text-sm font-medium focus:outline-none focus-visible:bg-ink-100 disabled:opacity-40 disabled:cursor-not-allowed"
          :class="item.danger ? 'text-red-600 hover:bg-red-50' : 'text-ink-900 hover:bg-ink-100'"
          @click="pick(item)"
        >
          <component :is="item.icon" v-if="item.icon" class="w-5 h-5 shrink-0" :class="item.danger ? '' : 'text-ink-500'" />
          <span class="min-w-0">{{ item.label }}<span v-if="item.hint" class="block text-xs font-normal text-ink-500">{{ item.hint }}</span></span>
        </component>
      </div>
    </Teleport>
  </div>
</template>
