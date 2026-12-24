<script setup>
import { copyText } from '~/composables/copyText.js'

// Pengaturan, Integrasi: alamat MCP dan daftar sambungan Claude.
const { data, refresh } = await useFetch('/api/mcp/connections', { default: () => ({ url: '', connections: [] }) })

async function revoke(c) {
  const ok = await useConfirm().confirm(`Putuskan sambungan ${c.clientName} milik "${c.username}"? Aksesnya langsung berhenti.`, {
    title: 'Putuskan sambungan',
    confirmText: 'Ya, putuskan',
    variant: 'danger'
  })
  if (!ok) return
  try {
    await $fetch(`/api/mcp/connections/${c.id}`, { method: 'DELETE' })
    useToast().success('Sambungan diputuskan')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal memutuskan sambungan')
  }
  await refresh()
}
</script>

<template>
  <section class="set-card">
    <div class="flex items-baseline justify-between gap-3"><h2 class="panel-title">Claude</h2><button type="button" class="link-action" @click="copyText(data.url, 'Alamat disalin')">Salin alamat</button></div>
    <div>
      <label class="label" for="mcp-url">Alamat server</label>
      <input id="mcp-url" :value="data.url" class="input" readonly @focus="$event.target.select()" />
      <p class="mt-1 text-xs text-ink-500">Di Claude, buka Settings, Connectors, Add custom connector, lalu tempel alamat ini. Masuk dengan akun OCN dan pilih hak aksesnya.</p>
    </div>
    <p v-if="!data.connections.length" class="text-sm text-ink-500">Belum ada Claude yang tersambung.</p>
    <ul v-else class="divide-y divide-ink-200">
      <li v-for="c in data.connections" :key="c.id" class="flex items-center justify-between gap-3 py-3 first:pt-0 last:pb-0">
        <div class="min-w-0">
          <p class="text-sm font-semibold break-words">{{ c.clientName }}</p>
          <p class="text-xs text-ink-500 break-words">{{ c.canWrite ? 'Baca dan catat' : 'Baca saja' }}, akun {{ c.username }}, {{ c.lastUsedAt ? `dipakai ${formatDate(c.lastUsedAt)}` : `disambungkan ${formatDate(c.createdAt)}` }}</p>
        </div>
        <button type="button" class="btn-secondary shrink-0" :aria-label="`Putuskan ${c.clientName}`" @click="revoke(c)">Putuskan</button>
      </li>
    </ul>
  </section>
</template>
