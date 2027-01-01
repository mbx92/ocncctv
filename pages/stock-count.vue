<script setup>
import { ArrowLeftIcon, CheckIcon, ClockIcon, MagnifyingGlassIcon, PlusIcon, TrashIcon } from '@heroicons/vue/24/outline'
import { shortDate } from '~/utils/dateText.js'

// Stok opname: isi jumlah fisik, periksa selisihnya, lalu simpan sebagai stok baru.
// Isian disimpan di perangkat supaya hitungan di gudang tidak hilang saat aplikasi tertutup.
const DRAFT_KEY = 'ocn-stock-count'
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
if (!isAdmin.value) await navigateTo('/products', { replace: true })

const [{ data: packaging, refresh: refreshPackaging }, { data: materials, refresh: refreshMaterials }] = await Promise.all([
  useFetch('/api/packaging'),
  useFetch('/api/materials')
])
const { data: history, refresh: refreshHistory } = await useFetch('/api/stock/counts', { default: () => [] })

const today = todayStr()
const freshDraft = () => ({ date: today, note: '', counts: {}, seen: {}, extras: [] })
const draft = ref(freshDraft())
onMounted(() => {
  try {
    const saved = JSON.parse(localStorage.getItem(DRAFT_KEY) || 'null')
    if (saved?.counts && saved?.seen && Array.isArray(saved.extras)) draft.value = { ...freshDraft(), ...saved }
  } catch { /* isian rusak: mulai kosong */ }
  watch(draft, (v) => {
    try { localStorage.setItem(DRAFT_KEY, JSON.stringify(v)) } catch { /* penyimpanan penuh atau diblokir */ }
  }, { deep: true })
})

const isCount = (v) => Number.isInteger(v) && v >= 0
const items = computed(() => [
  ...(packaging.value || []).map((p) => ({ ...p, itemType: 'packaging', key: `packaging:${p.id}` })),
  ...(materials.value || []).map((m) => ({ ...m, itemType: 'material', key: `material:${m.id}` }))
])
const counted = computed(() => items.value.filter((i) => isCount(draft.value.counts[i.key])))
const diffOf = (i) => (isCount(draft.value.counts[i.key]) ? draft.value.counts[i.key] - i.stockQuantity : null)
const extras = computed(() => draft.value.extras.filter((e) => e.name.trim() && isCount(e.counted)))
const changed = computed(() => counted.value.filter((i) => diffOf(i) !== 0))
const dirty = computed(() => counted.value.length + draft.value.extras.length > 0)

const search = ref('')
const show = ref('')
const SHOW_OPTIONS = [{ value: '', label: 'Semua' }, { value: 'todo', label: 'Belum dihitung' }, { value: 'changed', label: 'Ada selisih' }]
const groups = computed(() => {
  const q = search.value.trim().toLowerCase()
  const shown = items.value.filter((i) =>
    (!q || i.name.toLowerCase().includes(q)) &&
    (!show.value || (show.value === 'todo' ? diffOf(i) === null : diffOf(i))))
  return [
    { type: 'packaging', label: 'Barang jual', rows: shown.filter((i) => i.itemType === 'packaging') },
    { type: 'material', label: 'Perlengkapan pasang', rows: shown.filter((i) => i.itemType === 'material') }
  ].filter((g) => g.rows.length)
})
function setCount(item, raw) {
  const { counts, seen } = draft.value
  if (raw === '') {
    delete counts[item.key]
    delete seen[item.key]
    return
  }
  counts[item.key] = Number(raw)
  seen[item.key] = item.stockQuantity
}
const addExtra = () => draft.value.extras.push({ id: Date.now(), itemType: 'packaging', name: '', unit: 'pcs', counted: null, pricePerUnit: 0 })
const removeExtra = (id) => { draft.value.extras = draft.value.extras.filter((e) => e.id !== id) }

const signed = (n) => `${n > 0 ? '+' : ''}${formatNumber(n)}`
const diffTone = (n) => (n > 0 ? 'text-emerald-700' : n < 0 ? 'text-red-600' : 'text-ink-500')

