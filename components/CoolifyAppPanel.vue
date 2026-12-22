<script setup>
import { ArrowTopRightOnSquareIcon } from '@heroicons/vue/24/outline'
import { APP_STATES, BACKUP_STATES, DEPLOY_STATES, formatBytes, formatWhen } from '~/utils/coolifyMonitor.js'

// Panel detail satu aplikasi. Info dasar dari halaman induk, sisanya dimuat di sini.
const props = defineProps({
  app: { type: Object, required: true },
  serverName: { type: String, default: null },
  databases: { type: Array, default: null },
  baseUrl: { type: String, default: '' },
  connected: { type: Boolean, default: true }
})
const emit = defineEmits(['close', 'changed', 'link'])
const { data: more, error, refresh } = useFetch(() => `/api/coolify/apps/${props.app.uuid}`, { server: false, lazy: true })

const lastPath = computed(() => more.value?.deployments?.find((d) => d.path)?.path || null)
const appLink = computed(() => props.baseUrl + (lastPath.value ? lastPath.value.replace(/\/deployment\/.*$/, '') : ''))
const failed = computed(() => (more.value?.deployments?.[0] || props.app.lastDeploy)?.status === 'failed')
const stopped = computed(() => props.app.state.key === 'down')
const locked = computed(() => props.app.self || props.app.suspendedMode === 'stop')

const invoice = computed(() => {
  const s = props.app.subscription
  if (!s) return null
  if (!s.invoice) return { label: 'Tidak ada tunggakan', badge: 'bg-emerald-50 text-emerald-700' }
  return s.invoice.lateDays > 0 ? { label: `Telat ${s.invoice.lateDays} hari`, badge: 'bg-red-50 text-red-700' } : { label: `Jatuh tempo ${formatDate(s.invoice.dueDate)}`, badge: 'bg-amber-50 text-amber-700' }
})
const limits = computed(() => {
  const l = props.app.limits
  if (!l) return null
  return `${l.cpus ? `${l.cpus} core` : 'CPU tanpa batas'} · ${l.memory ? `RAM ${l.memory}` : 'RAM tanpa batas'}`
})

const ACTIONS = {
  start: { text: 'Nyalakan aplikasi ini? Coolify akan menjalankan deploy.', confirmText: 'Ya, nyalakan', variant: 'primary', title: 'Nyalakan aplikasi' },
  restart: { text: 'Restart aplikasi ini? Situsnya bisa terputus beberapa detik.', confirmText: 'Ya, restart', variant: 'warning', title: 'Restart aplikasi' },
  stop: { text: 'Hentikan aplikasi ini? Situsnya tidak bisa dibuka sampai dinyalakan lagi.', confirmText: 'Ya, hentikan', variant: 'danger', title: 'Hentikan aplikasi' }
}
const busy = ref('')
async function run(action) {
  const a = ACTIONS[action]
  if (!(await useConfirm().confirm(`${props.app.name}: ${a.text}`, a))) return
  busy.value = action
  try {
    await $fetch(`/api/coolify/apps/${props.app.uuid}/${action}`, { method: 'POST' })
    useToast().success('Permintaan dikirim ke Coolify. Status menyusul beberapa detik lagi.')
    emit('changed', { later: true })
    await refresh()
  } catch (e) {
    useToast().error(e.data?.data?.message || e.data?.statusMessage || 'Gagal')
  } finally {
    busy.value = ''
  }
}
async function setOwn(own) {
  busy.value = 'own'
  try {
    await $fetch(`/api/coolify/apps/${props.app.uuid}/own`, { method: 'PUT', body: { own } })
    emit('changed', {})
  } catch (e) {
    useToast().error(e.data?.data?.message || e.data?.statusMessage || 'Gagal menyimpan')
  } finally {
    busy.value = ''
  }
}
</script>

