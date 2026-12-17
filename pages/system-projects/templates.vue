<script setup>
import { PlusIcon, PencilSquareIcon, TrashIcon, ArrowLeftIcon, XMarkIcon, CheckIcon } from '@heroicons/vue/24/outline'
import { formatNumber } from '~/composables/useFormat.js'

useHead({ title: 'Template modul' })

// Template modul = komposisi peran × hari. Harga dihitung dari tarif peran
// terbaru di Pengaturan → Harga; saat dipakai di penawaran, tarif disalin.
const { data: templates, refresh } = await useFetch('/api/system-module-templates', { default: () => [] })
const { data: roles } = await useFetch('/api/system-roles', { default: () => [] })

const activeRoles = computed(() => (roles.value || []).filter((r) => r.active))
const roleById = computed(() => new Map((roles.value || []).map((r) => [r.id, r])))

const search = ref('')
const grouped = computed(() => {
  const q = search.value.trim().toLowerCase()
  const groups = new Map()
  for (const t of templates.value || []) {
    if (q && !`${t.name} ${t.category || ''} ${t.description || ''}`.toLowerCase().includes(q)) continue
    const key = t.category || 'Lainnya'
    if (!groups.has(key)) groups.set(key, [])
    groups.get(key).push(t)
  }
  return [...groups.entries()]
})
const categories = computed(() => [...new Set((templates.value || []).map((t) => t.category).filter(Boolean))])

const editing = ref(null)
const saving = ref(false)
const errorMsg = ref('')

function openNew() {
  const first = activeRoles.value[0]
  editing.value = { name: '', category: '', description: '', roles: first ? [{ roleId: first.id, days: 1 }] : [] }
  errorMsg.value = ''
}

function openEdit(t) {
  editing.value = {
    id: t.id,
    name: t.name,
    category: t.category || '',
    description: t.description || '',
    roles: t.roles.map((r) => ({ roleId: r.roleId, days: r.days }))
  }
  errorMsg.value = ''
}

function addRoleLine() {
  const used = new Set(editing.value.roles.map((r) => r.roleId))
  const next = activeRoles.value.find((r) => !used.has(r.id)) || activeRoles.value[0]
  editing.value.roles.push({ roleId: next?.id || null, days: 1 })
}

const preview = computed(() => {
  if (!editing.value) return { days: 0, price: 0 }
  let days = 0
  let price = 0
  for (const line of editing.value.roles) {
    const d = Number(line.days) || 0
    days += d
    price += d * (roleById.value.get(line.roleId)?.dayRate || 0)
  }
  return { days, price: Math.round(price) }
})

async function save() {
  saving.value = true
  errorMsg.value = ''
  try {
    const body = editing.value
    if (body.id) await $fetch(`/api/system-module-templates/${body.id}`, { method: 'PUT', body })
    else await $fetch('/api/system-module-templates', { method: 'POST', body })
    editing.value = null
    await refresh()
    useToast().success('Template modul tersimpan.')
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  } finally {
    saving.value = false
  }
}

