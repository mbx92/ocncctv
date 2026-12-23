import plugin from 'tailwindcss/plugin.js'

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

const ink = {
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
}
const amber = {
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
}
const red = {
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
}
const violet = {
  50: '#f5f2fd',
  100: '#ece6fb',
  200: '#d8ccf7',
  300: '#b39bf5',
  500: '#7d5ad0',
  600: '#6540bf',
  700: '#5635a6'
}

// Tema gelap. Warna dipisah menurut pemakaiannya, karena satu tingkat warna berubah berbeda
// sebagai latar (b), tulisan (t), dan garis (l). Yang tidak ditulis di sini tidak berubah.
const PALETTE = { ink, accent, green, amber, red, violet }
const lightText = (hex, bright = hex) => ({ 500: hex, 600: hex, 700: hex, 800: bright, 900: bright })
const tint = {
  accent: { 50: '#102a3e', 100: '#12324a', 200: '#17425f' },
  green: { 50: '#10302a', 100: '#123a30', 200: '#174b3e' },
  amber: { 50: '#33270f', 100: '#3d2e12', 200: '#54401a' },
  red: { 50: '#38191a', 100: '#45201c', 200: '#5e2a24' },
  violet: { 50: '#261f42', 100: '#2e2550', 200: '#3d3168' }
}
const DARK = {
  b: {
    ...tint,
    green: { ...tint.green, 600: '#3dd6a3', 700: '#3dd6a3' },
    ink: { 50: '#20272d', 100: '#262f36', 200: '#303b43', 300: '#47535d', 400: '#5f6c77', 500: '#8d9aa5', 700: '#47535d', 800: '#303b43', 900: '#232c33' }
  },
  t: {
    ink: { 100: '#2c353c', 200: '#47535d', 300: '#5f6c77', 400: '#8d9aa5', 500: '#98a5b0', 600: '#b4bfc8', 700: '#c9d1d8', 800: '#dde2e6', 900: '#f2f5f7', 950: '#f2f5f7' },
    accent: lightText('#5cb6f5', '#8fcbf6'),
    green: lightText('#3dd6a3'),
    amber: lightText('#f7b84b'),
    red: lightText('#ff7a6b'),
    violet: lightText('#b39bf5')
  },
  l: { ...tint, ink: { 100: '#262f36', 200: '#2c353c', 300: '#47535d', 400: '#5f6c77' } }
}
const SURFACE = { light: '#ffffff', dark: '#181e23' }
const CANVAS = { light: ink[100], dark: ink[950] }

const triple = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16)).join(' ')
const vars = (get) => {
  const out = {}
  for (const use of ['b', 't', 'l']) {
    for (const [name, shades] of Object.entries(PALETTE)) {
      for (const shade of Object.keys(shades)) {
        const hex = get(use, name, shade)
        if (hex) out[`--${use}-${name}-${shade}`] = triple(hex)
      }
    }
  }
  return out
}
const lightVars = vars((use, name, shade) => PALETTE[name][shade])
const darkVars = vars((use, name, shade) => DARK[use][name]?.[shade])
const surface = (mode) => ({ '--surface': triple(SURFACE[mode]), '--canvas': triple(CANVAS[mode]) })

const shades = (use) => {
  const group = (name) => Object.fromEntries(Object.keys(PALETTE[name]).map((k) => [k, `rgb(var(--${use}-${name}-${k}) / <alpha-value>)`]))
  const c = Object.fromEntries(Object.keys(PALETTE).map((name) => [name, group(name)]))
  return { ...c, sky: c.accent, emerald: c.green, teal: c.green }
}
const SURFACE_COLORS = { white: 'rgb(var(--surface) / <alpha-value>)', canvas: 'rgb(var(--canvas) / <alpha-value>)' }

/** @type {import('tailwindcss').Config} */
export default {
  darkMode: 'selector',
  // Angka rata (tabular) di Mona Sans memakai nol bercoret gaya kode, jadi dimatikan.
  corePlugins: { fontVariantNumeric: false },
  content: [
    './components/**/*.{js,vue}',
    './layouts/**/*.vue',
    './pages/**/*.vue',
    './app.vue',
    './error.vue',
    './plugins/**/*.js'
  ],
  theme: {
    extend: {
      colors: shades('b'),
      backgroundColor: SURFACE_COLORS,
      textColor: shades('t'),
      placeholderColor: shades('t'),
      stroke: shades('t'),
      borderColor: { ...shades('l'), white: SURFACE_COLORS.white },
      divideColor: shades('l'),
      ringColor: { ...shades('l'), white: SURFACE_COLORS.white },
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
  plugins: [
    plugin(({ addBase }) => {
      addBase({
        ':root': { ...lightVars, ...surface('light') },
        // Cetakan selalu terang.
        '@media not print': {
          '.dark': { ...darkVars, ...surface('dark'), colorScheme: 'dark' },
          // Panel yang memang gelap di kedua tema: isinya memakai warna yang sama dengan tema terang.
          '.dark :is(.panel-dark, .bg-ink-900, .bg-ink-800, .btn-night)': {
            ...lightVars,
            ...surface('light'),
            '--b-ink-900': triple(DARK.b.ink[900]),
            '--b-ink-800': triple(DARK.b.ink[800]),
            '--b-ink-700': triple(DARK.b.ink[700])
          }
        }
      })
    })
  ]
}
