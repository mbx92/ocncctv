<script setup>
import { PlusIcon, PencilSquareIcon, TrashIcon, HandThumbUpIcon, HandThumbDownIcon, CheckIcon } from '@heroicons/vue/24/outline'
import { CHANGE_REQUEST_STATUSES } from '~/utils/systemExecution.js'

// Perubahan lingkup setelah kontrak. Disetujui → tambah modul pengerjaan + termin tagihan.
const props = defineProps({ project: { type: Object, required: true } })
const emit = defineEmits(['changed'])

const exec = computed(() => props.project.execution)
const { data: roles } = await useFetch('/api/system-roles', { default: () => [] })
const activeRoles = computed(() => (roles.value || []).filter((r) => r.active))

const code = (seq) => `CR-${String(seq).padStart(2, '0')}`

const editing = ref(null)
const saving = ref(false)

function openNew() {
  editing.value = { title: '', description: '', requestedBy: '', days: null, amount: 0, estRoleId: activeRoles.value[0]?.id || null }
}
function openEdit(cr) {
  editing.value = { ...cr, estRoleId: activeRoles.value[0]?.id || null }
}

// Bantu hitung: hari × tarif peran → nominal.
function estimate() {
  const role = activeRoles.value.find((r) => r.id === editing.value.estRoleId)
  if (role && editing.value.days) editing.value.amount = Math.round(editing.value.days * role.dayRate)
}

async function save() {
  saving.value = true
  try {
    const body = editing.value
    if (body.id) await $fetch(`/api/system-change-requests/${body.id}`, { method: 'PUT', body })
    else await $fetch(`/api/system-projects/${props.project.id}/change-requests`, { method: 'POST', body })
    editing.value = null
    emit('changed')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan')
  } finally {
    saving.value = false
  }
}

const deciding = ref(null)
function openApprove(cr) {
  deciding.value = { cr, addModule: true, addPayment: cr.amount > 0, paymentTrigger: 'Saat CR disetujui' }
}

async function decide(cr, status, extra = {}) {
  try {
    await $fetch(`/api/system-change-requests/${cr.id}/decide`, { method: 'POST', body: { status, ...extra } })
    deciding.value = null
    emit('changed')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal mengubah status')
  }
}

async function reject(cr) {
  if (!(await useConfirm().confirm(`Tandai ${code(cr.seq)} ditolak klien?`, { title: 'CR ditolak', confirmText: 'Ya, ditolak', variant: 'warning' }))) return
  decide(cr, 'rejected')
}