<template>
  <AppDrawer :label="`Detail aplikasi ${app.name}`" @close="$emit('close')">
    <template #title>
      <div class="flex items-center gap-2 flex-wrap">
        <h2 class="text-lg font-bold [overflow-wrap:anywhere]">{{ app.name }}</h2>
        <span class="badge" :class="APP_STATES[app.state.key].badge">{{ app.state.label }}</span>
      </div>
      <a v-if="app.url" :href="app.url" target="_blank" rel="noopener" class="text-sm text-accent-700 hover:underline [overflow-wrap:anywhere]">{{ app.domain }} ↗</a>
      <p v-else class="text-sm text-ink-500">Tanpa domain</p>
    </template>

    <div v-if="failed" class="rounded-md bg-amber-50 px-4 py-3 text-sm">
      <p class="font-semibold text-amber-900">Deploy terakhir gagal</p>
      <p class="text-ink-700">Lihat log di Coolify sebelum me-restart. Restart tidak memperbaiki env atau kode yang salah.</p>
    </div>

    <section>
      <h3 class="cp-head">Info</h3>
      <dl class="cp-list">
        <div><dt>Server</dt><dd>{{ serverName || 'Tidak diketahui' }}</dd></div>
        <div><dt>Status di Coolify</dt><dd class="font-mono text-xs">{{ app.status || 'tidak terbaca' }}</dd></div>
        <div v-if="limits"><dt>Batas pemakaian</dt><dd>{{ limits }}</dd></div>
        <div>
          <dt>Langganan</dt>
          <dd>
            <NuxtLink v-if="app.subscription" :to="`/subscriptions/${app.subscription.id}`" class="text-accent-700 hover:underline">{{ app.subscription.customerName }} · {{ app.subscription.name }} →</NuxtLink>
            <span v-else-if="app.own" class="badge bg-ink-100 text-ink-600">Milik sendiri</span>
            <button v-else-if="connected" type="button" class="font-semibold text-accent-700 hover:underline" @click="$emit('link')">+ Hubungkan langganan</button>
          </dd>
        </div>
        <div v-if="invoice"><dt>Tagihan</dt><dd><span class="badge" :class="invoice.badge">{{ invoice.label }}</span></dd></div>
      </dl>
      <button v-if="connected && !app.subscription && !app.self" type="button" class="mt-3 text-xs font-semibold text-accent-700 hover:underline" :disabled="!!busy" @click="setOwn(!app.own)">{{ app.own ? 'Bukan milik sendiri' : 'Tandai milik sendiri' }}</button>
    </section>

    <section v-if="connected">
      <h3 class="cp-head">Tindakan</h3>
      <div class="flex flex-wrap gap-2">
        <template v-if="!locked">
          <button v-if="stopped" type="button" class="btn-primary" :disabled="!!busy" @click="run('start')">{{ busy === 'start' ? 'Mengirim…' : 'Nyalakan' }}</button>
          <template v-else>
            <button type="button" class="btn-primary" :disabled="!!busy" @click="run('restart')">{{ busy === 'restart' ? 'Mengirim…' : 'Restart' }}</button>
            <button type="button" class="btn-secondary !text-red-700" :disabled="!!busy" @click="run('stop')">{{ busy === 'stop' ? 'Mengirim…' : 'Hentikan' }}</button>
          </template>
        </template>
        <a :href="appLink" target="_blank" rel="noopener" class="btn-secondary">Buka di Coolify <ArrowTopRightOnSquareIcon class="w-4 h-4" /></a>
      </div>
      <p class="mt-2 text-xs text-ink-500">
        <template v-if="app.self">Ini aplikasi OCN sendiri, jadi hanya bisa dihentikan atau di-restart dari Coolify.</template>
        <template v-else-if="locked">Aplikasi ini ditangguhkan. Aktifkan lagi dari halaman langganannya.</template>
        <template v-else>Setiap tindakan minta konfirmasi dan tercatat di Log Aktivitas.</template>
      </p>
    </section>

    <section v-if="connected">
      <div class="flex justify-between gap-3"><h3 class="cp-head">Deploy terakhir</h3><a v-if="lastPath" :href="baseUrl + lastPath" target="_blank" rel="noopener" class="text-xs font-semibold text-accent-700 hover:underline">Log di Coolify ↗</a></div>
      <p v-if="error || more?.deployError" class="text-sm text-red-700">Riwayat deploy tidak terbaca. {{ more?.deployError }}</p>
      <p v-else-if="!more" class="text-sm text-ink-500">Memuat…</p>
      <p v-else-if="!more.deployments.length" class="text-sm text-ink-500">Belum pernah di-deploy.</p>
      <ul v-else class="divide-y divide-ink-200">
        <li v-for="d in more.deployments" :key="d.uuid" class="py-2 flex items-start gap-3 text-sm">
          <span class="w-24 shrink-0 text-xs text-ink-500 tabular-nums pt-0.5">{{ formatWhen(d.createdAt) }}</span>
          <span class="flex-1 min-w-0 break-words">{{ d.restartOnly ? 'Restart' : d.message || (d.commit ? `Commit ${d.commit}` : 'Deploy') }}</span>
          <span class="badge shrink-0" :class="DEPLOY_STATES[d.status]?.badge || 'bg-ink-100 text-ink-600'">{{ DEPLOY_STATES[d.status]?.label || d.status }}</span>
        </li>
      </ul>
    </section>

    <section v-if="databases?.length">
      <h3 class="cp-head">Backup database</h3>
      <ul class="divide-y divide-ink-200">
        <li v-for="d in databases" :key="d.uuid" class="py-2 flex items-start justify-between gap-3 text-sm">
          <div class="min-w-0"><div class="font-medium [overflow-wrap:anywhere]">{{ d.name }}</div><div class="text-xs text-ink-500">{{ d.backup.lastSuccessAt ? `Terakhir berhasil ${formatWhen(d.backup.lastSuccessAt)} · ${formatBytes(d.backup.size)}` : 'Belum ada backup berhasil' }}</div></div>
          <span class="badge shrink-0" :class="BACKUP_STATES[d.backup.state].badge">{{ BACKUP_STATES[d.backup.state].label }}</span>
        </li>
      </ul>
      <p class="mt-1 text-xs text-ink-500">Database di environment Coolify yang sama dengan aplikasi ini.</p>
    </section>

    <section v-if="more?.logs?.length">
      <h3 class="cp-head">Riwayat</h3>
      <ul class="space-y-1.5 text-sm"><li v-for="l in more.logs" :key="l.key" class="flex gap-3"><span class="w-24 shrink-0 text-xs text-ink-500 tabular-nums pt-0.5">{{ formatWhen(l.at) }}</span><span class="flex-1 min-w-0 break-words">{{ l.text }}</span></li></ul>
    </section>
  </AppDrawer>
</template>

<style scoped>
.cp-head { @apply text-xs font-semibold uppercase tracking-wide text-ink-600 mb-2; }
.cp-list { @apply space-y-2 text-sm; }
.cp-list > div { @apply flex items-start justify-between gap-4; }
.cp-list dt { @apply text-ink-500 shrink-0; }
.cp-list dd { @apply text-right font-medium min-w-0 break-words; }
</style>
