// Konfigurasi global toast — dipakai ToastContainer & default useToast().
export const toastConfig = {
  /** 'top' | 'bottom' */
  position: 'top',
  /** Durasi auto-dismiss default (ms) per jenis. 0 = tidak auto-dismiss. */
  duration: 3000,
  errorDuration: 5000,
  /** Lebar maksimum kontainer toast */
  maxWidthClass: 'max-w-sm'
}

// State singleton (module-level) sehingga <ToastContainer /> yang dipasang sekali
// di app.vue dan pemanggil useToast() di halaman manapun berbagi antrean yang sama.
const toasts = reactive([])
let nextId = 1

export function useToast() {
  const runtimeToast = useRuntimeConfig().public?.toast || {}
  const config = {
    position: runtimeToast.position || toastConfig.position,
    duration: runtimeToast.duration ?? toastConfig.duration,
    errorDuration: runtimeToast.errorDuration ?? toastConfig.errorDuration,
    maxWidthClass: runtimeToast.maxWidthClass || toastConfig.maxWidthClass
  }

  // Satu toast saja di layar (tanpa tumpukan): pesan baru menggantikan yang lama.
  function push(message, opts = {}) {
    const id = nextId++
    const type = opts.type || 'info'
    const duration = opts.duration ?? (type === 'error' ? config.errorDuration : config.duration)
    const toast = {
      id,
      message,
      title: opts.title || '',
      type,
      duration,
      remaining: duration,
      timer: null
    }
    for (const t of toasts.splice(0)) clearTimeout(t.timer)
    toasts.push(toast)
    if (duration > 0) resume(toast)
    return id
  }

  function resume(toast) {
    if (toast.timer != null || toast.remaining <= 0) return
    toast.startedAt = Date.now()
    toast.timer = setTimeout(() => dismiss(toast.id), toast.remaining)
  }

  function dismiss(id) {
    const idx = toasts.findIndex((t) => t.id === id)
    if (idx === -1) return
    clearTimeout(toasts[idx].timer)
    toasts.splice(idx, 1)
  }

  // Auto-dismiss dijeda sementara kursor berada di atas toast,
  // lalu dilanjutkan dengan sisa waktu yang tersimpan.
  function pauseAll() {
    const now = Date.now()
    for (const toast of toasts) {
      if (toast.timer == null) continue
      clearTimeout(toast.timer)
      toast.timer = null
      toast.remaining = Math.max(0, toast.remaining - (now - toast.startedAt))
    }
  }

  function resumeAll() {
    for (const toast of [...toasts]) {
      if (toast.remaining <= 0) dismiss(toast.id)
      else resume(toast)
    }
  }

  return {
    toasts,
    config,
    dismiss,
    push,
    pauseAll,
    resumeAll,
    success: (message, opts) => push(message, { ...opts, type: 'success' }),
    error: (message, opts) => push(message, { ...opts, type: 'error' }),
    info: (message, opts) => push(message, { ...opts, type: 'info' })
  }
}
