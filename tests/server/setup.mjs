// Stub auto-import Nitro supaya util server bisa dites dengan node:test tanpa Nuxt.
globalThis.createError = (opts) => Object.assign(new Error(opts?.statusMessage || 'error'), opts)
