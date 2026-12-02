<script setup>
import { CheckIcon, XMarkIcon } from '@heroicons/vue/24/outline'

// Toast gaya baru (Penpot "12 · Tablet · Toast"): kartu putih, garis warna di kiri,
// ikon dalam lingkaran, garis sisa waktu. Satu toast saja — pesan baru menggantikan yang lama.
const { toasts, config, dismiss, pauseAll, resumeAll } = useToast()

const tones = {
  success: { accent: 'bg-green-700', bubble: 'bg-green-100 text-green-700', bar: 'bg-green-700/35' },
  error: { accent: 'bg-[#B42318]', bubble: 'bg-[#FEE4E2] text-[#B42318]', bar: 'bg-[#B42318]/35' },
  info: { accent: 'bg-accent-500', bubble: 'bg-accent-100 text-accent-500', bar: 'bg-accent-500/35' }
}
const tone = (t) => tones[t.type] ?? tones.info

const isTop = computed(() => config.position !== 'bottom')
const hovered = ref(false)

function enter() {
  hovered.value = true
  pauseAll()
}
function leave() {
  hovered.value = false
  resumeAll()
}
</script>

<template>
  <!-- ClientOnly: Teleport ke body saat SSR membuat anchor-nya tidak cocok
       waktu hydration. Toast murni interaksi klien, jadi tidak perlu dirender di server. -->
  <ClientOnly>
    <Teleport to="body">
      <div
        class="fixed inset-x-0 z-[300] flex px-3 sm:px-6 pointer-events-none justify-center sm:justify-end"
        :class="isTop ? 'top-0 pt-safe' : 'bottom-0 pb-safe'"
        aria-live="polite"
      >
        <div class="w-full sm:w-[360px]" :class="isTop ? 'mt-3' : 'mb-3'">
          <Transition :name="isTop ? 'toast-top' : 'toast-bottom'" mode="out-in">
            <div
              v-if="toasts[0]"
              :key="toasts[0].id"
              :data-toast="toasts[0].type"
              role="status"
              class="pointer-events-auto relative flex overflow-hidden rounded-lg border border-ink-100 bg-white shadow-[0_8px_24px_-4px_rgba(31,36,41,0.16),0_1px_2px_rgba(31,36,41,0.06)]"
              @mouseenter="enter"
              @mouseleave="leave"
            >
              <span class="w-1 shrink-0" :class="tone(toasts[0]).accent" />
              <div class="flex flex-1 min-w-0 items-center gap-3 py-3 pl-3 pr-1">
                <span
                  class="grid place-items-center w-[26px] h-[26px] shrink-0 rounded-full"
                  :class="tone(toasts[0]).bubble"
                >
                  <CheckIcon v-if="toasts[0].type === 'success'" class="w-4 h-4 stroke-[2.5]" />
                  <span v-else class="text-sm font-bold leading-none">{{ toasts[0].type === 'error' ? '!' : 'i' }}</span>
                </span>
                <div class="flex-1 min-w-0">
                  <p v-if="toasts[0].title" class="text-sm font-semibold text-ink-900 leading-snug">{{ toasts[0].title }}</p>
                  <p class="text-sm font-medium text-ink-900 leading-snug line-clamp-3">{{ toasts[0].message }}</p>
                </div>
                <button
                  class="grid place-items-center w-9 h-8 shrink-0 text-ink-400 hover:text-ink-700"
                  aria-label="Tutup notifikasi"
                  @click="dismiss(toasts[0].id)"
                >
                  <XMarkIcon class="w-[18px] h-[18px]" />
                </button>
              </div>
              <span
                v-if="toasts[0].duration > 0"
                class="toast-countdown absolute left-1 right-0 bottom-0 h-[3px] origin-left"
                :class="tone(toasts[0]).bar"
                :style="{ animationDuration: `${toasts[0].duration}ms`, animationPlayState: hovered ? 'paused' : 'running' }"
              />
            </div>
          </Transition>
        </div>
      </div>
    </Teleport>
  </ClientOnly>
</template>

<style scoped>
.toast-top-enter-active,
.toast-bottom-enter-active {
  transition: opacity 0.2s ease, transform 0.2s cubic-bezier(0.33, 1, 0.68, 1);
}
.toast-top-leave-active,
.toast-bottom-leave-active {
  transition: opacity 0.15s ease, transform 0.15s ease;
}
.toast-top-enter-from,
.toast-bottom-enter-from {
  opacity: 0;
  transform: translateX(16px);
}
.toast-top-leave-to,
.toast-bottom-leave-to {
  opacity: 0;
}
.toast-countdown {
  animation-name: toast-countdown;
  animation-timing-function: linear;
  animation-fill-mode: forwards;
}
@keyframes toast-countdown {
  from { transform: scaleX(1); }
  to { transform: scaleX(0); }
}
</style>
