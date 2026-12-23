<script setup>
import { CheckIcon, XMarkIcon } from '@heroicons/vue/24/outline'

// Kotak gelap di bawah tengah. Satu toast saja: pesan baru menggantikan yang lama.
const { toasts, config, dismiss, pauseAll, resumeAll } = useToast()

const tones = {
  success: { bubble: 'bg-green-500 text-ink-950', bar: 'bg-green-500' },
  error: { bubble: 'bg-red-500 text-ink-950', bar: 'bg-red-500' },
  info: { bubble: 'bg-accent-400 text-ink-950', bar: 'bg-accent-400' }
}
const tone = (t) => tones[t.type] ?? tones.info
function act(toast) {
  dismiss(toast.id)
  toast.action.onClick()
}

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
        class="print:hidden fixed inset-x-0 z-[300] flex px-3 sm:px-6 pointer-events-none justify-center"
        :class="isTop ? 'top-0 pt-safe' : 'toast-above-nav bottom-0 pb-safe'"
        aria-live="polite"
      >
        <div class="w-full sm:w-[26rem]" :class="isTop ? 'mt-3' : 'mb-3 md:mb-6'">
          <Transition :name="isTop ? 'toast-top' : 'toast-bottom'" mode="out-in">
            <div
              v-if="toasts[0]"
              :key="toasts[0].id"
              :data-toast="toasts[0].type"
              role="status"
              class="pointer-events-auto relative flex overflow-hidden rounded-card bg-ink-900 text-white shadow-[0_12px_32px_-8px_rgba(14,18,21,0.45)]"
              @mouseenter="enter"
              @mouseleave="leave"
            >
              <div class="flex flex-1 min-w-0 items-center gap-3 py-3.5 pl-4 pr-1.5">
                <span
                  class="grid place-items-center w-8 h-8 shrink-0 rounded-full"
                  :class="tone(toasts[0]).bubble"
                >
                  <CheckIcon v-if="toasts[0].type === 'success'" class="w-4 h-4 stroke-[2.5]" />
                  <span v-else class="text-sm font-bold leading-none">{{ toasts[0].type === 'error' ? '!' : 'i' }}</span>
                </span>
                <div class="flex-1 min-w-0">
                  <p v-if="toasts[0].title" class="text-sm font-semibold leading-snug">{{ toasts[0].title }}</p>
                  <p class="text-sm leading-snug line-clamp-4" :class="toasts[0].title ? 'text-[#a3afb9]' : 'font-medium'">{{ toasts[0].message }}</p>
                </div>
                <button v-if="toasts[0].action" type="button" class="shrink-0 px-2 py-1.5 text-sm font-medium text-accent-400 hover:underline" @click="act(toasts[0])">{{ toasts[0].action.label }}</button>
                <button
                  type="button"
                  class="grid place-items-center w-9 h-9 shrink-0 text-[#a3afb9] hover:text-white"
                  aria-label="Tutup notifikasi"
                  @click="dismiss(toasts[0].id)"
                >
                  <XMarkIcon class="w-[18px] h-[18px]" />
                </button>
              </div>
              <span
                v-if="toasts[0].duration > 0"
                class="toast-countdown absolute inset-x-0 bottom-0 h-[3px] origin-left"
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
/* Di HP toast duduk di atas bilah menu bawah. */
@media (max-width: 767px) {
  .toast-above-nav { margin-bottom: 4rem; }
}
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
  transform: translateY(12px);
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
