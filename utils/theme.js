// Pilihan tema disimpan di cookie. Halaman yang dibuka pelanggan selalu terang.
export const THEME_MODES = [
  { value: 'terang', label: 'Terang' },
  { value: 'gelap', label: 'Gelap' },
  { value: 'otomatis', label: 'Ikut perangkat' }
]
const PUBLIC_PATH = /^\/[aiqkps]\//
export const isPublicPath = (path) => PUBLIC_PATH.test(path || '')

export function themeIsDark(mode, systemDark, path = '/') {
  if (isPublicPath(path)) return false
  return mode === 'gelap' || (mode === 'otomatis' && Boolean(systemDark))
}

// Dijalankan sebelum halaman digambar supaya tidak berkedip terang dulu.
export const THEME_SCRIPT = `(function(){if(${PUBLIC_PATH}.test(location.pathname))return;var m=(document.cookie.match(/(?:^|; )ocn-tema=([a-z]+)/)||[])[1];if(m==='gelap'||(m==='otomatis'&&matchMedia('(prefers-color-scheme: dark)').matches))document.documentElement.classList.add('dark')})()`
