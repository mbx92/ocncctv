<script setup>
import { PlusIcon, CheckIcon } from '@heroicons/vue/24/outline'
import { isPersonalCategory } from '~/utils/personalExpense.js'
import { systemCostKindLabel } from '~/utils/revenueShare.js'
import { shortDate } from '~/utils/dateText.js'

// Biaya proyek = pengeluaran yang ditautkan ke proyek sistem ini (menu Pengeluaran).
const props = defineProps({ project: { type: Object, required: true }, today: { type: String, required: true }, investment: { type: Boolean, default: false } })
const emit = defineEmits(['changed'])

const exec = computed(() => props.project.execution)
const { data: categories } = await useFetch('/api/expense-categories', { default: () => [] })
const usable = computed(() => (categories.value || []).filter((c) => !['technician', 'machine', 'electricity'].includes(c.key) && !isPersonalCategory(c)))

const form = ref(null)
const saving = ref(false)

function openAdd() {
  form.value = {
    date: props.today,
    category: usable.value.find((c) => c.key === 'other')?.key || usable.value[0]?.key || 'other',
    description: '',
    amount: 0,
    systemProjectId: props.project.id
  }
}

async function save() {
  saving.value = true
  try {
    await $fetch('/api/expenses', { method: 'POST', body: form.value })
    form.value = null
    emit('changed')
    useToast().success('Biaya dicatat di Pengeluaran.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan')
  } finally {
    saving.value = false
  }
}

const margin = computed(() => {
  const s = exec.value.summary
  return s.contractValue > 0 ? Math.round((s.grossProfit / s.contractValue) * 100) : null
})
const rows = computed(() => {
  const s = exec.value.summary
  if (props.investment) {
    const inv = props.project.investment?.summary || {}
    return [['Biaya tercatat', s.expenseTotal], ['Hasil diterima', inv.returned || 0], [inv.net >= 0 ? 'Untung bersih' : 'Belum kembali', Math.abs(inv.net || 0)]]
  }
  return [
    s.approvedCrTotal && ['Penawaran', s.quoteValue],
    s.approvedCrTotal && ['Change request', s.approvedCrTotal],
    ['Kontrak', s.contractValue],
    ['Biaya', s.expenseTotal],
    [margin.value == null ? 'Laba' : `Laba, margin ${margin.value}%`, s.grossProfit]
  ].filter(Boolean)
})
const kindBadge = (k) => (k === 'partner_payout' ? 'bg-violet-100 text-violet-700' : 'bg-amber-100 text-amber-700')
</script>

<template>
  <div class="grid grid-cols-1 lg:grid-cols-3 gap-3 md:gap-4 items-start">
    <div class="lg:col-span-2 space-y-3 md:space-y-4 min-w-0">
      <p v-if="!exec.expenses.length" class="panel px-4 py-10 text-center text-sm text-ink-500">Belum ada biaya. Contohnya server, domain, lisensi, atau upah pengembang.</p>
      <div v-else class="panel overflow-hidden">
        <div class="hidden md:block overflow-x-auto">
          <table class="table-std table-roomy">
            <thead><tr><th>Biaya</th><th>Tanggal</th><th>Kategori</th><th class="text-right !pr-6">Jumlah</th></tr></thead>
            <tbody>
              <tr v-for="e in exec.expenses" :key="e.id">
                <td><span class="font-medium">{{ e.description || e.categoryName || 'Biaya' }}</span><span v-if="e.systemCostKind" class="badge ml-2" :class="kindBadge(e.systemCostKind)">{{ systemCostKindLabel(e.systemCostKind) }}</span></td>
                <td class="whitespace-nowrap">{{ shortDate(e.date, today) }}</td>
                <td>{{ e.categoryName || e.category }}</td>
                <td class="num !pr-6 font-medium">{{ formatIDR(e.amount) }}</td>
              </tr>
            </tbody>
          </table>
        </div>
        <ul class="md:hidden divide-y divide-ink-200 px-4">
          <li v-for="e in exec.expenses" :key="e.id" class="flex items-start justify-between gap-3 py-3.5">
            <div class="min-w-0"><p class="text-sm font-semibold break-words">{{ e.description || e.categoryName || 'Biaya' }}</p><p class="text-xs text-ink-500">{{ [shortDate(e.date, today), e.categoryName || e.category].join('  /  ') }}</p></div>
            <div class="shrink-0 text-right"><p class="text-sm font-medium">{{ formatIDR(e.amount) }}</p><span v-if="e.systemCostKind" class="badge mt-1" :class="kindBadge(e.systemCostKind)">{{ systemCostKindLabel(e.systemCostKind) }}</span></div>
          </li>
        </ul>
      </div>
      <div class="flex flex-wrap items-center justify-between gap-3">
        <p class="text-sm text-ink-500">Tercatat juga di <NuxtLink to="/expenses" class="link-action">Pengeluaran</NuxtLink> dan masuk laporan.</p>
        <button type="button" class="btn-secondary" @click="openAdd"><PlusIcon />Catat biaya</button>
      </div>
    </div>
    <section class="panel p-4 md:p-6">
      <h2 class="panel-title">{{ investment ? 'Modal kas' : 'Laba proyek' }}</h2>
      <dl class="mt-3 space-y-2.5 text-sm">
        <div v-for="[k, v] in rows" :key="k" class="flex justify-between gap-3"><dt class="text-ink-500">{{ k }}</dt><dd class="font-medium" :class="v < 0 ? 'text-red-600' : ''">{{ formatIDR(v) }}</dd></div>
        <div v-if="!investment && exec.summary.estimatedCost" class="flex justify-between gap-3 border-t border-ink-200 pt-2.5"><dt class="text-ink-500">Perkiraan biaya tim</dt><dd class="font-medium">{{ formatIDR(exec.summary.estimatedCost) }}</dd></div>
      </dl>
      <p v-if="!investment" class="mt-3 text-xs text-ink-500">Laba dihitung dari kontrak dikurangi biaya yang sudah tercatat.</p>
    </section>

    <AppModal v-if="form" title="Catat biaya proyek" :subtitle="`${project.name}, ${project.customerName}`" @close="form = null">
      <form class="space-y-4" @submit.prevent="save">
        <div class="grid grid-cols-2 gap-4">
          <div class="date-field min-w-0"><span class="label">Tanggal</span><DateInput v-model="form.date" required /></div>
          <div class="min-w-0"><span class="label">Kategori</span><AppSelect v-model="form.category" :options="usable.map((c) => ({ value: c.key, label: c.name }))" placeholder="Pilih kategori" search-placeholder="Cari kategori" required aria-label="Kategori" /></div>
        </div>
        <label class="block"><span class="label">Keterangan</span><input v-model="form.description" class="input" required placeholder="Sewa server 3 bulan" /></label>
        <label class="block"><span class="label">Jumlah</span><IdrInput v-model="form.amount" required /></label>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="form = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving || !form.amount"><CheckIcon />Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