const reviewing = ref(false)
const busy = ref(false)
const errorMsg = ref('')
function review() {
  const bad = items.value.find((i) => draft.value.counts[i.key] !== undefined && !isCount(draft.value.counts[i.key]))
  if (bad) return useToast().error(`Jumlah "${bad.name}" harus angka bulat, 0 atau lebih`)
  if (extras.value.length !== draft.value.extras.length) return useToast().error('Lengkapi nama dan jumlah barang baru, atau hapus barisnya')
  errorMsg.value = ''
  reviewing.value = true
}
async function save() {
  busy.value = true
  errorMsg.value = ''
  try {
    await $fetch('/api/stock/counts', {
      method: 'POST',
      body: {
        date: draft.value.date,
        note: draft.value.note,
        lines: [
          ...counted.value.map((i) => ({ itemType: i.itemType, itemId: i.id, counted: draft.value.counts[i.key], expected: draft.value.seen[i.key] })),
          ...extras.value.map(({ id: _id, ...e }) => e)
        ]
      }
    })
    draft.value = freshDraft()
    reviewing.value = false
    useToast().success('Stok opname tersimpan. Stok sudah disesuaikan.')
    await Promise.all([refreshPackaging(), refreshMaterials(), refreshHistory()])
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan stok opname'
    if (e.statusCode === 409) {
      // Tampilkan selisih terhadap stok terbaru; simpan berikutnya memakai angka itu.
      await Promise.all([refreshPackaging(), refreshMaterials()])
      for (const i of counted.value) draft.value.seen[i.key] = i.stockQuantity
    }
  } finally {
    busy.value = false
  }
}
async function clearDraft() {
  if (await useConfirm().confirm('Semua jumlah yang sudah diisi akan dihapus. Stok tidak berubah.', { title: 'Kosongkan isian', confirmText: 'Kosongkan' })) draft.value = freshDraft()
}

