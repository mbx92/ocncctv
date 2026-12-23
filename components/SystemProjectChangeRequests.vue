<script setup>
import { PencilSquareIcon, TrashIcon, XMarkIcon, CheckIcon } from '@heroicons/vue/24/outline'
import { CHANGE_REQUEST_STATUSES } from '~/utils/systemExecution.js'
import { shortDate } from '~/utils/dateText.js'

// Perubahan lingkup setelah kontrak. Disetujui → tambah modul pengerjaan + termin tagihan.
const props = defineProps({ project: { type: Object, required: true }, today: { type: String, required: true } })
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
  deciding.value = { cr, addModule: true, addPayment: cr.amount > 0, paymentTrigger: 'Saat change request disetujui' }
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
  if (!(await useConfirm().confirm(`Tandai ${code(cr.seq)} ditolak klien?`, { title: 'Change request ditolak', confirmText: 'Ya, ditolak', variant: 'warning' }))) return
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

const estRate = computed(() => activeRoles.value.find((r) => r.id === editing.value?.estRoleId)?.dayRate || 0)
const meta = (cr) => [
  code(cr.seq),
  cr.requestedBy && `diminta ${cr.requestedBy}`,
  shortDate(cr.createdAt, props.today),
  cr.days && `${formatNumber(cr.days, cr.days % 1 ? 1 : 0)} hari`,
  cr.decidedAt && `diputuskan ${shortDate(cr.decidedAt, props.today)}`
].filter(Boolean).join(', ')
function actions(cr) {
  const del = { label: 'Hapus', icon: TrashIcon, danger: true, onClick: () => remove(cr) }
  if (cr.status === 'proposed') return [{ label: 'Tandai ditolak', icon: XMarkIcon, onClick: () => reject(cr) }, { label: 'Ubah', icon: PencilSquareIcon, onClick: () => openEdit(cr) }, del]
  if (cr.status === 'rejected') return [del]
  return []
}

// Dari Ringkasan: ?aksi=cr-baru langsung membuka formulir.
const route = useRoute()
const router = useRouter()
onMounted(() => {
  if (route.query.aksi !== 'cr-baru') return
  router.replace({ query: { ...route.query, aksi: undefined } })
  openNew()
})
</script>


<template>
  <section class="panel p-4 md:p-6">
    <div class="flex items-center justify-between gap-3">
      <div>
        <h2 class="panel-title">Change request</h2>
        <p v-if="exec.summary.approvedCrTotal" class="text-xs text-ink-500">Disetujui {{ formatIDR(exec.summary.approvedCrTotal) }}</p>
      </div>
      <button type="button" class="link-action" @click="openNew">Ajukan</button>
    </div>
    <ul v-if="exec.changeRequests.length" class="mt-1 divide-y divide-ink-200">
      <li v-for="cr in exec.changeRequests" :key="cr.id" class="py-3">
        <div class="flex items-start gap-2">
          <div class="min-w-0 flex-1">
            <p class="text-sm font-semibold break-words">{{ cr.title }}</p>
            <p class="text-xs text-ink-500">{{ meta(cr) }}</p>
            <p v-if="cr.description" class="mt-1 whitespace-pre-line break-words text-sm text-ink-600">{{ cr.description }}</p>
          </div>
          <div class="shrink-0 text-right">
            <p class="text-sm font-medium">{{ formatIDR(cr.amount) }}</p>
            <span class="badge mt-1" :class="CHANGE_REQUEST_STATUSES[cr.status]?.badge">{{ CHANGE_REQUEST_STATUSES[cr.status]?.label }}</span>
          </div>
          <RowMenu class="-mr-2 -mt-1.5" :items="actions(cr)" :label="`Aksi ${code(cr.seq)}`" />
        </div>
        <button v-if="cr.status === 'proposed'" type="button" class="btn-secondary mt-3" @click="openApprove(cr)"><CheckIcon />Setujui</button>
        <button v-else-if="cr.status === 'approved'" type="button" class="btn-secondary mt-3" @click="decide(cr, 'done')"><CheckIcon />Tandai selesai</button>
        <button v-else-if="cr.status === 'rejected'" type="button" class="btn-secondary mt-3" @click="decide(cr, 'proposed')">Ajukan lagi</button>
      </li>
    </ul>
    <p v-else class="mt-2 text-sm text-ink-500">Belum ada change request.</p>

    <AppModal v-if="editing" :title="editing.id ? `Ubah ${code(editing.seq)}` : 'Change request baru'" :subtitle="`${project.name}, ${project.customerName}`" @close="editing = null">
      <form class="space-y-4" @submit.prevent="save">
        <label class="block"><span class="label">Judul perubahan</span><input v-model="editing.title" class="input" required placeholder="Laporan per cabang" /></label>
        <label class="block"><span class="label">Rincian</span><textarea v-model="editing.description" class="input" rows="3" /></label>
        <label class="block"><span class="label">Diminta oleh</span><input v-model="editing.requestedBy" class="input" placeholder="Nama di pihak klien" /></label>
        <div class="rounded-panel bg-ink-50 p-4 space-y-3">
          <div class="grid grid-cols-2 gap-4">
            <label class="block min-w-0"><span class="label">Hari</span><span class="unit-input"><input v-model.number="editing.days" type="number" min="0" step="0.5" /><span>hari</span></span></label>
            <div class="min-w-0"><span class="label">Tarif peran</span><AppSelect v-model="editing.estRoleId" :options="activeRoles.map((r) => ({ value: r.id, label: r.name, hint: `${formatIDR(r.dayRate)} per hari` }))" placeholder="Pilih peran" searchable search-placeholder="Cari peran" aria-label="Tarif peran" /></div>
          </div>
          <div class="flex items-center justify-between gap-3">
            <span class="text-sm text-ink-500">{{ estRate ? `${formatIDR(estRate)} per hari` : '' }}</span>
            <button type="button" class="btn-secondary" :disabled="!editing.days || !estRate" @click="estimate">Hitung</button>
          </div>
        </div>
        <label class="block"><span class="label">Nilai ke klien</span><IdrInput v-model="editing.amount" /></label>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="editing = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><CheckIcon />Simpan</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="deciding" :title="`Setujui ${code(deciding.cr.seq)}`" :subtitle="`${deciding.cr.title}, ${formatIDR(deciding.cr.amount)}`" @close="deciding = null">
      <form class="space-y-4" @submit.prevent="decide(deciding.cr, 'approved', { addModule: deciding.addModule, addPayment: deciding.addPayment, paymentTrigger: deciding.paymentTrigger })">
        <label class="flex cursor-pointer items-center gap-3 text-sm font-medium"><input v-model="deciding.addModule" type="checkbox" class="h-5 w-5 accent-accent-500" />Tambah ke daftar modul dan progres</label>
        <label class="flex cursor-pointer items-center gap-3 text-sm font-medium" :class="deciding.cr.amount ? '' : 'opacity-50'"><input v-model="deciding.addPayment" type="checkbox" class="h-5 w-5 accent-accent-500" :disabled="!deciding.cr.amount" />Buat termin tagihan {{ formatIDR(deciding.cr.amount) }}</label>
        <label v-if="deciding.addPayment" class="block"><span class="label">Pemicu termin</span><input v-model="deciding.paymentTrigger" class="input" /></label>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="deciding = null">Batal</button>
          <button type="submit" class="btn-primary"><CheckIcon />Setujui</button>
        </div>
      </form>
    </AppModal>
  </section>
</template>
