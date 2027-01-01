<script setup>
import { ArchiveBoxArrowDownIcon, ArchiveBoxIcon, ArrowsPointingInIcon, ChatBubbleLeftRightIcon, PencilSquareIcon, PlusIcon, TrashIcon } from '@heroicons/vue/24/outline'
import { CUSTOMER_HISTORY_TABS, historyTypeLabel } from '~/utils/customers.js'
import { shortDate } from '~/utils/dateText.js'
import { whatsappUrl } from '~/utils/whatsapp.js'

const route = useRoute()
const id = route.params.id
const { data: customer, refresh, error } = await useFetch(`/api/customers/${id}`)
if (error.value?.statusCode === 404) throw createError({ statusCode: 404, statusMessage: 'Pelanggan tidak ditemukan', fatal: true })
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const today = todayStr()

const tab = ref('all')
const rows = computed(() => (customer.value?.history || []).filter((r) => tab.value === 'all' || r.type === tab.value))
const { page, pageSize, totalPages, total, rangeStart, rangeEnd, paged, reset } = usePagination(rows, 25)
watch(tab, reset)

const MONTHS = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember']
const since = computed(() => {
  const d = customer.value?.firstDate
  return d ? `Pelanggan sejak ${MONTHS[Number(d.slice(5, 7)) - 1]} ${d.slice(0, 4)}` : 'Belum ada pekerjaan'
})
const facts = computed(() => [
  { label: 'Nama kontak', value: customer.value.contactName },
  { label: 'WhatsApp', value: customer.value.phone, href: customer.value.phone ? whatsappUrl(customer.value.phone) : '' },
  { label: 'Alamat', value: customer.value.address },
  { label: 'Nama pengirim transfer', value: customer.value.payerNames.join('\n') },
  ...(customer.value.notes ? [{ label: 'Catatan', value: customer.value.notes }] : [])
])
const newRab = `/rab?baru=1&pelanggan=${id}`

