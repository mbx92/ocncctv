<script setup>
import { CheckIcon } from '@heroicons/vue/24/outline'
import { ACCESS_KINDS, accessKindLabel, isWeakPassword, randomPassword } from '~/utils/deviceAccess.js'

// Tambah atau ubah akses. Tanpa projectId, pengguna memilih proyeknya dulu.
const props = defineProps({
  projectId: { type: [Number, String], default: null },
  projects: { type: Array, default: () => [] },
  access: { type: Object, default: null }
})
const emit = defineEmits(['close', 'saved'])
const a = props.access
const form = reactive({
  productId: props.projectId ? String(props.projectId) : '',
  kind: a?.kind || 'recorder', name: a?.name || '', address: a?.address || '', port: a?.port || '', username: a?.username || '', password: '',
  serialNumber: a?.serialNumber || '', location: a?.location || '', notes: a?.notes || '', handover: a ? a.handover : true
})
const saving = ref(false)
const error = ref('')
const kinds = ACCESS_KINDS.map((value) => ({ value, label: accessKindLabel[value] }))
const names = { recorder: 'NVR Hikvision 16 channel', camera: 'Kamera IP, 16 unit', wifi: 'WiFi kantor', app: 'Aplikasi Hik-Connect', server: 'Server lokal', technician: 'Akun teknisi NVR', other: 'Nama perangkat' }
function pickKind(kind) {
  if (form.handover === (form.kind !== 'technician')) form.handover = kind !== 'technician'
  form.kind = kind
}
async function save() {
  if (!form.productId) { error.value = 'Pilih proyeknya dulu.'; return }
  saving.value = true
  error.value = ''
  try {
    const { productId, ...body } = form
    await $fetch(a ? `/api/device-access/${a.id}` : `/api/products/${productId}/access`, { method: a ? 'PUT' : 'POST', body })
    useToast().success(a ? 'Akses diubah' : 'Akses disimpan')
    emit('saved', Number(productId))
  } catch (e) {
    error.value = e.data?.statusMessage || 'Akses gagal disimpan. Coba lagi.'
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <AppModal :title="a ? 'Ubah akses' : 'Tambah akses'" :subtitle="a?.name || ''" size="lg" @close="$emit('close')">
    <form class="space-y-3" autocomplete="off" @submit.prevent="save">
      <div v-if="!projectId"><label class="label">Proyek</label><AppSelect v-model="form.productId" :options="projects" placeholder="Pilih proyek" search-placeholder="Cari proyek atau pelanggan" /></div>
      <div class="grid gap-3 sm:grid-cols-2">
        <div><label class="label">Jenis</label><AppSelect :model-value="form.kind" :options="kinds" @update:model-value="pickKind" /></div>
        <div><label class="label" for="ac-name">Nama</label><input id="ac-name" v-model="form.name" class="input" required maxlength="120" :placeholder="names[form.kind]" /></div>
        <div><label class="label" for="ac-host">Alamat IP atau domain</label><input id="ac-host" v-model="form.address" class="input" maxlength="200" placeholder="192.168.1.64" autocapitalize="off" spellcheck="false" /></div>
        <div><label class="label" for="ac-port">Port</label><input id="ac-port" v-model="form.port" class="input" maxlength="20" inputmode="numeric" placeholder="Opsional" /></div>
        <div><label class="label" for="ac-user">Username</label><input id="ac-user" v-model="form.username" class="input" maxlength="120" autocomplete="off" autocapitalize="off" spellcheck="false" placeholder="admin" /></div>
        <div>
          <label class="label" for="ac-pass">{{ a?.hasPassword ? 'Password baru' : 'Password' }}</label>
          <div class="relative">
            <input id="ac-pass" v-model="form.password" class="input pr-24" maxlength="200" autocomplete="off" autocapitalize="off" spellcheck="false" :placeholder="a?.hasPassword ? 'Kosong berarti tetap' : ''" />
            <button type="button" class="link-action absolute inset-y-0 right-3" @click="form.password = randomPassword()">Buat acak</button>
          </div>
        </div>
        <div><label class="label" for="ac-sn">Nomor seri</label><input id="ac-sn" v-model="form.serialNumber" class="input" maxlength="120" placeholder="Opsional" /></div>
        <div><label class="label" for="ac-loc">Lokasi</label><input id="ac-loc" v-model="form.location" class="input" maxlength="120" placeholder="Ruang server" /></div>
      </div>
      <p v-if="isWeakPassword(form.password)" class="note-box bg-amber-100 text-amber-800">Password ini bawaan pabrik atau mudah ditebak. Sebaiknya ganti sebelum diserahkan.</p>
      <div><label class="label" for="ac-notes">Catatan</label><input id="ac-notes" v-model="form.notes" class="input" maxlength="500" placeholder="Email pemulihan atau hal lain" /></div>
      <AppSwitch v-model="form.handover" label="Serahkan ke pelanggan" hint="Matikan untuk akun khusus teknisi OCN." />
      <p v-if="a?.received" class="note-box bg-amber-100 text-amber-800">Akses ini sudah diterima pelanggan. Kalau alamat, username, atau passwordnya diubah, pelanggan perlu menerima ulang. Password lama tetap tersimpan.</p>
      <p v-if="error" class="note-box bg-red-100 text-red-600" role="alert">{{ error }}</p>
      <div class="flex justify-end gap-2 pt-1">
        <button type="button" class="btn-secondary" @click="$emit('close')">Batal</button>
        <button type="submit" class="btn-primary" :disabled="saving"><CheckIcon />{{ saving ? 'Menyimpan…' : 'Simpan' }}</button>
      </div>
    </form>
  </AppModal>
</template>
