<script setup>
import { FolderIcon } from '@heroicons/vue/24/outline'
import { productStatusClass, productStatusLabel } from '~/utils/productStatus.js'
import { upcomingProjects } from '~/utils/technicianPortal.js'
import { BLOCK_MINUTES, minutesOf } from '~/utils/scheduleBoard.js'
import { shortDate } from '~/utils/dateText.js'

const { data, refresh, status, error } = await useFetch('/api/me/home')
const name = computed(() => data.value?.technician?.name || '')
const summary = computed(() => data.value?.summary || {})
const projects = computed(() => data.value?.projects || [])
const today = computed(() => data.value?.today || todayStr())
const todayItems = computed(() => (data.value?.schedule || []).filter((s) => s.date === today.value))
const upcoming = computed(() => upcomingProjects(projects.value).slice(0, 5))
const crewOf = (id) => (data.value?.crew?.[id] || []).filter((n) => n !== name.value)
const paidShare = computed(() => (summary.value.wageTotal > 0 ? ((summary.value.wageTotal - summary.value.unpaidTotal) / summary.value.wageTotal) * 100 : 0))

const now = ref(null)
let timer
const tick = () => { const d = new Date(); now.value = d.getHours() * 60 + d.getMinutes() }
onMounted(() => { tick(); timer = setInterval(tick, 30000) })
onUnmounted(() => clearInterval(timer))
const clock = (m) => `${String(Math.floor(m / 60)).padStart(2, '0')}.${String(m % 60).padStart(2, '0')}`

