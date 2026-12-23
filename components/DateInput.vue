<script setup>
// Pengganti <input type="date|datetime-local|time"> bawaan browser.
// Nilai v-model tetap string seperti input native, jadi API & form lama tidak berubah:
//   type="date"     -> 'YYYY-MM-DD'
//   type="datetime" -> 'YYYY-MM-DDTHH:mm'
//   type="time"     -> 'HH:mm'
import { CalendarDaysIcon, ClockIcon, ChevronLeftIcon, ChevronRightIcon, XMarkIcon } from '@heroicons/vue/24/outline'

const props = defineProps({
  modelValue: { type: String, default: '' },
  type: { type: String, default: 'date', validator: (v) => ['date', 'datetime', 'time'].includes(v) },
  required: { type: Boolean, default: false },
  disabled: { type: Boolean, default: false },
  min: { type: String, default: '' },
  max: { type: String, default: '' },
  placeholder: { type: String, default: '' },
  minuteStep: { type: Number, default: 5 },
  defaultTime: { type: String, default: '09:00' },
  // default: bisa dikosongkan kalau tidak wajib
  clearable: { type: Boolean, default: undefined },
  id: { type: String, default: undefined }
})
const emit = defineEmits(['update:modelValue', 'change'])

const MONTHS = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember']
const MONTHS_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des']
const DAYS_SHORT = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min']

const pad = (n) => String(n).padStart(2, '0')
const toYmd = (y, m, d) => `${y}-${pad(m + 1)}-${pad(d)}`
function parseYmd(s) {
  const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(String(s || ''))
  return m ? { y: +m[1], m: +m[2] - 1, d: +m[3] } : null
}
function parseHm(s) {
  const m = /(\d{1,2}):(\d{2})/.exec(String(s || ''))
  if (!m) return null
  const h = +m[1]
  const mi = +m[2]
  return h > 23 || mi > 59 ? null : { h, mi }
}
function shiftYmd(key, days) {
  const p = parseYmd(key)
  const d = new Date(p.y, p.m, p.d + days)
  return toYmd(d.getFullYear(), d.getMonth(), d.getDate())
}

const hasDate = computed(() => props.type !== 'time')
const hasTime = computed(() => props.type !== 'date')

const datePart = computed(() => (hasDate.value && parseYmd(props.modelValue) ? String(props.modelValue).slice(0, 10) : ''))
const timePart = computed(() => {
  if (!hasTime.value) return ''
  const src = props.type === 'time' ? props.modelValue : String(props.modelValue || '').slice(10)
  const t = parseHm(src)
  return t ? `${pad(t.h)}:${pad(t.mi)}` : ''
})

const display = computed(() => {
  const parts = []
  const p = parseYmd(datePart.value)
  if (p) {
    const dow = DAYS_SHORT[(new Date(p.y, p.m, p.d).getDay() + 6) % 7]
    parts.push(`${dow}, ${p.d} ${MONTHS_SHORT[p.m]} ${p.y}`)
  }
  if (timePart.value) parts.push(timePart.value)
  return parts.join(' · ')
})

// "Sab"/"Min" pada teks field diwarnai merah
const weekendDow = computed(() => {
  const p = parseYmd(datePart.value)
  if (!p) return ''
  const i = (new Date(p.y, p.m, p.d).getDay() + 6) % 7
  return i >= 5 ? DAYS_SHORT[i] : ''
})

const placeholderText = computed(
  () => props.placeholder || { date: 'Pilih tanggal', datetime: 'Pilih tanggal & jam', time: 'Pilih jam' }[props.type]
)
const canClear = computed(() => (props.clearable === undefined ? !props.required : props.clearable))
const showClear = computed(() => canClear.value && !props.disabled && !!props.modelValue)

// ---- state popup ----
const rootEl = ref(null)
const triggerEl = ref(null)
const popEl = ref(null)
const gridEl = ref(null)
const hourCol = ref(null)
const minuteCol = ref(null)
const open = ref(false)
const mobile = ref(false)
const view = ref('days')
const cursor = ref({ y: 2000, m: 0 })
const focusKey = ref('')
const today = ref(todayStr())
const pos = ref({})

function isDisabled(key) {
  // harus boolean: string kosong '' di :disabled dianggap "disabled" oleh Vue
  return Boolean((props.min && key < props.min) || (props.max && key > props.max))
}

const cells = computed(() => {
  const { y, m } = cursor.value
  const lead = (new Date(y, m, 1).getDay() + 6) % 7
  return Array.from({ length: 42 }, (_, i) => {
    const d = new Date(y, m, 1 - lead + i)
    const key = toYmd(d.getFullYear(), d.getMonth(), d.getDate())
    return { key, day: d.getDate(), inMonth: d.getMonth() === m, weekend: i % 7 >= 5, disabled: isDisabled(key) }
  })
})

