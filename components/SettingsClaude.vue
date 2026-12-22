<script setup>
import { ClipboardDocumentIcon, LinkSlashIcon } from '@heroicons/vue/24/outline'
import { copyText } from '~/composables/copyText.js'

// Pengaturan → Integrasi: alamat MCP dan daftar sambungan Claude.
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
  <div class="panel">
    <div class="panel-header">
      <span class="panel-title">Claude (MCP)</span>
    </div>
    <div class="p-4 space-y-4">
      <div>
        <label class="label" for="mcp-url">Alamat server</label>
        <div class="flex gap-2">
          <input id="mcp-url" :value="data.url" class="input font-mono text-sm" readonly @focus="$event.target.select()" />
          <button type="button" class="btn-secondary shrink-0" @click="copyText(data.url, 'Alamat disalin')">
            <ClipboardDocumentIcon class="w-4 h-4" />Salin
          </button>
        </div>
        <p class="text-xs text-ink-500 mt-1">
          Di Claude, buka Settings → Connectors → Add custom connector, lalu tempel alamat ini. Anda akan diminta masuk dengan akun OCN dan memilih hak akses.
        </p>
      </div>

      <div>
        <div class="label">Sambungan aktif</div>
        <p v-if="!data.connections.length" class="text-sm text-ink-500">Belum ada.</p>
        <ul v-else class="divide-y divide-ink-100">
          <li v-for="c in data.connections" :key="c.id" class="flex items-center justify-between gap-3 py-2">
            <div class="min-w-0">
              <div class="text-sm font-medium break-words">
                {{ c.clientName }}
                <span class="badge bg-ink-100 text-ink-600">{{ c.canWrite ? 'Baca dan catat' : 'Baca saja' }}</span>
              </div>
              <div class="text-xs text-ink-500">
                {{ c.username }} · disambungkan {{ formatDate(c.createdAt) }}{{ c.lastUsedAt ? ` · terakhir dipakai ${formatDate(c.lastUsedAt)}` : '' }}
              </div>
            </div>
            <button type="button" class="btn-action-danger shrink-0" @click="revoke(c)">
              <LinkSlashIcon class="w-3.5 h-3.5" />Putuskan
            </button>
          </li>
        </ul>
      </div>
    </div>
  </div>
</template>
