<script setup>
import { CheckCircleIcon, PlusIcon } from '@heroicons/vue/24/outline'
import { customerNameKey, matchesCustomer } from '~/utils/customers.js'

// Isian pelanggan: ketik untuk memilih yang sudah ada, atau pakai ketikannya sebagai pelanggan baru.
// id kosong + nama terisi = server mencocokkan nama yang sama, atau membuat pelanggan baru.
const props = defineProps({
  name: { type: String, default: '' },
  id: { type: [Number, String], default: null },
  required: { type: Boolean, default: false },
  placeholder: { type: String, default: 'Nama orang atau usaha' }
})
const emit = defineEmits(['update:name', 'update:id'])

const { data: options, execute } = useFetch('/api/customers/options', { key: 'customer-options', lazy: true, server: false, immediate: false, default: () => [] })
onMounted(() => execute())

const open = ref(false)
const active = ref(0)
const input = ref(null)
const panel = ref(null)
const panelStyle = ref({})
const uid = useId()

const typed = computed(() => String(props.name || '').trim())
const exact = computed(() => options.value.find((c) => customerNameKey(c.name) === customerNameKey(typed.value)))
// Yang sudah dipilih tetap menampilkan semua pelanggan, supaya mudah diganti.
const matches = computed(() => {
  if (props.id) return options.value
  // Yang cocok namanya di atas yang hanya cocok alamat atau kontaknya.
  const q = customerNameKey(typed.value)
  const rank = (c) => (customerNameKey(c.name) === q ? 0 : customerNameKey(c.name).includes(q) ? 1 : 2)
  return options.value.filter((c) => matchesCustomer(c, q)).sort((a, b) => rank(a) - rank(b))
})
const canAdd = computed(() => !!typed.value && !exact.value && !props.id)
const count = computed(() => matches.value.length + (canAdd.value ? 1 : 0))
const hint = computed(() => (props.id || !typed.value || open.value ? '' : exact.value ? '' : 'Pelanggan baru'))
const info = (c) => [c.contactName, c.phone].filter(Boolean).join(', ') || c.address || ''

function place() {
  if (!open.value || !input.value) return
  const r = input.value.getBoundingClientRect()
  const view = window.visualViewport
  const bottom = view ? view.offsetTop + view.height : window.innerHeight
  const width = Math.min(Math.max(r.width, 260), window.innerWidth - 16)
  const below = bottom - r.bottom - 12
  const up = below < 180 && r.top > below
  panelStyle.value = {
    position: 'fixed',
    zIndex: 210,
    left: `${Math.max(8, Math.min(r.left, window.innerWidth - width - 8))}px`,
    width: `${width}px`,
    maxHeight: `${Math.min(320, up ? r.top - 12 : below)}px`,
    ...(up ? { bottom: `${window.innerHeight - r.top + 6}px` } : { top: `${r.bottom + 6}px` })
  }
}
async function show() {
  if (!open.value) {
    open.value = true
    active.value = Math.max(0, matches.value.findIndex((c) => c.id === props.id))
  }
  await nextTick()
  place()
}
function close() {
  if (!open.value) return
  open.value = false
  // Nama yang persis sama adalah pelanggan yang sama.
  if (!props.id && exact.value) emit('update:id', exact.value.id)
}
function type(e) {
  emit('update:name', e.target.value)
  if (props.id) emit('update:id', null)
  active.value = 0
  show()
}
function choose(i) {
  const c = matches.value[i]
  if (c) {
    emit('update:name', c.name)
    emit('update:id', c.id)
  }
  open.value = false
}
function move(dir) {
  if (!open.value) return show()
  if (count.value) active.value = (active.value + dir + count.value) % count.value
  nextTick(() => panel.value?.querySelector('[aria-selected="true"]')?.scrollIntoView({ block: 'nearest' }))
}
function enter(e) {
  if (!open.value || !count.value) return
  e.preventDefault()
  choose(active.value)
}
function escape(e) {
  if (!open.value) return
  e.stopPropagation()
  close()
}
function onPointer(e) {
  if (!input.value?.contains(e.target) && !panel.value?.contains(e.target)) close()
}
onMounted(() => {
  document.addEventListener('pointerdown', onPointer)
  window.addEventListener('scroll', place, true)
  window.addEventListener('resize', place)
  window.visualViewport?.addEventListener('resize', place)
})
onUnmounted(() => {
  document.removeEventListener('pointerdown', onPointer)
  window.removeEventListener('scroll', place, true)
  window.removeEventListener('resize', place)
  window.visualViewport?.removeEventListener('resize', place)
})
</script>

<template>
  <div>
    <div class="relative">
      <input
        ref="input" :value="name" class="input" :class="id ? 'pr-9' : ''" :required="required" :placeholder="placeholder"
        autocomplete="off" role="combobox" aria-label="Pelanggan" aria-autocomplete="list" :aria-expanded="open" :aria-controls="`${uid}-list`"
        :aria-activedescendant="open && count ? `${uid}-${active}` : undefined"
        @input="type" @focus="show" @click="show" @keydown.down.prevent="move(1)" @keydown.up.prevent="move(-1)" @keydown.enter="enter" @keydown.esc="escape" @keydown.tab="close"
      />
      <CheckCircleIcon v-if="id" class="pointer-events-none absolute right-3 top-1/2 h-4 w-4 -translate-y-1/2 text-green-600" aria-label="Pelanggan terpilih" />
    </div>
    <p v-if="hint" class="mt-1 text-xs text-ink-500">{{ hint }}</p>
    <Teleport to="body">
      <ul v-if="open && count" :id="`${uid}-list`" ref="panel" role="listbox" aria-label="Pelanggan" class="overflow-y-auto overscroll-contain rounded-panel border border-ink-200 bg-white p-1.5 shadow-lg" :style="panelStyle">
        <li v-for="(c, i) in matches" :id="`${uid}-${i}`" :key="c.id" role="option" :aria-selected="active === i" class="flex cursor-pointer items-center justify-between gap-3 rounded-lg px-3 py-2" :class="active === i ? 'bg-accent-50' : ''" @pointermove="active = i" @click="choose(i)">
          <span class="min-w-0"><span class="block text-sm font-semibold break-words">{{ c.name }}</span><span v-if="info(c)" class="block text-xs text-ink-500 break-words">{{ info(c) }}</span></span>
          <span class="shrink-0 text-xs text-ink-500">{{ c.work }}</span>
        </li>
        <li v-if="canAdd" :id="`${uid}-${matches.length}`" role="option" :aria-selected="active === matches.length" class="flex cursor-pointer items-center gap-2 rounded-lg px-3 py-2.5 text-sm font-semibold text-accent-600" :class="active === matches.length ? 'bg-accent-50' : ''" @pointermove="active = matches.length" @click="choose(matches.length)">
          <PlusIcon class="h-4 w-4 shrink-0" /><span class="min-w-0 break-words">Tambah "{{ typed }}" sebagai pelanggan baru</span>
        </li>
      </ul>
    </Teleport>
  </div>
</template>