const editing = ref(false)
const merging = ref(false)
const others = ref([])
async function openMerge() {
  const { customers } = await $fetch('/api/customers')
  others.value = customers.filter((c) => c.id !== customer.value.id)
  merging.value = true
}
async function merged(c) {
  merging.value = false
  useToast().success(`Digabung ke ${c.name}.`)
  if (c.id === customer.value.id) await refresh()
  else await navigateTo(`/customers/${c.id}`, { replace: true })
}
async function saved() {
  editing.value = false
  await refresh()
  useToast().success('Data pelanggan tersimpan.')
}
async function archive(archived) {
  try {
    await $fetch(`/api/customers/${id}`, { method: 'PUT', body: { archived } })
    await refresh()
    useToast().success(archived ? 'Pelanggan diarsipkan.' : 'Pelanggan aktif lagi.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan')
  }
}
async function remove() {
  if (!(await useConfirm().confirm(`Hapus pelanggan "${customer.value.name}"?`))) return
  try {
    await $fetch(`/api/customers/${id}`, { method: 'DELETE' })
    await navigateTo('/customers')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}
const menu = computed(() => [
  { label: 'Ubah data', icon: PencilSquareIcon, onClick: () => { editing.value = true } },
  isAdmin.value && { label: 'Gabungkan', hint: 'Dengan data pelanggan lain', icon: ArrowsPointingInIcon, onClick: openMerge },
  customer.value.archivedAt
    ? { label: 'Aktifkan lagi', icon: ArchiveBoxArrowDownIcon, onClick: () => archive(false) }
    : { label: 'Arsipkan', hint: 'Riwayatnya tetap tersimpan', icon: ArchiveBoxIcon, onClick: () => archive(true) },
  isAdmin.value && !customer.value.recordCount && { label: 'Hapus pelanggan', icon: TrashIcon, danger: true, onClick: remove }
])
</script>

<template>
  <div v-if="customer" class="space-y-3 md:space-y-4">
    <div>
      <NuxtLink to="/customers" class="link-action">‹ Pelanggan</NuxtLink>
      <div class="mt-0.5 flex items-start justify-between gap-3">
        <div class="min-w-0">
          <h1 class="page-title break-words">{{ customer.name }}</h1>
          <p class="text-sm text-ink-500">{{ since }}<template v-if="customer.archivedAt">, diarsipkan</template></p>
        </div>
        <div class="flex shrink-0 items-center gap-2">
          <button type="button" class="btn-secondary hidden md:inline-flex" @click="editing = true">Ubah data</button>
          <NuxtLink :to="newRab" class="btn-primary hidden md:inline-flex"><PlusIcon />Buat RAB</NuxtLink>
          <RowMenu :items="menu" label="Aksi pelanggan" />
        </div>
      </div>
      <div class="mt-3 grid grid-cols-2 gap-2 md:hidden">
        <a v-if="customer.phone" :href="whatsappUrl(customer.phone)" target="_blank" rel="noopener" class="btn-secondary"><ChatBubbleLeftRightIcon />WhatsApp</a>
        <button v-else type="button" class="btn-secondary" @click="editing = true">Isi nomor</button>
        <NuxtLink :to="newRab" class="btn-primary"><PlusIcon />Buat RAB</NuxtLink>
      </div>
    </div>

    <div class="grid items-start gap-3 md:gap-4 lg:grid-cols-[minmax(0,1fr)_23rem] lg:grid-rows-[auto_1fr] lg:gap-6">
      <section class="panel-dark p-5 lg:col-start-2 lg:row-start-1">
        <p class="text-sm text-ink-300">Sudah dibayar</p>
        <p class="text-2xl font-semibold tracking-[-0.02em]">{{ formatIDR(customer.paid) }}</p>
        <dl class="mt-4 space-y-2 text-sm">
          <div class="flex justify-between gap-3"><dt class="text-ink-300">Belum dibayar</dt><dd class="font-semibold">{{ formatIDR(customer.unpaid) }}</dd></div>
          <div class="flex justify-between gap-3"><dt class="text-ink-300">RAB menunggu jawaban</dt><dd class="font-semibold">{{ formatIDR(customer.waiting) }}</dd></div>
        </dl>
      </section>

      <div class="min-w-0 space-y-3 md:space-y-4 lg:col-start-1 lg:row-span-2 lg:row-start-1">
        <div class="tab-bar" role="group" aria-label="Jenis riwayat">
          <button v-for="t in CUSTOMER_HISTORY_TABS" :key="t.id" type="button" class="tab" :class="tab === t.id ? 'tab--active' : ''" :aria-pressed="tab === t.id" @click="tab = t.id">{{ t.label }}</button>
        </div>
        <section class="panel overflow-hidden" aria-label="Riwayat">
          <p v-if="!rows.length" class="px-6 py-12 text-center text-sm text-ink-500">{{ tab === 'all' ? 'Belum ada riwayat. Mulai dengan Buat RAB.' : `Belum ada ${historyTypeLabel[tab] === 'RAB' ? 'RAB' : historyTypeLabel[tab].toLowerCase()}.` }}</p>
          <ul v-else class="divide-y divide-ink-200">
            <li v-for="r in paged" :key="r.key">
              <NuxtLink :to="r.to" class="grid grid-cols-[minmax(0,1fr)_auto] gap-x-3 gap-y-1 px-4 py-3.5 text-sm hover:bg-ink-50 md:grid-cols-[5.5rem_5.5rem_minmax(0,1fr)_8.5rem_7.5rem] md:items-center md:px-6">
                <span class="hidden text-ink-500 md:block">{{ shortDate(r.date, today) || '–' }}</span>
                <span class="hidden text-ink-500 md:block">{{ historyTypeLabel[r.type] }}</span>
                <span class="min-w-0"><span class="block font-semibold break-words">{{ r.title }}</span><span class="block text-xs text-ink-500 md:hidden">{{ [historyTypeLabel[r.type], shortDate(r.date, today)].filter(Boolean).join(', ') }}</span></span>
                <span class="grid justify-items-end gap-1 md:contents">
                  <span class="order-2 md:order-1"><span class="badge whitespace-nowrap" :class="r.badge">{{ r.tag }}</span></span>
                  <span class="order-1 whitespace-nowrap text-right font-semibold md:order-2">{{ r.amount == null ? '–' : formatIDR(r.amount) }}</span>
                </span>
              </NuxtLink>
            </li>
          </ul>
          <AppPagination v-if="total > 25" v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
        </section>
      </div>

      <section class="panel p-5 lg:col-start-2 lg:row-start-2">
        <h2 class="panel-title">Data pelanggan</h2>
        <dl class="divide-y divide-ink-200">
          <div v-for="f in facts" :key="f.label" class="py-3">
            <dt class="text-xs text-ink-500">{{ f.label }}</dt>
            <dd class="whitespace-pre-line break-words text-sm font-medium" :class="f.value ? '' : '!font-normal text-ink-500'"><a v-if="f.href" :href="f.href" target="_blank" rel="noopener" class="hover:text-accent-600">{{ f.value }}</a><template v-else>{{ f.value || 'Belum diisi' }}</template></dd>
          </div>
        </dl>
        <p class="border-t border-ink-200 pt-3 text-xs text-ink-500">Uang masuk dari nama pengirim ini dikenali saat rekonsiliasi akhir bulan.</p>
      </section>
    </div>

    <CustomerFormModal v-if="editing" :customer="customer" @close="editing = false" @saved="saved" />
    <CustomerMergeModal v-if="merging" :pair="[customer]" pick :others="others" @close="merging = false" @merged="merged" />
  </div>
</template>
