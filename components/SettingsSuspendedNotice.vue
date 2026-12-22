<script setup>
import { CheckIcon } from '@heroicons/vue/24/outline'
import { NOTICE_FIELDS, normalizeNotice, renderNotice } from '~/utils/suspendedNotice.js'

// Halaman yang dilihat pengunjung saat layanan klien ditangguhkan lewat Traefik.
const { data } = await useFetch('/api/coolify/notice')
const form = ref({ ...data.value })
const saving = ref(false)
const preview = computed(() => renderNotice(normalizeNotice(form.value)))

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
      <p class="text-xs text-ink-500">Dilihat semua pengunjung domain yang ditangguhkan, bukan hanya klien. Jangan tulis nominal atau nomor invoice.</p>
      <div><label class="label" for="notice-title">Judul</label><input id="notice-title" v-model="form.title" class="input" :maxlength="NOTICE_FIELDS.title.max" /></div>
      <div><label class="label" for="notice-message">Pesan</label><textarea id="notice-message" v-model="form.message" class="input" rows="2" :maxlength="NOTICE_FIELDS.message.max" /></div>
      <div class="grid sm:grid-cols-3 gap-3">
        <div><label class="label" for="notice-provider">Nama penyedia</label><input id="notice-provider" v-model="form.provider" class="input" :maxlength="NOTICE_FIELDS.provider.max" /></div>
        <div><label class="label" for="notice-wa">Nomor WhatsApp</label><input id="notice-wa" v-model="form.wa" class="input" :maxlength="NOTICE_FIELDS.wa.max" placeholder="0812-xxxx-xxxx" /></div>
        <div><label class="label" for="notice-button">Teks tombol</label><input id="notice-button" v-model="form.button" class="input" :maxlength="NOTICE_FIELDS.button.max" /></div>
      </div>
      <div>
        <div class="label">Pratinjau</div>
        <iframe :srcdoc="preview" sandbox="" title="Pratinjau halaman pemberitahuan" class="w-full h-80 rounded-lg border border-ink-200" />
      </div>
      <button type="submit" class="btn-primary" :disabled="saving"><CheckIcon class="w-4 h-4" />{{ saving ? 'Menyimpan…' : 'Simpan' }}</button>
    </div>
  </form>
</template>