async function remove(t) {
  if (!(await useConfirm().confirm(`Hapus template "${t.name}"? Penawaran yang sudah memakai modul ini tidak berubah.`))) return
  try {
    await $fetch(`/api/system-module-templates/${t.id}`, { method: 'DELETE' })
    await refresh()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}
</script>

<template>
  <div class="space-y-4">
    <NuxtLink to="/system-projects" class="text-sm text-ink-500 hover:text-ink-800 inline-flex items-center gap-1">
      <ArrowLeftIcon class="w-4 h-4" />Proyek Sistem
    </NuxtLink>
    <div class="flex items-center justify-between gap-2 flex-wrap">
      <div>
        <h1 class="text-xl font-bold">Template modul</h1>
        <p class="text-sm text-ink-500">Modul siap pakai untuk penawaran. Harga = hari × tarif peran (Pengaturan → Harga).</p>
      </div>
      <div class="flex gap-2 items-center">
        <input v-model="search" class="input w-48" placeholder="Cari modul…" />
        <button class="btn-primary" :disabled="!activeRoles.length" @click="openNew">
          <PlusIcon class="w-4 h-4" /><span class="hidden sm:inline">Template baru</span>
        </button>
      </div>
    </div>

    <p v-if="!activeRoles.length" class="panel p-4 text-sm text-amber-700 bg-amber-50">
      Belum ada peran aktif. Atur dulu di <NuxtLink to="/settings?tab=hpp" class="underline">Pengaturan → Harga</NuxtLink>.
    </p>

    <div v-for="[category, list] in grouped" :key="category" class="panel">
      <div class="panel-header"><span class="panel-title">{{ category }}</span><span class="text-xs text-ink-400">{{ list.length }} modul</span></div>
      <div class="divide-y divide-ink-100">
        <div v-for="t in list" :key="t.id" class="p-3 flex flex-col sm:flex-row sm:items-center gap-2">
          <div class="flex-1 min-w-0">
            <div class="font-medium">{{ t.name }}</div>
            <div v-if="t.description" class="text-xs text-ink-500">{{ t.description }}</div>
            <div class="flex flex-wrap gap-1 mt-1">
              <span v-for="r in t.roles" :key="r.id" class="badge bg-ink-100 text-ink-700" :class="r.roleActive ? '' : 'line-through opacity-60'">
                {{ r.roleName }} · {{ formatNumber(r.days, r.days % 1 ? 1 : 0) }} hr
              </span>
            </div>
          </div>
          <div class="text-right shrink-0">
            <div class="num font-semibold">{{ formatIDR(t.price) }}</div>
            <div class="text-xs text-ink-500">{{ formatNumber(t.days, t.days % 1 ? 1 : 0) }} hari kerja</div>
          </div>
          <div class="btn-actions shrink-0">
            <button type="button" class="btn-action" @click="openEdit(t)"><PencilSquareIcon class="w-3.5 h-3.5" />Ubah</button>
            <button type="button" class="btn-action-danger" @click="remove(t)"><TrashIcon class="w-3.5 h-3.5" /></button>
          </div>
        </div>
      </div>
    </div>
    <p v-if="!grouped.length" class="panel p-6 text-center text-sm text-ink-500">Belum ada template modul.</p>

    <AppModal v-if="editing" :title="editing.id ? 'Ubah template modul' : 'Template modul baru'" size="lg" @close="editing = null">
      <form class="space-y-3" @submit.prevent="save">
        <div class="grid grid-cols-1 sm:grid-cols-[2fr_1fr] gap-3">
          <div>
            <label class="label">Nama modul</label>
            <input v-model="editing.name" class="input" required placeholder="Login & manajemen user" />
          </div>
          <div>
            <label class="label">Kategori</label>
            <input v-model="editing.category" class="input" list="tpl-categories" placeholder="Dasar, Keuangan…" />
            <datalist id="tpl-categories"><option v-for="c in categories" :key="c" :value="c" /></datalist>
          </div>
        </div>
        <div>
          <label class="label">Deskripsi (tampil di penawaran klien)</label>
          <textarea v-model="editing.description" class="input" rows="2" />
        </div>
        <div>
          <div class="flex items-center justify-between">
            <label class="label">Peran & hari kerja</label>
            <button type="button" class="btn-action" @click="addRoleLine"><PlusIcon class="w-3.5 h-3.5" />Peran</button>
          </div>
          <div class="space-y-2">
            <div v-for="(line, i) in editing.roles" :key="i" class="grid grid-cols-[minmax(0,1fr)_90px_120px_36px] gap-2 items-center">
              <AppSelect
                v-model="line.roleId"
                :options="(roles || []).map((r) => ({ value: r.id, label: r.name, hint: `${formatIDR(r.dayRate)} / hari${r.active ? '' : ' · nonaktif'}`, disabled: !r.active }))"
                placeholder="Pilih peran"
                searchable
                search-placeholder="Cari peran…"
                required
              />
              <input v-model.number="line.days" type="number" min="0.5" step="0.5" class="input-num" required />
              <div class="text-right num text-sm text-ink-600">{{ formatIDR((Number(line.days) || 0) * (roleById.get(line.roleId)?.dayRate || 0)) }}</div>
              <button type="button" class="btn-icon-danger" title="Hapus peran" aria-label="Hapus peran" @click="editing.roles.splice(i, 1)"><XMarkIcon /></button>
            </div>
          </div>
        </div>
        <div class="rounded-panel border border-ink-200 bg-ink-50 p-3 flex justify-between text-sm">
          <span class="text-ink-500">{{ formatNumber(preview.days, preview.days % 1 ? 1 : 0) }} hari kerja · tarif saat ini</span>
          <span class="num font-semibold">{{ formatIDR(preview.price) }}</span>
        </div>
        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="editing = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><CheckIcon class="w-4 h-4" />Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
