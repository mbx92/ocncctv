// Nyalakan, restart, atau hentikan aplikasi di Coolify, dengan konfirmasi.
const ACTIONS = {
  start: { text: 'Nyalakan aplikasi ini? Coolify akan menjalankan deploy.', confirmText: 'Nyalakan', variant: 'primary', title: 'Nyalakan aplikasi' },
  restart: { text: 'Restart aplikasi ini? Situsnya bisa terputus beberapa detik.', confirmText: 'Restart', variant: 'warning', title: 'Restart aplikasi' },
  stop: { text: 'Hentikan aplikasi ini? Situsnya tidak bisa dibuka sampai dinyalakan lagi.', confirmText: 'Hentikan', variant: 'danger', title: 'Hentikan aplikasi' }
}

export function useCoolifyAction(onDone) {
  const busy = ref('')
  async function run(app, action) {
    const a = ACTIONS[action]
    if (!(await useConfirm().confirm(`${app.name}: ${a.text}`, a))) return
    busy.value = action
    try {
      await $fetch(`/api/coolify/apps/${app.uuid}/${action}`, { method: 'POST' })
      useToast().success('Permintaan dikirim ke Coolify. Status menyusul beberapa detik lagi.')
      await onDone?.()
    } catch (e) {
      useToast().error(e.data?.data?.message || e.data?.statusMessage || 'Gagal')
    } finally {
      busy.value = ''
    }
  }
  return { busy, run }
}
