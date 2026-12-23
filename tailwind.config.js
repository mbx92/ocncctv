// Token warna desain baru (Figma "Sistem desain"). ink = netral, accent = biru utama.
// Warna status sengaja menimpa palet bawaan supaya semua halaman ikut satu nada.
const accent = {
  50: '#eef6fc',
  100: '#e0eefa',
  200: '#bfdff6',
  300: '#8fcbf6',
  400: '#5cb6f5',
  500: '#0870bf',
  600: '#0762a8',
  700: '#0a5d9c',
  800: '#0b4d80',
  900: '#0c3f68'
}
const green = {
  50: '#eefaf5',
  100: '#dbf2e8',
  200: '#b5e5d0',
  300: '#7fd9b6',
  400: '#3dd6a3',
  500: '#12a67a',
  600: '#0b8562',
  700: '#0a7556',
  800: '#085c44',
  900: '#064535'
}

/** @type {import('tailwindcss').Config} */
export default {
  // Angka rata (tabular) di Mona Sans memakai nol bercoret gaya kode, jadi dimatikan.
  corePlugins: { fontVariantNumeric: false },
  content: [
    './components/**/*.{js,vue}',
    './layouts/**/*.vue',
    './pages/**/*.vue',
    './app.vue'
  ],
  theme: {
    extend: {
      colors: {
        ink: {
          50: '#f4f6f8',
          100: '#edf0f2',
          200: '#dde2e6',
          300: '#c9d1d8',
          400: '#6b7782',
          500: '#5c6873',
          600: '#4c5862',
          700: '#3a434b',
          800: '#262d33',
          900: '#171c20',
          950: '#0e1215'
        },
        accent,
        sky: accent,
        green,
        emerald: green,
        teal: green,
        amber: {
          50: '#fef8e9',
          100: '#fbedd0',
          200: '#f8dca3',
          300: '#f7cb75',
          400: '#f7b84b',
          500: '#e39a1c',
          600: '#a86300',
          700: '#8f5300',
          800: '#744300',
          900: '#5a3400'
        },
        red: {
          50: '#fef3f1',
          100: '#fde5e2',
          200: '#fac6c0',
          300: '#ff9c90',
          400: '#ff7a6b',
          500: '#ff5a47',
          600: '#cf2a1c',
          700: '#b32317',
          800: '#931d13',
          900: '#751811'
        },
        violet: {
          50: '#f5f2fd',
          100: '#ece6fb',
          200: '#d8ccf7',
          300: '#b39bf5',
          500: '#7d5ad0',
          600: '#6540bf',
          700: '#5635a6'
        }
      },
      fontFamily: {
        sans: ['Mona Sans Variable', '-apple-system', 'BlinkMacSystemFont', 'Segoe UI', 'Helvetica Neue', 'Arial', 'sans-serif'],
        mono: ['ui-monospace', 'SFMono-Regular', 'Menlo', 'Consolas', 'monospace']
      },
      fontWeight: {
        bold: '650'
      },
      borderRadius: {
        // panel = kontrol & kotak di dalam kartu, card = kartu dan dialog
        panel: '0.75rem',
        card: '1.25rem'
      }
    }
  },
  plugins: []
}