// Kartu biru: jadwal yang sedang berjalan, kalau tidak ada jadwal berikutnya hari ini.
const focus = computed(() => {
  if (now.value == null) return todayItems.value[0] || null
  return todayItems.value.find((s) => minutesOf(s.time) == null || now.value < minutesOf(s.time) + BLOCK_MINUTES) || null
})
const focusNow = computed(() => focus.value && minutesOf(focus.value.time) != null && now.value != null && now.value >= minutesOf(focus.value.time))
// Garis jam sekarang memisahkan yang sudah lewat dan yang akan datang.
const past = (s) => now.value != null && minutesOf(s.time) != null && minutesOf(s.time) <= now.value
const rest = computed(() => {
  const others = todayItems.value.filter((s) => s !== focus.value)
  const done = others.filter(past)
  return [...done, ...(now.value != null ? [{ key: 'now' }] : []), ...others.filter((s) => !past(s))]
})
const dateNote = (p) => (p.plannedStartDate ? shortDate(p.plannedStartDate, today.value) : p.status === 'in_progress' ? 'sedang dikerjakan' : 'belum dijadwalkan')
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="hidden md:block">
      <h1 class="page-title">Halo{{ name ? `, ${name}` : '' }}</h1>
      <p class="mt-0.5 text-sm text-ink-500">{{ formatDate(today) }}</p>
    </div>
    <p v-if="error" class="panel p-5 text-sm text-red-600">{{ error.data?.statusMessage || 'Data belum bisa dimuat. Coba lagi.' }}</p>

    <template v-else>
      <!-- HP: pekerjaan sekarang -->
      <section class="md:hidden bg-ink-900 text-white -mx-3 !-mt-3 px-4 pt-1 pb-5 sm:-mx-4" aria-label="Jadwal hari ini">
        <h1 class="page-title !text-white">Halo{{ name ? `, ${name}` : '' }}</h1>
        <p class="text-sm text-[#a3afb9]">{{ todayItems.length ? `${todayItems.length} pekerjaan hari ini` : 'Tidak ada jadwal hari ini' }}</p>
        <div v-if="focus" class="mt-4 rounded-card bg-accent-600 p-5">
          <div class="flex justify-between gap-3 text-sm"><span>{{ focusNow ? 'Sekarang' : 'Berikutnya' }}</span><span>{{ focus.time ? `Mulai ${focus.time.replace(':', '.')}` : 'Tanpa jam' }}</span></div>
          <h2 class="mt-3 text-2xl font-semibold leading-tight tracking-[-0.02em]">{{ focus.title }}</h2>
          <p class="mt-0.5 text-sm text-white/85">{{ focus.customer }}<template v-if="crewOf(focus.productId).length">{{ focus.customer ? ', ' : '' }}bersama {{ crewOf(focus.productId).join(', ') }}</template></p>
          <NuxtLink :to="focus.to" class="btn mt-4 w-full bg-white text-ink-900 hover:bg-ink-50"><FolderIcon />Buka proyek</NuxtLink>
        </div>
        <ul v-if="todayItems.length > 1" class="mt-4 space-y-2">
          <li v-for="s in rest" :key="s.key">
            <div v-if="s.key === 'now'" class="flex items-center gap-2 py-1" aria-label="Jam sekarang"><span class="rounded-lg bg-red-500 px-1.5 text-xs leading-5 font-medium text-ink-950">{{ clock(now) }}</span><span class="h-0.5 flex-1 bg-red-500" /></div>
            <NuxtLink v-else :to="s.to" class="flex gap-3" :class="past(s) ? 'opacity-60' : ''">
              <span class="w-10 shrink-0 pt-2.5 text-sm text-[#a3afb9]">{{ s.time ? s.time.replace(':', '.') : '–' }}</span>
              <span class="min-w-0 flex-1 rounded-panel bg-ink-800 px-3 py-2.5"><span class="block truncate text-sm font-semibold">{{ s.title }}</span><span class="block truncate text-xs text-[#a3afb9]">{{ [s.kind, s.customer].filter(Boolean).join(', ') }}</span></span>
            </NuxtLink>
          </li>
        </ul>
      </section>
      <div class="hidden md:block"><DashboardSchedule :schedule="data?.schedule || []" :today="today" :tomorrow="data?.tomorrow || ''" title="Jadwal" :calendar="false" :pending="status === 'pending'" @refresh="refresh()" /></div>

      <div class="grid grid-cols-1 gap-3 md:gap-4 lg:grid-cols-[minmax(0,1fr)_20rem] items-start">
        <section class="panel p-5 md:p-6 max-lg:order-2">
          <div class="flex items-center justify-between gap-3"><h2 class="panel-title">Berikutnya</h2><NuxtLink to="/projects" class="link-action">Semua proyek</NuxtLink></div>
          <ul v-if="upcoming.length" class="mt-1 divide-y divide-ink-200">
            <li v-for="p in upcoming" :key="p.id" class="flex items-center gap-3 py-3.5">
              <NuxtLink :to="`/projects/${p.id}`" class="min-w-0 flex-1">
                <span class="block truncate text-sm font-semibold">{{ p.name }}</span>
                <span class="block truncate text-xs text-ink-500">{{ [p.customerName, dateNote(p)].filter(Boolean).join(', ') }}</span>
              </NuxtLink>
              <span class="badge shrink-0" :class="productStatusClass(p.status)">{{ productStatusLabel[p.status] }}</span>
              <NuxtLink :to="`/projects/${p.id}`" class="btn-secondary max-md:!hidden">Buka</NuxtLink>
            </li>
          </ul>
          <p v-else class="mt-3 text-sm text-ink-500">Belum ada pekerjaan berikutnya. Proyek muncul di sini setelah namamu dicatat di upah proyek.</p>
        </section>

        <div class="space-y-3 md:space-y-4 max-lg:contents">
          <section class="panel p-5 max-lg:order-1">
            <div class="flex items-center justify-between gap-3"><h2 class="panel-title">Upah saya</h2><NuxtLink to="/wages" class="link-action">Rincian</NuxtLink></div>
            <div class="mt-3 flex items-center gap-4 md:hidden">
              <svg viewBox="0 0 76 76" class="h-[4.75rem] w-[4.75rem] shrink-0 -rotate-90" role="img" :aria-label="`${Math.round(paidShare)}% upah sudah dibayar`">
                <circle cx="38" cy="38" r="32" fill="none" stroke-width="10" class="stroke-ink-200" />
                <circle v-if="paidShare > 0" cx="38" cy="38" r="32" fill="none" stroke-width="10" class="stroke-accent-600" :stroke-dasharray="`${(201.06 * paidShare) / 100} 201.06`" />
              </svg>
              <div><p class="text-xs text-ink-500">Belum dibayar</p><p class="text-xl font-semibold tracking-[-0.015em]">{{ formatIDR(summary.unpaidTotal) }}</p><p class="text-xs text-ink-500">Sudah dibayar {{ formatIDR(summary.paidTotal) }}</p></div>
            </div>
            <dl class="mt-3 hidden space-y-2 text-sm md:block">
              <div class="flex justify-between gap-3"><dt class="text-ink-500">Belum dibayar</dt><dd class="font-semibold">{{ formatIDR(summary.unpaidTotal) }}</dd></div>
              <div class="flex justify-between gap-3"><dt class="text-ink-500">Dibayar bulan ini</dt><dd class="font-semibold">{{ formatIDR(summary.monthPaid) }}</dd></div>
            </dl>
          </section>
          <section v-if="data?.carry?.items.length" class="panel p-5 max-lg:order-3">
            <div class="flex items-center justify-between gap-3"><h2 class="panel-title">Barang dibawa</h2><NuxtLink :to="`/projects/${data.carry.id}`" class="link-action truncate">{{ data.carry.label }}</NuxtLink></div>
            <ul class="mt-1 divide-y divide-ink-200">
              <li v-for="(line, i) in data.carry.items.slice(0, 8)" :key="i" class="py-3"><span class="block text-sm font-semibold">{{ line.name }}</span><span class="block text-xs text-ink-500">{{ formatNumber(line.quantity) }} {{ line.unit }}</span></li>
            </ul>
            <NuxtLink v-if="data.carry.items.length > 8" :to="`/projects/${data.carry.id}`" class="link-action">{{ data.carry.items.length - 8 }} barang lagi</NuxtLink>
          </section>
        </div>
      </div>
    </template>
  </div>
</template>