const hours = Array.from({ length: 24 }, (_, i) => pad(i))
const minutes = computed(() => {
  const step = Math.min(30, Math.max(1, props.minuteStep))
  const list = []
  for (let i = 0; i < 60; i += step) list.push(pad(i))
  const cur = timePart.value.slice(3)
  if (cur && !list.includes(cur)) list.push(cur)
  return list.sort()
})
const curHour = computed(() => timePart.value.slice(0, 2))
const curMinute = computed(() => timePart.value.slice(3))

function commit(date, time) {
  let v = ''
  if (props.type === 'date') v = date || ''
  else if (props.type === 'time') v = time || ''
  else v = date ? `${date}T${time || timePart.value || props.defaultTime}` : ''
  if (v !== props.modelValue) {
    emit('update:modelValue', v)
    emit('change', v)
  }
}

function openPicker() {
  if (props.disabled || open.value) return
  today.value = todayStr()
  const base = datePart.value || (isDisabled(today.value) ? props.min || props.max : today.value)
  const p = parseYmd(base) || parseYmd(today.value)
  cursor.value = { y: p.y, m: p.m }
  focusKey.value = toYmd(p.y, p.m, p.d)
  view.value = 'days'
  mobile.value = window.innerWidth < 640
  open.value = true
  nextTick(() => {
    updatePosition()
    scrollTimeIntoView()
    if (hasDate.value) focusDay()
    else popEl.value?.querySelector('[aria-selected="true"], button')?.focus()
  })
}

function close(returnFocus = false) {
  if (!open.value) return
  open.value = false
  if (returnFocus) nextTick(() => triggerEl.value?.focus())
}

function toggle() {
  open.value ? close() : openPicker()
}

function clear() {
  commit('', '')
  close()
}

// ---- kalender ----
function shiftMonth(delta) {
  const d = new Date(cursor.value.y, cursor.value.m + delta, 1)
  cursor.value = { y: d.getFullYear(), m: d.getMonth() }
}
function shiftYear(delta) {
  cursor.value = { ...cursor.value, y: cursor.value.y + delta }
}
function pickMonth(m) {
  cursor.value = { ...cursor.value, m }
  view.value = 'days'
  const key = toYmd(cursor.value.y, m, 1)
  focusKey.value = key
  nextTick(focusDay)
}

function selectDay(key) {
  if (isDisabled(key)) return
  focusKey.value = key
  const p = parseYmd(key)
  if (p.m !== cursor.value.m || p.y !== cursor.value.y) cursor.value = { y: p.y, m: p.m }
  commit(key, timePart.value)
  if (props.type === 'date') close(true)
}

function goToday() {
  today.value = todayStr()
  if (props.type === 'time') {
    const n = new Date()
    commit('', `${pad(n.getHours())}:${pad(n.getMinutes())}`)
    nextTick(scrollTimeIntoView)
    return
  }
  selectDay(today.value)
}

function focusDay() {
  gridEl.value?.querySelector(`[data-key="${focusKey.value}"]`)?.focus()
}

function onGridKeydown(e) {
  const moves = { ArrowLeft: -1, ArrowRight: 1, ArrowUp: -7, ArrowDown: 7 }
  let next = null
  if (e.key in moves) next = shiftYmd(focusKey.value, moves[e.key])
  else if (e.key === 'PageUp' || e.key === 'PageDown') {
    const p = parseYmd(focusKey.value)
    const d = new Date(p.y, p.m + (e.key === 'PageUp' ? -1 : 1), 1)
    const last = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate()
    next = toYmd(d.getFullYear(), d.getMonth(), Math.min(p.d, last))
  } else if (e.key === 'Home' || e.key === 'End') {
    const p = parseYmd(focusKey.value)
    const dow = (new Date(p.y, p.m, p.d).getDay() + 6) % 7
    next = shiftYmd(focusKey.value, e.key === 'Home' ? -dow : 6 - dow)
  } else if (e.key === 'Enter' || e.key === ' ') {
    e.preventDefault()
    selectDay(focusKey.value)
    return
  }
  if (!next) return
  e.preventDefault()
  focusKey.value = next
  const p = parseYmd(next)
  if (p.m !== cursor.value.m || p.y !== cursor.value.y) cursor.value = { y: p.y, m: p.m }
  nextTick(focusDay)
}

