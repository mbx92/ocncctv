<script setup>
import { PlusIcon, TrashIcon } from '@heroicons/vue/24/outline'
import { plainText } from '~/utils/dateText.js'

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
  try {
    await $fetch(`/api/system-project-modules/${m.id}`, { method: 'DELETE' })
    emit('changed')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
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

function stateOf(p) {
  if (p >= 100) return { label: 'Selesai', badge: 'bg-emerald-100 text-emerald-700' }
  if (p > 0) return { label: `${p}%`, badge: 'bg-accent-100 text-accent-700' }
  return { label: 'Belum', badge: 'bg-ink-100 text-ink-600' }
}
const doneCount = computed(() => exec.value.modules.filter((m) => m.progress >= 100).length)
const meta = (m) => [m.price && formatIDR(m.price), m.days && `${formatNumber(m.days, m.days % 1 ? 1 : 0)} hari`].filter(Boolean).join(', ')
</script>

<template>
  <div class="grid grid-cols-1 lg:grid-cols-3 gap-3 md:gap-4 items-start">
    <div class="lg:col-span-2 space-y-3 md:space-y-4 min-w-0">
      <section class="panel p-4 md:p-6">
        <div class="flex items-center justify-between gap-3">
          <h2 class="panel-title">Modul dan progres</h2>
          <button type="button" class="link-action" @click="adding = { name: '', description: '', price: 0, days: 0 }">Tambah</button>
        </div>
        <ul v-if="exec.modules.length" class="mt-1 divide-y divide-ink-200">
          <li v-for="m in exec.modules" :key="m.id" class="py-4">
            <div class="flex items-start gap-2">
              <div class="min-w-0 flex-1">
                <p class="text-sm font-semibold break-words">{{ plainText(m.name) }}</p>
                <p v-if="m.description" class="text-xs text-ink-500">{{ m.description }}</p>
                <p v-if="meta(m)" class="text-xs text-ink-500">{{ meta(m) }}</p>
              </div>
              <span class="badge mt-1 shrink-0" :class="stateOf(m.progress).badge">{{ stateOf(m.progress).label }}</span>
              <RowMenu class="-mr-2 -mt-1" :items="[m.progress < 100 && { label: 'Tandai selesai', onClick: () => setDone(m) }, { label: 'Hapus modul', icon: TrashIcon, danger: true, onClick: () => remove(m) }]" :label="`Aksi modul ${m.name}`" />
            </div>
            <div v-if="drafts[m.id]" class="mt-3 grid grid-cols-1 sm:grid-cols-[1fr_12rem_5.5rem] items-center gap-3">
              <div class="flex items-center gap-3">
                <input v-model.number="drafts[m.id].progress" type="range" min="0" max="100" step="5" class="h-6 min-w-0 flex-1 accent-accent-500" :aria-label="`Progres ${m.name}`" />
                <span class="w-11 text-right text-sm font-medium">{{ drafts[m.id].progress }}%</span>
              </div>
              <div class="flex gap-2 sm:contents">
                <input v-model="drafts[m.id].assignee" :class="changed(m) ? '' : 'sm:col-span-2'" class="input" placeholder="Dikerjakan oleh" :aria-label="`Yang mengerjakan ${m.name}`" />
                <button v-if="changed(m)" type="button" class="btn-secondary justify-center" @click="save(m)">Simpan</button>
              </div>
            </div>
          </li>
        </ul>
        <p v-else class="mt-2 text-sm text-ink-500">Modul diisi otomatis dari penawaran yang disetujui saat kontrak dibuat.</p>
      </section>
      <slot />
    </div>

    <div class="space-y-3 md:space-y-4 min-w-0">
      <section v-if="exec.modules.length" class="panel p-4 md:p-6">
        <h2 class="panel-title">Progres total</h2>
        <div class="mt-4 flex items-center gap-4">
          <ProgressRing :percent="exec.summary.progress" :size="96" :stroke="11" :label="`Progres ${exec.summary.progress}%`"><span class="text-base font-semibold">{{ exec.summary.progress }}%</span></ProgressRing>
          <div class="min-w-0"><p class="text-sm font-medium">{{ doneCount }} dari {{ exec.modules.length }} modul selesai</p><p class="mt-1 text-xs text-ink-500">Modul yang nilainya lebih besar dihitung lebih berat.</p></div>
        </div>
      </section>
      <p v-if="$slots.default" class="note-box bg-accent-100 text-accent-700">Permintaan di luar daftar ini dicatat sebagai change request supaya nilainya jelas.</p>
    </div>

    <AppModal v-if="adding" title="Tambah modul pengerjaan" :subtitle="`${project.name}, ${project.customerName}`" @close="adding = null">
      <form class="space-y-4" @submit.prevent="add">
        <label class="block"><span class="label">Nama modul</span><input v-model="adding.name" class="input" required placeholder="Cetak label harga" /></label>
        <label class="block"><span class="label">Keterangan</span><input v-model="adding.description" class="input" placeholder="Opsional" /></label>
        <div class="grid grid-cols-2 gap-4">
          <label class="block min-w-0"><span class="label">Nilai, bobot progres</span><IdrInput v-model="adding.price" /></label>
          <label class="block min-w-0"><span class="label">Perkiraan hari</span><span class="unit-input"><input v-model.number="adding.days" type="number" min="0" step="0.5" /><span>hari</span></span></label>
        </div>
        <p class="note-box bg-accent-100 text-accent-700">Modul di sini tidak menambah tagihan. Untuk tambahan berbayar, pakai Change request.</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="adding = null">Batal</button>
          <button type="submit" class="btn-primary"><PlusIcon />Tambah</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
