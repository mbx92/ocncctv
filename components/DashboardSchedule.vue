<script setup>
import { ArrowPathIcon, CalendarDaysIcon } from '@heroicons/vue/24/outline'
import { BLOCK_MINUTES, NO_TECHNICIAN, minutesOf, scheduleBoard } from '~/utils/scheduleBoard.js'

const props = defineProps({
  schedule: { type: Array, default: () => [] },
  today: { type: String, required: true },
  tomorrow: { type: String, required: true },
  title: { type: String, required: true },
  pending: { type: Boolean, default: false },
  // Teknisi tidak punya halaman kalender.
  calendar: { type: Boolean, default: true }
})
defineEmits(['refresh'])

const day = ref('today')
const items = computed(() => props.schedule.filter((s) => s.date === (day.value === 'today' ? props.today : props.tomorrow)))
const board = computed(() => scheduleBoard(items.value))

// Jam berjalan hanya diketahui di perangkat, jadi garis merah muncul setelah halaman hidup.
const now = ref(null)
let timer
function tick() {
  const d = new Date()
  now.value = d.getHours() * 60 + d.getMinutes()
}
onMounted(() => {
  tick()
  timer = setInterval(tick, 30000)
})
onUnmounted(() => clearInterval(timer))
const nowShown = computed(() => day.value === 'today' && now.value != null && now.value >= board.value.start && now.value <= board.value.end)
const nowLeft = computed(() => ((now.value - board.value.start) / (board.value.end - board.value.start)) * 100)
const clock = (m) => `${String(Math.floor(m / 60)).padStart(2, '0')}.${String(m % 60).padStart(2, '0')}`
const isNow = (item) => {
  const from = minutesOf(item.time)
  return day.value === 'today' && now.value != null && from != null && from <= now.value && now.value < from + BLOCK_MINUTES
}
const info = computed(() => (items.value.length ? `${items.value.length} jadwal` : 'Tidak ada jadwal'))

// Daftar HP: garis "sekarang" disisipkan di antara jadwal.
const phoneAll = ref(false)
const phoneRows = computed(() => {
  const rows = items.value.map((item) => ({ key: item.key, item }))
  if (nowShown.value && rows.length) {
    const at = rows.findIndex((r) => minutesOf(r.item.time) == null || minutesOf(r.item.time) > now.value)
    rows.splice(at < 0 ? rows.length : at, 0, { key: 'now' })
  }
  return rows
})
const phoneShown = computed(() => (phoneAll.value ? phoneRows.value : phoneRows.value.slice(0, 5)))
const phoneHidden = computed(() => phoneRows.value.slice(5).filter((r) => r.item).length)
watch(day, () => { phoneAll.value = false })
</script>

