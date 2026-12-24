<script setup>
import { ChevronUpDownIcon, CheckIcon, MagnifyingGlassIcon } from '@heroicons/vue/24/outline'

// Dropdown custom pengganti <select>. Opsi: [{ value, label, hint?, disabled? }]
// atau array string. `searchable` menampilkan kolom cari (default otomatis bila opsi > 8).
const props = defineProps({
  modelValue: { type: [String, Number, Boolean, null], default: null },
  options: { type: Array, default: () => [] },
  placeholder: { type: String, default: 'Pilih…' },
  searchable: { type: Boolean, default: undefined },
  searchPlaceholder: { type: String, default: 'Cari…' },
  emptyText: { type: String, default: 'Tidak ada hasil' },
  disabled: { type: Boolean, default: false },
  required: { type: Boolean, default: false },
  id: { type: String, default: undefined },
  // Lebar minimum panel (px); panel tidak pernah lebih sempit dari tombolnya
  panelMinWidth: { type: Number, default: 220 }
})
const emit = defineEmits(['update:modelValue', 'change'])
// class/style ke pembungkus (lebar), atribut lain (aria-label, title, dll.) ke tombol
defineOptions({ inheritAttrs: false })
const attrs = useAttrs()
const buttonAttrs = computed(() => {
  const { class: _c, style: _s, ...rest } = attrs
  return rest
})

const items = computed(() =>
  props.options.map((o) => (o !== null && typeof o === 'object' ? o : { value: o, label: String(o) }))
)
// Perbandingan longgar seperti <select v-model> bawaan: 5 == '5', null/undefined == ''
const norm = (v) => (v === null || v === undefined ? '' : String(v))
const same = (a, b) => norm(a) === norm(b)
const selected = computed(() => items.value.find((o) => same(o.value, props.modelValue)) || null)
const isSearchable = computed(() => props.searchable ?? items.value.length > 8)

const open = ref(false)
const query = ref('')
const active = ref(-1)
const trigger = ref(null)
const panel = ref(null)
const searchInput = ref(null)
const listEl = ref(null)
const panelStyle = ref({})
const uid = useId()

const filtered = computed(() => {
  const q = query.value.trim().toLowerCase()
  if (!q) return items.value
  return items.value.filter((o) => `${o.label} ${o.hint || ''}`.toLowerCase().includes(q))
})

function place() {
  if (!open.value || !trigger.value) return
  const r = trigger.value.getBoundingClientRect()
  const margin = 8
  const vw = window.innerWidth
  const vh = window.innerHeight
  const width = Math.min(Math.max(r.width, props.panelMinWidth), vw - margin * 2)
  const left = Math.min(Math.max(r.left, margin), vw - margin - width)
  const below = vh - r.bottom - margin
  const above = r.top - margin
  const want = Math.min(panel.value?.offsetHeight || 300, 320)
  const up = below < want && above > below
  const maxHeight = Math.max(160, Math.min(320, (up ? above : below) - 4))
  panelStyle.value = {
    position: 'fixed',
    left: `${Math.round(left)}px`,
    width: `${Math.round(width)}px`,
    maxHeight: `${Math.round(maxHeight)}px`,
    zIndex: 210,
    ...(up ? { bottom: `${Math.round(vh - r.top + 4)}px` } : { top: `${Math.round(r.bottom + 4)}px` })
  }
}

function firstEnabled(from = 0, dir = 1) {
  const list = filtered.value
  for (let i = from; i >= 0 && i < list.length; i += dir) if (!list[i].disabled) return i
  return -1
}

async function show() {
  if (props.disabled || open.value) return
  open.value = true
  query.value = ''
  const idx = filtered.value.findIndex((o) => same(o.value, props.modelValue))
  active.value = idx >= 0 ? idx : firstEnabled()
  await nextTick()
  place()
  await nextTick()
  place()
  if (isSearchable.value) searchInput.value?.focus()
  scrollActive()
}
function hide(refocus = true) {
  if (!open.value) return
  open.value = false
  if (refocus) trigger.value?.focus()
}
function choose(o) {
  if (!o || o.disabled) return
  if (!same(o.value, props.modelValue)) {
    emit('update:modelValue', o.value)
    emit('change', o.value)
  }
  hide()
}
function scrollActive() {
  nextTick(() => listEl.value?.querySelector('[data-active="true"]')?.scrollIntoView({ block: 'nearest' }))
}
function move(dir) {
  const list = filtered.value
  if (!list.length) return
  let i = active.value
  for (let n = 0; n < list.length; n++) {
    i = (i + dir + list.length) % list.length
    if (!list[i].disabled) break
  }
  active.value = i
  scrollActive()
}