// ---- jam ----
function pickHour(h) {
  const mi = curMinute.value || '00'
  commit(datePart.value || focusKey.value || today.value, `${h}:${mi}`)
}
function pickMinute(mi) {
  const h = curHour.value || props.defaultTime.slice(0, 2)
  commit(datePart.value || focusKey.value || today.value, `${h}:${mi}`)
}
function scrollTimeIntoView() {
  for (const col of [hourCol.value, minuteCol.value]) {
    const el = col?.querySelector('[aria-selected="true"]') || (col === hourCol.value ? col?.querySelector(`[data-h="${props.defaultTime.slice(0, 2)}"]`) : null)
    if (col && el) col.scrollTop = el.offsetTop - col.clientHeight / 2 + el.offsetHeight / 2
  }
}

// ---- posisi & tutup otomatis ----
function updatePosition() {
  if (!open.value || !triggerEl.value) return
  mobile.value = window.innerWidth < 640
  if (mobile.value) return
  const r = triggerEl.value.getBoundingClientRect()
  const pw = popEl.value?.offsetWidth || 300
  const ph = popEl.value?.offsetHeight || 380
  const gap = 6
  let top = r.bottom + gap
  if (top + ph > window.innerHeight - 8 && r.top - gap - ph > 8) top = r.top - gap - ph
  const left = Math.max(8, Math.min(r.left, window.innerWidth - pw - 8))
  pos.value = { top: `${Math.max(8, top)}px`, left: `${left}px` }
}

function onDocPointer(e) {
  if (!open.value || mobile.value) return
  const t = e.target
  if (popEl.value?.contains(t) || rootEl.value?.contains(t)) return
  close()
}

watch(open, (isOpen) => {
  if (!import.meta.client) return
  const fn = isOpen ? 'addEventListener' : 'removeEventListener'
  document[fn]('pointerdown', onDocPointer, true)
  window[fn]('resize', updatePosition)
  window[fn]('scroll', updatePosition, true)
})
onBeforeUnmount(() => {
  if (!import.meta.client) return
  document.removeEventListener('pointerdown', onDocPointer, true)
  window.removeEventListener('resize', updatePosition)
  window.removeEventListener('scroll', updatePosition, true)
})

const titleLabel = computed(() => `${MONTHS[cursor.value.m]} ${cursor.value.y}`)
const dialogLabel = computed(() => ({ date: 'Pilih tanggal', datetime: 'Pilih tanggal dan jam', time: 'Pilih jam' })[props.type])
const prevDisabled = computed(() => {
  if (!props.min) return false
  const { y, m } = cursor.value
  return toYmd(y, m, 1) <= props.min.slice(0, 7) + '-01'
})
const nextDisabled = computed(() => {
  if (!props.max) return false
  const { y, m } = cursor.value
  const last = new Date(y, m + 1, 0).getDate()
  return toYmd(y, m, last) >= props.max
})
</script>

