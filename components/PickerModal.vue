<script setup>
import { MagnifyingGlassIcon, PlusIcon } from '@heroicons/vue/24/outline'

// Dialog pilih banyak barang: dipakai katalog supplier dan barang stok.
// Tabel di desktop, daftar di HP; yang dipilih tetap tersimpan saat pindah halaman.
const props = defineProps({
  title: { type: String, required: true },
  subtitle: { type: String, default: '' },
  searchPlaceholder: { type: String, default: 'Nama barang' },
  columns: { type: Array, required: true }, // [{ key, label, num }], kolom pertama = nama
  rows: { type: Array, required: true }, // [{ key, item, title, note, meta, value, valueNote, cells }]
  emptyText: { type: String, default: 'Tidak ada barang yang cocok.' },
  loading: { type: Boolean, default: false },
  total: { type: Number, required: true },
  pageSizes: { type: Array, default: () => [10, 30, 50, 100] }
})
const emit = defineEmits(['close', 'add'])
const search = defineModel('search', { type: String, default: '' })
const page = defineModel('page', { type: Number, default: 1 })
const pageSize = defineModel('pageSize', { type: Number, default: 10 })

const searchEl = ref(null)
// Di HP papan ketik jangan langsung menutup daftar.
onMounted(() => nextTick(() => { if (window.matchMedia('(min-width: 768px)').matches) searchEl.value?.focus() }))

const selected = ref(new Map())
const totalPages = computed(() => Math.max(1, Math.ceil(props.total / pageSize.value)))
const allSelected = computed(() => props.rows.length > 0 && props.rows.every((r) => selected.value.has(r.key)))
const someSelected = computed(() => props.rows.some((r) => selected.value.has(r.key)))

function setRows(rows, on) {
  const next = new Map(selected.value)
  for (const r of rows) on ? next.set(r.key, r.item) : next.delete(r.key)
  selected.value = next
}
const toggle = (row) => setRows([row], !selected.value.has(row.key))

function confirmAdd() {
  if (!selected.value.size) return
  emit('add', [...selected.value.values()])
  emit('close')
}
</script>

<template>
  <AppModal :title="title" :subtitle="subtitle" size="xl" @close="emit('close')">
    <div class="space-y-3">
      <div class="grid grid-cols-2 gap-2 sm:flex">
        <div class="relative col-span-2 sm:flex-1">
          <input ref="searchEl" v-model="search" class="input pr-9" type="search" autocomplete="off" :placeholder="searchPlaceholder" :aria-label="searchPlaceholder" />
          <MagnifyingGlassIcon class="pointer-events-none absolute right-3 top-1/2 h-4 w-4 -translate-y-1/2 text-ink-500" />
        </div>
        <slot name="filters" />
      </div>
      <slot name="note" />

      <p v-if="loading && !rows.length" class="py-10 text-center text-sm text-ink-500" role="status">Memuat…</p>
      <div v-else-if="!rows.length" class="py-10 text-center text-sm text-ink-500"><slot name="empty">{{ emptyText }}</slot></div>
      <template v-else>
        <ul class="divide-y divide-ink-200 md:hidden" :class="loading ? 'opacity-60' : ''">
          <li v-for="r in rows" :key="r.key">
            <label class="flex items-start gap-3 py-3">
              <input type="checkbox" class="check mt-0.5" :checked="selected.has(r.key)" @change="toggle(r)" />
              <span class="min-w-0 flex-1">
                <span class="block break-words text-sm font-medium">{{ r.title }}</span>
                <span v-if="r.note" class="block text-xs text-ink-500">{{ r.note }}</span>
                <span v-if="r.meta" class="block text-xs text-ink-600">{{ r.meta }}</span>
              </span>
              <span class="shrink-0 text-right text-sm font-semibold">{{ r.value }}<span v-if="r.valueNote" class="block text-xs font-normal text-ink-500">{{ r.valueNote }}</span></span>
            </label>
          </li>
        </ul>
        <div class="hidden overflow-hidden rounded-panel border border-ink-200 md:block" :class="loading ? 'opacity-60' : ''">
          <table class="table-std">
            <thead class="bg-ink-50">
              <tr>
                <th class="w-10"><input type="checkbox" class="check align-middle" aria-label="Pilih semua di halaman ini" :checked="allSelected" :indeterminate="someSelected && !allSelected" @change="setRows(rows, !allSelected)" /></th>
                <th v-for="c in columns" :key="c.key" :class="c.num ? 'text-right' : ''">{{ c.label }}</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="r in rows" :key="r.key" class="cursor-pointer hover:bg-ink-50" @click="toggle(r)">
                <td @click.stop><input type="checkbox" class="check align-middle" :aria-label="`Pilih ${r.title}`" :checked="selected.has(r.key)" @change="toggle(r)" /></td>
                <td><span class="block font-medium">{{ r.title }}</span><span v-if="r.note" class="block text-xs text-ink-500">{{ r.note }}</span></td>
                <td v-for="c in columns.slice(1, -1)" :key="c.key">{{ r.cells[c.key] || '–' }}</td>
                <td class="num font-medium">{{ r.value }}<span v-if="r.valueNote" class="block text-xs font-normal text-ink-500">{{ r.valueNote }}</span></td>
              </tr>
            </tbody>
          </table>
        </div>
      </template>
      <AppPagination
        v-if="total > pageSizes[0]"
        v-model:page="page"
        v-model:page-size="pageSize"
        class="!border-0 !px-0 !py-0"
        :total-pages="totalPages"
        :total="total"
        :range-start="(page - 1) * pageSize + 1"
        :range-end="Math.min(page * pageSize, total)"
        :page-size-options="pageSizes"
      />
    </div>
    <div class="sticky bottom-0 -mx-4 -mb-4 mt-3 flex flex-wrap items-center gap-2 bg-white px-4 py-3 sm:-mx-5 sm:-mb-5 sm:px-5 sm:pb-5">
      <p class="w-full text-center text-sm text-ink-500 sm:mr-auto sm:w-auto" role="status">
        {{ selected.size ? `${selected.size} barang dipilih` : 'Belum ada yang dipilih' }}
        <button v-if="selected.size" type="button" class="link-action ml-1.5" @click="selected = new Map()">Kosongkan</button>
      </p>
      <button type="button" class="btn-secondary" @click="emit('close')">Batal</button>
      <button type="button" class="btn-primary flex-1 sm:flex-none" :disabled="!selected.size" @click="confirmAdd"><PlusIcon />{{ selected.size ? `Tambahkan ${selected.size} barang` : 'Tambahkan' }}</button>
    </div>
  </AppModal>
</template>