async function remove(cr) {
  if (!(await useConfirm().confirm(`Hapus ${code(cr.seq)}?`))) return
  try {
    await $fetch(`/api/system-change-requests/${cr.id}`, { method: 'DELETE' })
    emit('changed')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}
</script>

<template>
  <div class="panel">
    <div class="panel-header">
      <div>
        <span class="panel-title">Change request</span>
        <p class="text-xs text-ink-500">Tambahan lingkup di luar kontrak. Disetujui: {{ formatIDR(exec.summary.approvedCrTotal) }}</p>
      </div>
      <button type="button" class="btn-secondary" @click="openNew"><PlusIcon class="w-4 h-4" />Change request</button>
    </div>
    <div class="divide-y divide-ink-100">
      <div v-for="cr in exec.changeRequests" :key="cr.id" class="p-3 flex flex-col md:flex-row md:items-center gap-2">
        <div class="flex-1 min-w-0">
          <div class="flex items-center gap-2 flex-wrap">
            <span class="tabular-nums text-xs text-ink-500">{{ code(cr.seq) }}</span>
            <span class="font-medium">{{ cr.title }}</span>
            <span class="badge" :class="CHANGE_REQUEST_STATUSES[cr.status]?.badge">{{ CHANGE_REQUEST_STATUSES[cr.status]?.label }}</span>
          </div>
          <div class="text-xs text-ink-500 mt-0.5">
            <span v-if="cr.requestedBy">Diminta {{ cr.requestedBy }} · </span>
            <span>{{ formatDate(cr.createdAt) }}</span>
            <span v-if="cr.days"> · {{ cr.days }} hari</span>
            <span v-if="cr.decidedAt"> · diputuskan {{ formatDate(cr.decidedAt) }}</span>
          </div>
          <p v-if="cr.description" class="text-sm text-ink-600 mt-1 whitespace-pre-line">{{ cr.description }}</p>
        </div>
        <div class="num font-semibold md:w-36 md:text-right">{{ formatIDR(cr.amount) }}</div>
        <div class="btn-actions md:justify-end">
          <template v-if="cr.status === 'proposed'">
            <button type="button" class="btn-action" @click="openApprove(cr)"><HandThumbUpIcon class="w-3.5 h-3.5" />Setujui</button>
            <button type="button" class="btn-action" @click="reject(cr)"><HandThumbDownIcon class="w-3.5 h-3.5" />Tolak</button>
            <button type="button" class="btn-action" @click="openEdit(cr)"><PencilSquareIcon class="w-3.5 h-3.5" /></button>
            <button type="button" class="btn-action-danger" @click="remove(cr)"><TrashIcon class="w-3.5 h-3.5" /></button>
          </template>
          <button v-else-if="cr.status === 'approved'" type="button" class="btn-action" @click="decide(cr, 'done')"><CheckIcon class="w-3.5 h-3.5" />Selesai</button>
          <template v-else-if="cr.status === 'rejected'">
            <button type="button" class="btn-action" @click="decide(cr, 'proposed')">Ajukan lagi</button>
            <button type="button" class="btn-action-danger" @click="remove(cr)"><TrashIcon class="w-3.5 h-3.5" /></button>
          </template>
        </div>
      </div>
      <p v-if="!exec.changeRequests.length" class="p-6 text-center text-sm text-ink-500">Belum ada change request.</p>
    </div>

    <AppModal v-if="editing" :title="editing.id ? `Ubah ${code(editing.seq)}` : 'Change request baru'" @close="editing = null">
      <form class="space-y-3" @submit.prevent="save">
        <div><label class="label">Judul perubahan</label><input v-model="editing.title" class="input" required placeholder="Tambah laporan per cabang" /></div>
        <div><label class="label">Rincian</label><textarea v-model="editing.description" class="input" rows="3" /></div>
        <div><label class="label">Diminta oleh</label><input v-model="editing.requestedBy" class="input" placeholder="Nama di pihak klien" /></div>
        <div class="grid grid-cols-[90px_1fr_auto] gap-2 items-end">
          <div><label class="label">Hari</label><input v-model.number="editing.days" type="number" min="0" step="0.5" class="input-num" /></div>
          <div>
            <label class="label">× tarif peran</label>
            <AppSelect v-model="editing.estRoleId" :options="activeRoles.map((r) => ({ value: r.id, label: r.name, hint: `${formatIDR(r.dayRate)} / hari` }))" placeholder="Pilih peran" searchable search-placeholder="Cari peran…" />
          </div>
          <button type="button" class="btn-secondary" :disabled="!editing.days" @click="estimate">Hitung</button>
        </div>
        <div><label class="label">Nilai ke klien</label><IdrInput v-model="editing.amount" /></div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="editing = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving">Simpan</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="deciding" :title="`Setujui ${code(deciding.cr.seq)}`" @close="deciding = null">
      <div class="space-y-3 text-sm">
        <p>{{ deciding.cr.title }} · <span class="num font-semibold">{{ formatIDR(deciding.cr.amount) }}</span></p>
        <label class="flex items-center gap-2"><input v-model="deciding.addModule" type="checkbox" />Tambah ke daftar modul & progres</label>
        <label class="flex items-center gap-2" :class="deciding.cr.amount ? '' : 'opacity-50'">
          <input v-model="deciding.addPayment" type="checkbox" :disabled="!deciding.cr.amount" />Buat termin tagihan sebesar nilai CR
        </label>
        <div v-if="deciding.addPayment"><label class="label">Pemicu termin</label><input v-model="deciding.paymentTrigger" class="input" /></div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="deciding = null">Batal</button>
          <button
            type="button"
            class="btn-primary"
            @click="decide(deciding.cr, 'approved', { addModule: deciding.addModule, addPayment: deciding.addPayment, paymentTrigger: deciding.paymentTrigger })"
          >
            Setujui
          </button>
        </div>
      </div>
    </AppModal>
  </div>
</template>
