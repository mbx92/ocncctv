// Perangkat dan cara aplikasi dibuka; hanya bisa dibaca di browser, jadi diisi setelah mount.
export function useDeviceApp() {
  const isIos = ref(false)
  const isStandalone = ref(false)
  const isPhone = ref(false)
  onMounted(() => {
    const ua = navigator.userAgent || ''
    // iPad baru mengaku sebagai Mac.
    isIos.value = /iphone|ipad|ipod/i.test(ua) || (/macintosh/i.test(ua) && navigator.maxTouchPoints > 1)
    isPhone.value = window.matchMedia('(max-width: 767px)').matches
    isStandalone.value = window.matchMedia('(display-mode: standalone)').matches || window.navigator.standalone === true
  })
  return { isIos, isStandalone, isPhone }
}