<template>
  <div ref="rootEl" class="date-input relative w-full min-w-0">
    <button
      :id="id"
      ref="triggerEl"
      type="button"
      class="input date-input__trigger"
      :class="[{ 'date-input__trigger--open': open }, showClear ? 'pr-16' : 'pr-9']"
      :disabled="disabled"
      aria-haspopup="dialog"
      :aria-expanded="open"
      @click="toggle"
      @keydown.down.prevent="openPicker"
    >
      <span v-if="display" class="truncate"><span v-if="weekendDow" class="text-red-600">{{ weekendDow }}</span>{{ weekendDow ? display.slice(weekendDow.length) : display }}</span>
      <span v-else class="truncate date-input__placeholder">{{ placeholderText }}</span>
    </button>
    <button v-if="showClear" type="button" class="date-input__clear" aria-label="Kosongkan" @click="clear">
      <XMarkIcon class="w-4 h-4" />
    </button>
    <component :is="type === 'time' ? ClockIcon : CalendarDaysIcon" class="date-input__icon" aria-hidden="true" />
    <!-- proxy agar validasi `required` bawaan form tetap jalan -->
    <input
      v-if="required"
      class="date-input__proxy"
      tabindex="-1"
      aria-hidden="true"
      :value="modelValue"
      required
      @focus="triggerEl?.focus()"
    />

    <Teleport to="body">
      <div v-if="open" class="app-overlay" :class="mobile ? 'date-pop-sheet' : ''">
        <div v-if="mobile" class="date-pop-sheet__backdrop" @click="close()" />
        <div
          ref="popEl"
          class="date-pop"
          :class="[mobile ? 'date-pop--sheet' : 'date-pop--float', type === 'datetime' && !mobile ? 'date-pop--wide' : '']"
          :style="mobile ? null : pos"
          role="dialog"
          :aria-label="dialogLabel"
          @keydown.esc.stop.prevent="close(true)"
        >
          <div v-if="mobile" class="date-pop__grabber" aria-hidden="true" />
          <div class="date-pop__body" :class="type === 'datetime' && !mobile ? 'flex' : ''">
            <!-- kalender -->
            <div v-if="hasDate" class="date-pop__cal">
              <div class="flex items-center gap-1 mb-1">
                <button
                  type="button"
                  class="date-pop__nav"
                  :aria-label="view === 'days' ? 'Bulan sebelumnya' : 'Tahun sebelumnya'"
                  :disabled="view === 'days' && prevDisabled"
                  @click="view === 'days' ? shiftMonth(-1) : shiftYear(-1)"
                >
                  <ChevronLeftIcon class="w-4 h-4" />
                </button>
                <button type="button" class="date-pop__title" :aria-live="'polite'" @click="view = view === 'days' ? 'months' : 'days'">
                  {{ view === 'days' ? titleLabel : cursor.y }}
                </button>
                <button
                  type="button"
                  class="date-pop__nav"
                  :aria-label="view === 'days' ? 'Bulan berikutnya' : 'Tahun berikutnya'"
                  :disabled="view === 'days' && nextDisabled"
                  @click="view === 'days' ? shiftMonth(1) : shiftYear(1)"
                >
                  <ChevronRightIcon class="w-4 h-4" />
                </button>
              </div>

              <template v-if="view === 'days'">
                <div class="grid grid-cols-7">
                  <span v-for="(d, i) in DAYS_SHORT" :key="d" class="date-pop__dow" :class="{ 'date-pop__dow--weekend': i >= 5 }">{{ d }}</span>
                </div>
                <div ref="gridEl" class="grid grid-cols-7 gap-0.5" role="grid" @keydown="onGridKeydown">
                  <button
                    v-for="c in cells"
                    :key="c.key"
                    type="button"
                    class="date-pop__day"
                    :class="{
                      'date-pop__day--weekend': c.weekend,
                      'date-pop__day--out': !c.inMonth,
                      'date-pop__day--today': c.key === today,
                      'date-pop__day--selected': c.key === datePart
                    }"
                    :data-key="c.key"
                    :tabindex="c.key === focusKey ? 0 : -1"
                    :disabled="c.disabled"
                    :aria-selected="c.key === datePart"
                    :aria-current="c.key === today ? 'date' : undefined"
                    @click="selectDay(c.key)"
                  >
                    {{ c.day }}
                  </button>
                </div>
              </template>
              <div v-else class="grid grid-cols-3 gap-1.5 py-1">
                <button
                  v-for="(mName, i) in MONTHS_SHORT"
                  :key="mName"
                  type="button"
                  class="date-pop__month"
                  :class="{ 'date-pop__day--selected': i === cursor.m }"
                  @click="pickMonth(i)"
                >
                  {{ mName }}
                </button>
              </div>
            </div>

            <!-- jam -->
            <div v-if="hasTime" class="date-pop__time" :class="type === 'datetime' && !mobile ? 'date-pop__time--side' : ''">
              <div class="date-pop__time-head">
                <ClockIcon class="w-3.5 h-3.5" />
                <span>Jam</span>
                <span class="ml-auto tabular-nums text-ink-900">{{ timePart || '--:--' }}</span>
              </div>
              <div class="flex gap-1 min-h-0">
                <div ref="hourCol" class="date-pop__time-col" role="listbox" aria-label="Jam">
                  <button
                    v-for="h in hours"
                    :key="h"
                    type="button"
                    class="date-pop__time-opt"
                    :class="{ 'date-pop__time-opt--selected': h === curHour }"
                    :data-h="h"
                    role="option"
                    :aria-selected="h === curHour"
                    @click="pickHour(h)"
                  >
                    {{ h }}
                  </button>
                </div>
                <div ref="minuteCol" class="date-pop__time-col" role="listbox" aria-label="Menit">
                  <button
                    v-for="mi in minutes"
                    :key="mi"
                    type="button"
                    class="date-pop__time-opt"
                    :class="{ 'date-pop__time-opt--selected': mi === curMinute }"
                    role="option"
                    :aria-selected="mi === curMinute"
                    @click="pickMinute(mi)"
                  >
                    {{ mi }}
                  </button>
                </div>
              </div>
            </div>
          </div>

          <div class="date-pop__footer">
            <button type="button" class="date-pop__link" :disabled="hasDate && isDisabled(today)" @click="goToday">
              {{ type === 'time' ? 'Sekarang' : 'Hari ini' }}
            </button>
            <button v-if="canClear && modelValue" type="button" class="date-pop__link date-pop__link--muted" @click="clear">Hapus</button>
            <button v-if="hasTime || mobile" type="button" class="date-pop__done" @click="close(true)">Selesai</button>
          </div>
        </div>
      </div>
    </Teleport>
  </div>
</template>
