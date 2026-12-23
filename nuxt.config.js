import { fileURLToPath } from 'node:url'
import { THEME_SCRIPT } from './utils/theme.js'

export default defineNuxtConfig({
  compatibilityDate: '2024-11-01',
  devtools: { enabled: false },
  experimental: {
    // Nuxt 4 membuat data useFetch/useAsyncData shallowRef secara default.
    // Banyak halaman mengubah isi data hasil fetch langsung, jadi pertahankan
    // reaktivitas dalam (deep) seperti di Nuxt 3.
    defaults: {
      useAsyncData: { deep: true }
    }
  },
  // Proyek Flutter tablet tinggal di repo yang sama — jangan di-scan/watch Nuxt.
  ignore: ['tablet/**'],
  modules: ['@nuxtjs/tailwindcss', '@vite-pwa/nuxt'],
  css: ['@fontsource-variable/mona-sans/wght.css', '~/assets/css/main.css'],
  devServer: {
    host: '0.0.0.0',
    port: 3000
  },
  runtimeConfig: {
    databaseUrl: process.env.DATABASE_URL || 'postgres://mbx@localhost:5432/ocn',
    adminUsername: process.env.ADMIN_USERNAME || 'admin',
    adminPassword: process.env.ADMIN_PASSWORD || '',
    sessionSecret: process.env.SESSION_SECRET || 'dev-secret-ganti-di-env',
    minio: {
      endPoint: process.env.MINIO_ENDPOINT || 'localhost',
      port: Number(process.env.MINIO_PORT || 9000),
      useSSL: process.env.MINIO_USE_SSL === 'true',
      accessKey: process.env.MINIO_ACCESS_KEY || 'minioadmin',
      secretKey: process.env.MINIO_SECRET_KEY || 'minioadmin',
      bucket: process.env.MINIO_BUCKET || 'ocn-files'
    },
    supplierCatalog: {
      spreadsheetId: process.env.SUPPLIER_CATALOG_SPREADSHEET_ID || '1aaKkgM9NVRsdKTFhqE46lvyLZ4rsLtxcq3_ninX6ncg',
      supplierName: process.env.SUPPLIER_CATALOG_SUPPLIER_NAME || 'PL TUNAS JAYA ELEKTRONIK'
    },
    erpSync: {
      baseUrl: process.env.ERP_SYNC_BASE_URL || '',
      apiKey: process.env.ERP_SYNC_API_KEY || ''
    },
    public: {
      // Global toast UI: posisi default bawah tengah.
      toast: {
        position: 'bottom',
        duration: 3000,
        errorDuration: 5000
      }
    }
  },
  app: {
    head: {
      title: 'OCN, CCTV & Networking',
      htmlAttrs: { lang: 'id' },
      script: [{ innerHTML: THEME_SCRIPT, tagPriority: 'critical' }],
      meta: [
        {
          name: 'viewport',
          content:
            'width=device-width, initial-scale=1, maximum-scale=1, viewport-fit=cover, interactive-widget=resizes-content'
        },
        // Standalone tanpa chrome browser (Android + iOS modern)
        { name: 'mobile-web-app-capable', content: 'yes' },
        { name: 'apple-mobile-web-app-capable', content: 'yes' },
        { name: 'apple-mobile-web-app-status-bar-style', content: 'default' },
        { name: 'apple-mobile-web-app-title', content: 'OCN' }
      ],
      link: [
        // Explicit: @vite-pwa/nuxt kadang gagal inject link manifest (unhead regression)
        { rel: 'manifest', href: '/manifest.webmanifest' },
        { rel: 'icon', type: 'image/svg+xml', href: '/icon.svg?v=ocn2' },
        { rel: 'icon', type: 'image/x-icon', href: '/favicon.ico?v=ocn2', sizes: 'any' },
        { rel: 'apple-touch-icon', href: '/apple-touch-icon.png?v=ocn2' }
      ]
    }
  },
  nitro: {
    experimental: {
      tasks: true
    },
    // utils/ di root dipakai bersama client & server. Saat dev, Nitro kadang
    // meng-eksternal-kan file ini dengan path relatif yang salah
    // ("Cannot find module '/utils/…'"), jadi paksa selalu di-bundle.
    externals: {
      inline: [fileURLToPath(new URL('./utils', import.meta.url))]
    }
    // Jadwal push pengingat diatur oleh server/plugins/reminders-schedule.js
    // (07:00 WIB + berkala tiap 30 menit), bukan lewat nitro.scheduledTasks.
  },
  pwa: {
    // @vite-pwa/nuxt v2: service worker sendiri yang meng-import workbox
    // harus di-bundle lewat strategi buildSW (dulu injectManifest + srcDir).
    strategies: 'buildSW',
    filename: 'sw.js',
    // 'prompt': pengguna menyimpan pekerjaannya dulu, baru memuat ulang (PwaPrompt.vue).
    registerType: 'prompt',
    injectRegister: 'auto',
    buildSW: {
      swSrc: 'service-worker/sw.js',
      globPatterns: ['**/*.{js,css,html,png,svg,ico,woff2}']
    },
    manifest: {
      name: 'OCN, CCTV & Networking',
      short_name: 'OCN',
      description: 'Pencatatan RAB, Proyek, dan penjualan CCTV & Networking',
      theme_color: '#edf0f2',
      background_color: '#edf0f2',
      display: 'standalone',
      display_override: ['standalone', 'browser'],
      orientation: 'any',
      start_url: '/',
      scope: '/',
      lang: 'id',
      id: '/',
      icons: [
        { src: '/pwa-192x192.png', sizes: '192x192', type: 'image/png', purpose: 'any' },
        { src: '/pwa-512x512.png', sizes: '512x512', type: 'image/png', purpose: 'any' },
        { src: '/pwa-512x512.png', sizes: '512x512', type: 'image/png', purpose: 'maskable' }
      ]
    },
    client: {
      installPrompt: true,
      periodicSyncForUpdates: 300
    },
    devOptions: {
      enabled: false
    }
  }
})
