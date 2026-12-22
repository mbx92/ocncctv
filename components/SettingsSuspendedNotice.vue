<script setup>
import { CheckIcon } from '@heroicons/vue/24/outline'
import { addDays } from '~/utils/subscriptions.js'
import { NOTICE_FIELDS, normalizeNotice, renderGrace, renderNotice } from '~/utils/suspendedNotice.js'

// Halaman yang dilihat pengunjung saat layanan klien ditangguhkan lewat Traefik.
const { data } = await useFetch('/api/coolify/notice')
const form = ref({ ...data.value })
const saving = ref(false)
const view = ref('off')
const VIEWS = { off: 'Dijeda', grace: 'Masa tenggang', last: 'Hari terakhir' }
const today = useState('noticePreviewDay', () => todayStr()).value
const preview = computed(() => {
  const n = normalizeNotice(form.value)
  const site = 'situs-klien.com'
  if (view.value === 'off') return renderNotice(n, { site, since: today })
  return renderGrace(n, { site, today, suspendOn: addDays(today, view.value === 'last' ? 1 : 3), suspendDays: 7 })
})

async function save() {
  saving.value = true
  try {
    form.value = await $fetch('/api/coolify/notice', { method: 'PUT', body: form.value })
    useToast().success('Halaman pemberitahuan disimpan')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan')
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <form class="panel" @submit.prevent="save">
    <div class="panel-header"><span class="panel-title">Halaman pemberitahuan</span></div>
    <div class="p-4 space-y-3">
      <p class="text-xs text-ink-500">Dilihat semua pengunjung domain yang ditangguhkan, bukan hanya klien. Jangan tulis nominal atau nomor invoice. Judul dan pesan hanya dipakai saat dijeda; halaman masa tenggang mengisi tanggalnya sendiri.</p>
      <div><label class="label" for="notice-title">Judul</label><input id="notice-title" v-model="form.title" class="input" :maxlength="NOTICE_FIELDS.title.max" /></div>
      <div><label class="label" for="notice-message">Pesan</label><textarea id="notice-message" v-model="form.message" class="input" rows="2" :maxlength="NOTICE_FIELDS.message.max" /></div>
      <div class="grid sm:grid-cols-3 gap-3">
        <div><label class="label" for="notice-provider">Nama penyedia</label><input id="notice-provider" v-model="form.provider" class="input" :maxlength="NOTICE_FIELDS.provider.max" /></div>
        <div><label class="label" for="notice-wa">Nomor WhatsApp</label><input id="notice-wa" v-model="form.wa" class="input" :maxlength="NOTICE_FIELDS.wa.max" placeholder="0812-xxxx-xxxx" /></div>
        <div><label class="label" for="notice-button">Teks tombol</label><input id="notice-button" v-model="form.button" class="input" :maxlength="NOTICE_FIELDS.button.max" /></div>
      </div>
      <div>
        <div class="flex flex-wrap items-center gap-2 mb-2">
          <span class="label !mb-0 mr-1">Pratinjau</span>
          <button v-for="(label, key) in VIEWS" :key="key" type="button" class="badge" :class="view === key ? 'bg-accent-600 text-white' : 'bg-ink-100 text-ink-600'" :aria-pressed="view === key" @click="view = key">{{ label }}</button>
        </div>
        <iframe :srcdoc="preview" sandbox="" title="Pratinjau halaman pemberitahuan" class="w-full h-[42rem] rounded-lg border border-ink-200" />
      </div>
      <button type="submit" class="btn-primary" :disabled="saving"><CheckIcon class="w-4 h-4" />{{ saving ? 'Menyimpan…' : 'Simpan' }}</button>
    </div>
  </form>
</template>
