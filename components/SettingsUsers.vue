<script setup>
import { CheckIcon, TrashIcon } from '@heroicons/vue/24/outline'
import { roleBadge, roleHint, roleLabel } from '~/utils/roles.js'

// Dipanggil tombol di kepala halaman; harus sebelum await pertama.
defineExpose({ openAdd })

const { data: users, refresh } = await useFetch('/api/users')
const { data: technicians } = await useFetch('/api/technicians')
const authUser = useState('authUser')

const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd } = usePagination(
  computed(() => users.value || []),
  10
)

const showForm = ref(false)
const editing = ref(null)
const form = ref({})
const errorMsg = ref('')
const saving = ref(false)
const ROLES = ['staff', 'admin', 'technician']

function emptyForm() {
  return { username: '', password: '', role: 'staff', technicianId: '' }
}

function openAdd() {
  editing.value = null
  form.value = emptyForm()
  errorMsg.value = ''
  showForm.value = true
}
function openEdit(u) {
  editing.value = u
  form.value = {
    username: u.username,
    password: '',
    role: u.role,
    technicianId: u.technicianId != null ? String(u.technicianId) : ''
  }
  errorMsg.value = ''
  showForm.value = true
}

const usedTechnicianIds = computed(() => {
  const editingId = editing.value?.id
  return new Set(
    (users.value || [])
      .filter((u) => u.technicianId && u.id !== editingId)
      .map((u) => String(u.technicianId))
  )
})

const technicianOptions = computed(() => {
  const current = form.value.technicianId
  return (technicians.value || []).filter(
    (t) => String(t.id) === String(current) || !usedTechnicianIds.value.has(String(t.id))
  )
})

watch(
  () => form.value.role,
  (role) => {
    if (role !== 'technician') form.value.technicianId = ''
  }
)

async function save() {
  if (form.value.role === 'technician' && !form.value.technicianId) {
    errorMsg.value = 'Pilih teknisinya dulu.'
    return
  }
  errorMsg.value = ''
  saving.value = true
  try {
    const body = {
      username: form.value.username,
      password: form.value.password,
      role: form.value.role,
      technicianId: form.value.role === 'technician' ? Number(form.value.technicianId) || null : null
    }
    if (editing.value) {
      await $fetch(`/api/users/${editing.value.id}`, { method: 'PUT', body })
    } else {
      await $fetch('/api/users', { method: 'POST', body })
    }
    showForm.value = false
    await refresh()
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  } finally {
    saving.value = false
  }
}
async function remove(u) {
  if (!(await useConfirm().confirm(`Hapus user "${u.username}"?`))) return
  showForm.value = false
  try {
    await $fetch(`/api/users/${u.id}`, { method: 'DELETE' })
    await refresh()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <section class="panel overflow-hidden">
      <p v-if="!total" class="px-4 py-10 text-center text-sm text-ink-500">Belum ada user.</p>
      <ul v-else class="divide-y divide-ink-200 px-4 md:hidden">
        <li v-for="u in paged" :key="u.id">
          <button type="button" class="flex w-full items-start justify-between gap-3 py-3.5 text-left" @click="openEdit(u)">
            <span class="min-w-0"><span class="block text-sm font-semibold break-words">{{ u.username }}</span><span class="block text-xs text-ink-500">{{ u.id === authUser?.id ? 'Akun ini' : u.technicianName || roleHint[u.role] }}, dibuat {{ formatDate(u.createdAt) }}</span></span>
            <span class="badge shrink-0" :class="roleBadge[u.role] || roleBadge.staff">{{ roleLabel[u.role] || u.role }}</span>
          </button>
        </li>
      </ul>
      <table v-if="total" class="table-std table-roomy hidden md:table">
        <thead><tr><th>Username</th><th>Peran</th><th>Teknisi</th><th>Dibuat</th><th><span class="sr-only">Aksi</span></th></tr></thead>
        <tbody>
          <tr v-for="u in paged" :key="u.id">
            <td><p class="font-medium">{{ u.username }}</p><p class="text-xs text-ink-500">{{ u.id === authUser?.id ? 'Akun ini' : roleHint[u.role] }}</p></td>
            <td><span class="badge" :class="roleBadge[u.role] || roleBadge.staff">{{ roleLabel[u.role] || u.role }}</span></td>
            <td>{{ u.technicianName || '–' }}</td>
            <td>{{ formatDate(u.createdAt) }}</td>
            <td class="!py-1.5 text-right"><button type="button" class="btn-secondary" :aria-label="`Ubah ${u.username}`" @click="openEdit(u)">Ubah</button></td>
          </tr>
        </tbody>
      </table>
      <AppPagination v-if="total" v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :range-start="rangeStart" :range-end="rangeEnd" :total="total" />
    </section>
    <p class="note-box bg-accent-100 text-accent-700">Admin punya akses penuh. Staff mengurus operasional. Teknisi hanya melihat proyek dan upahnya sendiri.</p>

    <AppModal v-if="showForm" :title="editing ? 'Ubah user' : 'Tambah user'" @close="showForm = false">
      <form class="space-y-4" @submit.prevent="save">
        <div><label class="label" for="user-name">Username</label><input id="user-name" v-model="form.username" class="input" required autocomplete="off" /></div>
        <div><label class="label" for="user-pass">{{ editing ? 'Password baru' : 'Password' }}</label><input id="user-pass" v-model="form.password" type="password" class="input" :required="!editing" :placeholder="editing ? 'Kosongkan jika tidak diganti' : 'Minimal 6 karakter'" autocomplete="new-password" /></div>
        <div>
          <div class="label">Peran</div>
          <div class="tab-bar !w-full" role="group" aria-label="Peran"><button v-for="r in ROLES" :key="r" type="button" class="tab flex-1 justify-center" :class="form.role === r ? 'tab--active' : ''" :aria-pressed="form.role === r" @click="form.role = r">{{ roleLabel[r] }}</button></div>
        </div>
        <div v-if="form.role === 'technician'">
          <label class="label">Teknisi</label>
          <AppSelect v-model="form.technicianId" :options="technicianOptions.map((t) => ({ value: String(t.id), label: t.name }))" placeholder="Pilih teknisi" search-placeholder="Cari teknisi…" required />
          <p class="mt-1 text-xs text-ink-500">Satu teknisi hanya bisa punya satu akun.</p>
        </div>
        <p v-if="errorMsg" class="text-sm text-red-600" role="alert">{{ errorMsg }}</p>
        <div class="flex gap-2 pt-1">
          <button v-if="editing && editing.id !== authUser?.id" type="button" class="btn-danger mr-auto" @click="remove(editing)"><TrashIcon />Hapus</button>
          <button type="button" class="btn-secondary ml-auto" @click="showForm = false">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><CheckIcon />{{ saving ? 'Menyimpan…' : 'Simpan' }}</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