<template>
  <section class="bg-ink-900 text-white -mx-3 !-mt-3 px-4 pt-1 pb-5 sm:-mx-4 md:mx-0 md:!mt-4 md:p-6 md:rounded-card" aria-label="Jadwal">
    <div class="flex flex-wrap items-center gap-x-3 gap-y-3">
      <div class="min-w-0 flex-1">
        <h1 class="page-title !text-white md:hidden">{{ title }}</h1>
        <div class="md:flex md:items-baseline md:gap-3">
          <h2 class="hidden md:block panel-title !text-white">Jadwal {{ day === 'today' ? 'hari ini' : 'besok' }}</h2>
          <p class="text-sm text-[#a3afb9]"><span class="md:hidden">{{ day === 'today' ? 'Hari ini' : 'Besok' }}: </span>{{ info }}</p>
        </div>
      </div>
      <button type="button" class="btn-night md:!hidden !px-2.5" aria-label="Muat ulang" :disabled="pending" @click="$emit('refresh')"><ArrowPathIcon :class="pending ? 'animate-spin' : ''" /></button>
      <button type="button" class="btn-night" @click="day = day === 'today' ? 'tomorrow' : 'today'">{{ day === 'today' ? 'Besok' : 'Hari ini' }}</button>
      <NuxtLink v-if="calendar" to="/calendar" class="btn-night !hidden md:!inline-flex"><CalendarDaysIcon />Buka kalender</NuxtLink>
    </div>

    <!-- HP: daftar menurut jam -->
    <div class="md:hidden mt-4">
      <ul v-if="items.length" class="space-y-2">
        <li v-for="r in phoneShown" :key="r.key">
          <div v-if="!r.item" class="flex items-center gap-2" aria-label="Sekarang">
            <span class="rounded-lg bg-red-500 px-1.5 text-xs leading-5 font-medium tabular-nums text-ink-950">{{ clock(now) }}</span><span class="h-0.5 flex-1 bg-red-500" />
          </div>
          <NuxtLink v-else :to="r.item.to" class="flex gap-3">
            <span class="w-10 shrink-0 pt-2.5 text-sm tabular-nums text-[#a3afb9]">{{ r.item.time ? r.item.time.replace(':', '.') : '–' }}</span>
            <span class="flex min-w-0 flex-1 items-center gap-2 rounded-panel px-3 py-2.5" :class="isNow(r.item) ? 'bg-accent-500' : 'bg-ink-800'">
              <span class="min-w-0 flex-1">
                <span class="block truncate text-sm font-semibold">{{ r.item.title }}</span>
                <span class="block truncate text-xs" :class="isNow(r.item) ? 'text-white/85' : 'text-[#a3afb9]'">{{ [r.item.kind, r.item.customer].filter(Boolean).join(', ') }}</span>
              </span>
              <AppAvatar v-for="t in r.item.technicians.slice(0, 2)" :key="t" :name="t" class="!bg-ink-900 ring-1 ring-white/50" />
            </span>
          </NuxtLink>
        </li>
      </ul>
      <button v-if="!phoneAll && phoneHidden" type="button" class="btn-night mt-3 w-full" @click="phoneAll = true">Lihat {{ phoneHidden }} jadwal lagi</button>
      <NuxtLink v-else-if="calendar" to="/calendar" class="btn-night mt-3 w-full"><CalendarDaysIcon />Buka kalender</NuxtLink>
    </div>

    <!-- Layar lebar: garis jam per teknisi -->
    <div class="hidden md:block">
      <div v-if="board.lanes.length" class="mt-5 grid grid-cols-[7.5rem_minmax(0,1fr)] lg:grid-cols-[9rem_minmax(0,1fr)]">
        <span />
        <div class="relative h-7 text-xs tabular-nums text-[#a3afb9]" aria-hidden="true">
          <span
            v-for="(h, i) in board.hours"
            :key="h"
            class="absolute top-0"
            :class="i === board.hours.length - 1 ? '-translate-x-full' : i ? '-translate-x-1/2' : ''"
            :style="{ left: `${(i / (board.hours.length - 1)) * 100}%` }"
          >{{ clock(h * 60) }}</span>
          <span v-if="nowShown" class="absolute -top-0.5 z-10 -translate-x-1/2 rounded-lg bg-red-500 px-2 leading-5 font-medium text-ink-950" :style="{ left: `${nowLeft}%` }">{{ clock(now) }}</span>
        </div>
        <template v-for="lane in board.lanes" :key="lane.name">
          <div class="flex items-center gap-2.5 pr-3 pb-2 min-w-0">
            <AppAvatar v-if="lane.name !== NO_TECHNICIAN" :name="lane.name" class="ring-1 ring-white/50" />
            <span class="truncate text-sm font-medium" :class="lane.name === NO_TECHNICIAN ? 'text-[#a3afb9] whitespace-normal text-xs' : ''">{{ lane.name }}</span>
          </div>
          <div class="relative pb-2">
            <div class="relative rounded-panel bg-ink-800" :style="{ height: `${lane.rows * 44 + 8}px` }">
              <NuxtLink
                v-for="b in lane.blocks"
                :key="b.item.key"
                :to="b.item.to"
                class="absolute h-10 overflow-hidden rounded-lg px-2.5 py-1 text-xs leading-4 hover:z-10 hover:brightness-125"
                :class="isNow(b.item) ? 'bg-accent-500' : 'bg-ink-700'"
                :style="{ left: `calc(${b.left}% + 4px)`, width: `calc(${b.width}% - 8px)`, top: `${b.row * 44 + 6}px` }"
                :title="[b.item.time.replace(':', '.'), b.item.title, b.item.kind, b.item.customer].filter(Boolean).join(', ')"
              >
                <span class="block truncate font-medium">{{ b.item.title }}</span>
                <span class="block truncate" :class="isNow(b.item) ? 'text-white/85' : 'text-[#c3ccd3]'">{{ b.item.time.replace(':', '.') }} {{ b.item.customer }}</span>
              </NuxtLink>
            </div>
            <span v-if="nowShown" class="pointer-events-none absolute inset-y-0 -top-2 w-0.5 -translate-x-1/2 bg-red-500" :style="{ left: `${nowLeft}%` }" aria-hidden="true" />
          </div>
        </template>
      </div>
      <p v-else-if="!board.untimed.length" class="mt-4 rounded-panel bg-ink-800 px-4 py-5 text-sm text-[#c3ccd3]">Tidak ada jadwal {{ day === 'today' ? 'hari ini' : 'besok' }}.{{ calendar ? ' Tambahkan lewat kalender.' : '' }}</p>
      <div v-if="board.untimed.length" class="mt-3 flex flex-wrap items-center gap-2 text-sm">
        <span class="text-[#a3afb9]">Tanpa jam</span>
        <NuxtLink v-for="i in board.untimed" :key="i.key" :to="i.to" class="max-w-xs truncate rounded-lg bg-ink-700 px-2.5 py-1 hover:brightness-125">{{ i.title }}<span v-if="i.customer" class="text-[#c3ccd3]">, {{ i.customer }}</span></NuxtLink>
      </div>
    </div>
  </section>
</template>