const showHistory = ref(false)
const changedLines = (c) => c.lines.filter((l) => l.counted !== l.before || l.isNew)
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <NuxtLink to="/products" class="link-add"><ArrowLeftIcon />Stok</NuxtLink>
        <h1 class="page-title">Stok opname</h1>
        <p class="mt-0.5 text-sm text-ink-500">Isi jumlah yang benar-benar ada. Barang yang dikosongkan tidak berubah.</p>
      </div>
      <button v-if="history.length" type="button" class="btn-secondary shrink-0" @click="showHistory = true"><ClockIcon />Riwayat</button>
    </div>

    <div class="flex gap-2">
      <div class="relative min-w-0 flex-1 lg:max-w-xs">
        <MagnifyingGlassIcon class="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-ink-400" />
        <input v-model="search" class="input pl-9" type="search" enterkeyhint="search" autocomplete="off" placeholder="Nama barang" aria-label="Cari barang" />
      </div>
      <AppSelect v-model="show" class="w-40 shrink-0" :options="SHOW_OPTIONS" :searchable="false" aria-label="Filter hitungan" />
    </div>

    <section v-for="g in groups" :key="g.type" class="panel overflow-hidden">
      <h2 class="px-4 pt-4 text-sm font-semibold md:px-6">{{ g.label }}</h2>
      <ul class="divide-y divide-ink-200 px-4 md:px-6">
        <li v-for="i in g.rows" :key="i.key" class="flex items-center gap-3 py-3">
          <div class="min-w-0 flex-1">
            <p class="break-words text-sm font-medium">{{ i.name }}</p>
            <p class="text-xs text-ink-500">
              Tercatat {{ formatNumber(i.stockQuantity) }} {{ i.unit }}<span v-if="diffOf(i)" class="font-medium" :class="diffTone(diffOf(i))">, selisih {{ signed(diffOf(i)) }}</span><span v-else-if="diffOf(i) === 0">, sesuai</span>
            </p>
          </div>
          <input :value="draft.counts[i.key] ?? ''" type="number" min="0" step="1" inputmode="numeric" class="input-num !w-24 shrink-0" placeholder="Jumlah" :aria-label="`Jumlah fisik ${i.name}, ${i.unit}`" @input="setCount(i, $event.target.value)" />
        </li>
      </ul>
    </section>
    <p v-if="!groups.length" class="panel p-6 text-center text-sm text-ink-500">Tidak ada barang yang cocok.</p>

    <section class="panel space-y-3 p-4 md:px-6">
      <div>
        <h2 class="text-sm font-semibold">Barang yang belum terdaftar</h2>
        <p class="text-xs text-ink-500">Sisa proyek yang belum ada di daftar. Ditambahkan sebagai barang baru dengan stok awal.</p>
      </div>
      <div v-for="e in draft.extras" :key="e.id" class="space-y-3 rounded-panel border border-ink-200 p-3">
        <div class="flex items-end gap-2">
          <label class="block min-w-0 flex-1"><span class="label">Nama</span><input v-model="e.name" class="input" maxlength="200" placeholder="Kabel RG59 + power" /></label>
          <button type="button" class="btn-secondary shrink-0" :aria-label="`Hapus ${e.name || 'barang baru'}`" @click="removeExtra(e.id)"><TrashIcon /></button>
        </div>
        <div class="grid grid-cols-2 gap-3 md:grid-cols-4">
          <label class="block min-w-0"><span class="label">Jumlah</span><input v-model.number="e.counted" type="number" min="0" step="1" inputmode="numeric" class="input-num" /></label>
          <label class="block min-w-0"><span class="label">Satuan</span><input v-model="e.unit" class="input" maxlength="20" placeholder="pcs atau meter" /></label>
          <div class="min-w-0"><span class="label">Harga modal</span><IdrInput v-model="e.pricePerUnit" input-class="w-full" /></div>
          <div class="min-w-0"><span class="label">Jenis</span><AppSelect v-model="e.itemType" :options="[{ value: 'packaging', label: 'Barang jual' }, { value: 'material', label: 'Perlengkapan' }]" :searchable="false" aria-label="Jenis" /></div>
        </div>
      </div>
      <button type="button" class="link-add" @click="addExtra"><PlusIcon />Tambah barang</button>
    </section>

    <div v-if="dirty" class="sticky bottom-20 z-10 flex items-center justify-between gap-3 rounded-card bg-ink-900 p-3 pl-4 text-sm text-white md:bottom-4">
      <span class="min-w-0">{{ counted.length }} dari {{ items.length }} dihitung<span class="block text-xs text-ink-300">{{ changed.length + extras.length }} berubah</span></span>
      <span class="flex shrink-0 items-center gap-3">
        <button type="button" class="text-sm text-ink-300 hover:text-white" @click="clearDraft">Kosongkan</button>
        <button type="button" class="btn-primary" @click="review"><CheckIcon />Periksa</button>
      </span>
    </div>

    <AppModal v-if="reviewing" title="Simpan stok opname" :subtitle="`${counted.length + extras.length} barang dihitung, ${changed.length + extras.length} berubah`" @close="reviewing = false">
      <form class="space-y-4" @submit.prevent="save">
        <ul v-if="changed.length + extras.length" class="divide-y divide-ink-200 rounded-panel border border-ink-200 px-4">
          <li v-for="i in changed" :key="i.key" class="flex items-center justify-between gap-3 py-2.5 text-sm">
            <span class="min-w-0 break-words">{{ i.name }}</span>
            <span class="shrink-0 text-right">{{ formatNumber(i.stockQuantity) }} jadi <b class="font-semibold">{{ formatNumber(draft.counts[i.key]) }}</b> {{ i.unit }}<span class="block text-xs" :class="diffTone(diffOf(i))">{{ signed(diffOf(i)) }}</span></span>
          </li>
          <li v-for="e in extras" :key="e.id" class="flex items-center justify-between gap-3 py-2.5 text-sm">
            <span class="min-w-0 break-words">{{ e.name }}</span>
            <span class="shrink-0 text-right"><b class="font-semibold">{{ formatNumber(e.counted) }}</b> {{ e.unit }}<span class="block text-xs text-emerald-700">barang baru</span></span>
          </li>
        </ul>
        <p v-else class="text-sm text-ink-500">Semua hitungan sama dengan stok tercatat.</p>
        <label class="block"><span class="label">Tanggal hitung</span><DateInput v-model="draft.date" :max="today" required /></label>
        <label class="block"><span class="label">Catatan</span><input v-model="draft.note" class="input" maxlength="500" placeholder="Opname awal tahun" /></label>
        <p class="text-xs text-ink-500">Opname tidak memotong kas dan tidak bisa dibatalkan. Jika salah hitung, buat opname baru.</p>
        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="reviewing = false">Kembali</button>
          <button type="submit" class="btn-primary" :disabled="busy"><CheckIcon />{{ busy ? 'Menyimpan…' : 'Simpan' }}</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="showHistory" title="Riwayat stok opname" size="lg" @close="showHistory = false">
      <div class="space-y-3">
        <section v-for="c in history" :key="c.id" class="rounded-panel border border-ink-200 p-4">
          <div class="flex items-baseline justify-between gap-3">
            <h3 class="text-sm font-semibold">{{ shortDate(c.date, today) }}</h3>
            <span class="text-xs text-ink-500">{{ c.username }}</span>
          </div>
          <p class="text-xs text-ink-500">{{ c.lines.length }} barang dihitung, {{ changedLines(c).length }} berubah{{ c.note ? `. ${c.note}` : '' }}</p>
          <ul v-if="changedLines(c).length" class="-mb-2 mt-2 divide-y divide-ink-200">
            <li v-for="l in changedLines(c)" :key="l.id" class="flex items-center justify-between gap-3 py-2 text-sm">
              <span class="min-w-0 break-words">{{ l.name }}</span>
              <span class="shrink-0">{{ l.isNew ? 'baru,' : `${formatNumber(l.before)} jadi` }} {{ formatNumber(l.counted) }} {{ l.unit }}</span>
            </li>
          </ul>
        </section>
      </div>
    </AppModal>
  </div>
</template>