let typed = ''
let typedAt = 0
function onKeydown(e) {
  if (!open.value) {
    if (['ArrowDown', 'ArrowUp', 'Enter', ' '].includes(e.key)) {
      e.preventDefault()
      show()
    }
    return
  }
  if (e.key === 'ArrowDown') { e.preventDefault(); move(1) }
  else if (e.key === 'ArrowUp') { e.preventDefault(); move(-1) }
  else if (e.key === 'Home') { e.preventDefault(); active.value = firstEnabled(); scrollActive() }
  else if (e.key === 'End') { e.preventDefault(); active.value = firstEnabled(filtered.value.length - 1, -1); scrollActive() }
  else if (e.key === 'Enter') { e.preventDefault(); choose(filtered.value[active.value]) }
  else if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); hide() }
  else if (e.key === 'Tab') hide(false)
  else if (!isSearchable.value && e.key.length === 1 && !e.ctrlKey && !e.metaKey) {
    // Lompat ke opsi berawalan huruf yang diketik (seperti <select> asli)
    const now = Date.now()
    typed = now - typedAt > 700 ? e.key : typed + e.key
    typedAt = now
    const i = filtered.value.findIndex((o) => !o.disabled && o.label.toLowerCase().startsWith(typed.toLowerCase()))
    if (i >= 0) { active.value = i; scrollActive() }
  }
}

watch(query, () => {
  active.value = firstEnabled()
})

function onDocPointer(e) {
  if (!open.value) return
  if (trigger.value?.contains(e.target) || panel.value?.contains(e.target)) return
  hide(false)
}
function onScroll(e) {
  if (!open.value || panel.value?.contains(e.target)) return
  place()
}
onMounted(() => {
  document.addEventListener('pointerdown', onDocPointer)
  window.addEventListener('resize', place)
  window.addEventListener('scroll', onScroll, true)
})
onUnmounted(() => {
  document.removeEventListener('pointerdown', onDocPointer)
  window.removeEventListener('resize', place)
  window.removeEventListener('scroll', onScroll, true)
})

// Beberapa pilihan wajib bisa kosong sekaligus: buka yang pertama saja, bukan bertumpuk.
function onInvalid(e) {
  const first = e.target.form?.querySelector('input:invalid, select:invalid, textarea:invalid')
  if (first && first !== e.target) return
  trigger.value?.focus()
  show()
}
</script>

<template>
  <div class="relative min-w-0" :class="attrs.class" :style="attrs.style">
    <button
      :id="id"
      ref="trigger"
      v-bind="buttonAttrs"
      type="button"
      class="app-select"
      :class="{ 'app-select--open': open }"
      :disabled="disabled"
      role="combobox"
      aria-haspopup="listbox"
      :aria-expanded="open"
      :aria-controls="`${uid}-list`"
      @click="open ? hide() : show()"
      @keydown="onKeydown"
    >
      <span class="truncate" :class="selected ? 'text-ink-900' : 'text-ink-400'">{{ selected ? selected.label : placeholder }}</span>
      <ChevronUpDownIcon class="w-4 h-4 shrink-0 text-ink-400" />
    </button>
    <!-- Validasi form bawaan untuk field wajib -->
    <input
      v-if="required"
      tabindex="-1"
      aria-hidden="true"
      class="absolute inset-x-0 bottom-0 h-px opacity-0 pointer-events-none"
      :value="selected ? 'x' : ''"
      required
      @invalid.prevent="onInvalid"
    />
    <Teleport to="body">
      <div
        v-if="open"
        ref="panel"
        class="app-select-panel"
        :style="panelStyle"
        @keydown="onKeydown"
      >
        <div v-if="isSearchable" class="p-2 border-b border-ink-100">
          <div class="relative">
            <MagnifyingGlassIcon class="w-4 h-4 text-ink-400 absolute left-2.5 top-1/2 -translate-y-1/2 pointer-events-none" />
            <input
              ref="searchInput"
              v-model="query"
              type="text"
              class="input h-9 min-h-9 pl-8 leading-9 sm:leading-9"
              :placeholder="searchPlaceholder"
              autocomplete="off"
            />
          </div>
        </div>
        <ul :id="`${uid}-list`" ref="listEl" role="listbox" class="overflow-y-auto p-1 flex-1 min-h-0">
          <li
            v-for="(o, i) in filtered"
            :key="norm(o.value)"
            role="option"
            :aria-selected="same(o.value, modelValue)"
            :aria-disabled="o.disabled || undefined"
            :data-active="i === active"
            class="app-select-option"
            :class="{
              'bg-accent-50 text-accent-900': i === active && !o.disabled,
              'opacity-40 cursor-not-allowed': o.disabled,
              'font-medium': same(o.value, modelValue)
            }"
            @pointerenter="!o.disabled && (active = i)"
            @click="choose(o)"
          >
            <span class="min-w-0 flex-1">
              <span class="block truncate">{{ o.label }}</span>
              <span v-if="o.hint" class="block truncate text-xs text-ink-500 font-normal">{{ o.hint }}</span>
            </span>
            <CheckIcon v-if="same(o.value, modelValue)" class="w-4 h-4 shrink-0 text-accent-700" />
          </li>
          <li v-if="!filtered.length" class="px-3 py-6 text-center text-sm text-ink-500">{{ emptyText }}</li>
        </ul>
      </div>
    </Teleport>
  </div>
</template>
