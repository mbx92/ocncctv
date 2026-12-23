<script setup>
import { PlusIcon, TrashIcon, CheckIcon } from '@heroicons/vue/24/outline'

// Progres pengerjaan per modul. Total progres = rata-rata tertimbang harga modul.
const props = defineProps({ project: { type: Object, required: true } })
const emit = defineEmits(['changed'])

const exec = computed(() => props.project.execution)
const drafts = ref({})

watch(() => exec.value.modules, (mods) => {
  drafts.value = Object.fromEntries(mods.map((m) => [m.id, { progress: m.progress, assignee: m.assignee || '' }]))
}, { immediate: true })

function changed(m) {
  const d = drafts.value[m.id]
  return d && (Number(d.progress) !== m.progress || (d.assignee || '') !== (m.assignee || ''))
}

async function save(m) {
  try {
    await $fetch(`/api/system-project-modules/${m.id}`, { method: 'PUT', body: drafts.value[m.id] })
    emit('changed')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan progres')
  }
}

async function setDone(m) {
  drafts.value[m.id].progress = 100
  await save(m)
}

async function remove(m) {
  if (!(await useConfirm().confirm(`Hapus modul "${m.name}" dari daftar pengerjaan?`))) return
  await $fetch(`/api/system-project-modules/${m.id}`, { method: 'DELETE' })
  emit('changed')
}

const adding = ref(null)
async function add() {
  try {
    await $fetch(`/api/system-projects/${props.project.id}/modules`, { method: 'POST', body: adding.value })
    adding.value = null
    emit('changed')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menambah modul')
  }
}

function barColor(p) {
  if (p >= 100) return 'bg-emerald-500'
  if (p >= 50) return 'bg-teal-500'
  if (p > 0) return 'bg-amber-500'
  return 'bg-ink-300'
}
</script>

<template>
  <div class="panel">
    <div class="panel-header">
      <div>
        <span class="panel-title">Modul & progres</span>
        <p class="text-xs text-ink-500">Progres total {{ exec.summary.progress }}% (tertimbang nilai modul)</p>
      </div>
      <button type="button" class="btn-secondary" @click="adding = { name: '', description: '', price: 0, days: 0 }"><PlusIcon class="w-4 h-4" />Modul</button>
    </div>
    <div class="px-4 pt-3">
      <div class="h-2 rounded-full bg-ink-100 overflow-hidden">
        <div class="h-full transition-all" :class="barColor(exec.summary.progress)" :style="{ width: `${exec.summary.progress}%` }" />
      </div>
    </div>
    <div class="divide-y divide-ink-100">
      <div v-for="m in exec.modules" :key="m.id" class="p-3 grid grid-cols-1 md:grid-cols-[1fr_220px_160px_auto] gap-3 md:items-center">
        <div class="min-w-0">
          <div class="font-medium">{{ m.name }}</div>
          <div class="text-xs text-ink-500">
            <span v-if="m.price" class="num">{{ formatIDR(m.price) }}</span>
            <span v-if="m.days"> · {{ m.days }} hari</span>
            <span v-if="m.description"> · {{ m.description }}</span>
          </div>
        </div>
        <div v-if="drafts[m.id]" class="flex items-center gap-2">
          <input v-model.number="drafts[m.id].progress" type="range" min="0" max="100" step="5" class="flex-1 accent-teal-600" />
          <span class="num text-sm w-10 text-right">{{ drafts[m.id].progress }}%</span>
        </div>
        <input v-if="drafts[m.id]" v-model="drafts[m.id].assignee" class="input py-1 text-sm" placeholder="Dikerjakan oleh" />
        <div class="btn-actions md:justify-end">
          <button v-if="changed(m)" type="button" class="btn-action" @click="save(m)"><CheckIcon class="w-3.5 h-3.5" />Simpan</button>
          <button v-else-if="m.progress < 100" type="button" class="btn-action" @click="setDone(m)">Selesai</button>
          <span v-else class="badge bg-emerald-100 text-emerald-700">Selesai</span>
          <button type="button" class="btn-action-danger" @click="remove(m)"><TrashIcon class="w-3.5 h-3.5" /></button>
        </div>
      </div>
      <p v-if="!exec.modules.length" class="p-6 text-center text-sm text-ink-500">
        Modul diisi otomatis dari penawaran yang disetujui saat kontrak dibuat.
      </p>
    </div>

    <AppModal v-if="adding" title="Tambah modul pengerjaan" @close="adding = null">
      <form class="space-y-3" @submit.prevent="add">
        <div><label class="label">Nama modul</label><input v-model="adding.name" class="input" required /></div>
        <div><label class="label">Keterangan</label><input v-model="adding.description" class="input" /></div>
        <div class="grid grid-cols-2 gap-3">
          <div><label class="label">Nilai (bobot progres)</label><IdrInput v-model="adding.price" /></div>
          <div><label class="label">Estimasi hari</label><input v-model.number="adding.days" type="number" min="0" step="0.5" class="input-num" /></div>
        </div>
        <p class="text-xs text-ink-500">Modul tambahan di sini tidak menambah tagihan. Untuk tambahan lingkup berbayar, pakai Change request.</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="adding = null">Batal</button>
          <button type="submit" class="btn-primary">Tambah</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
