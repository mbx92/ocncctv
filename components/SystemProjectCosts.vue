<script setup>
import { PlusIcon, ArrowTopRightOnSquareIcon } from '@heroicons/vue/24/outline'
import { isPersonalCategory } from '~/utils/personalExpense.js'
import { systemCostKindLabel } from '~/utils/revenueShare.js'

// Biaya proyek = pengeluaran yang ditautkan ke proyek sistem ini (menu Pengeluaran).
const props = defineProps({ project: { type: Object, required: true } })
const emit = defineEmits(['changed'])

const exec = computed(() => props.project.execution)
const { data: categories } = await useFetch('/api/expense-categories', { default: () => [] })
const usable = computed(() => (categories.value || []).filter((c) => !['technician', 'machine', 'electricity'].includes(c.key) && !isPersonalCategory(c)))

const form = ref(null)
const saving = ref(false)

function openAdd() {
  form.value = {
    date: new Date().toISOString().slice(0, 10),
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
  return s.contractValue > 0 ? Math.round((s.grossProfit / s.contractValue) * 1000) / 10 : 0
})
</script>

<template>
  <div class="space-y-4">
    <div class="grid grid-cols-2 lg:grid-cols-4 gap-3">
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Nilai kontrak</div>
        <div class="font-bold font-mono tabular-nums">{{ formatIDR(exec.summary.contractValue) }}</div>
      </div>
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Biaya tercatat</div>
        <div class="font-bold font-mono tabular-nums">{{ formatIDR(exec.summary.expenseTotal) }}</div>
      </div>
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Estimasi biaya tim (penawaran)</div>
        <div class="font-bold font-mono tabular-nums text-ink-600">{{ formatIDR(exec.summary.estimatedCost) }}</div>
      </div>
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Laba kotor</div>
        <div class="font-bold font-mono tabular-nums" :class="exec.summary.grossProfit < 0 ? 'text-red-600' : 'text-emerald-700'">{{ formatIDR(exec.summary.grossProfit) }}</div>
        <div class="text-xs text-ink-400">{{ margin }}% · kontrak − biaya tercatat</div>
      </div>
    </div>
    <div class="panel">
      <div class="panel-header">
        <div>
          <span class="panel-title">Biaya proyek</span>
          <p class="text-xs text-ink-500">Tercatat juga di menu Pengeluaran (masuk laporan keuangan).</p>
        </div>
        <div class="flex gap-2">
          <NuxtLink to="/expenses" class="btn-secondary"><ArrowTopRightOnSquareIcon class="w-4 h-4" /><span class="hidden sm:inline">Pengeluaran</span></NuxtLink>
          <button type="button" class="btn-primary" @click="openAdd"><PlusIcon class="w-4 h-4" />Catat biaya</button>
        </div>
      </div>
      <div class="overflow-x-auto">
        <table class="table-std">
          <thead><tr><th>Tanggal</th><th>Keterangan</th><th>Kategori</th><th class="text-right">Jumlah</th></tr></thead>
          <tbody>
            <tr v-for="e in exec.expenses" :key="e.id">
              <td class="whitespace-nowrap">{{ formatDate(e.date) }}</td>
              <td>
                {{ e.description }}
                <span v-if="e.systemCostKind" class="badge ml-1" :class="e.systemCostKind === 'partner_payout' ? 'bg-violet-50 text-violet-700' : 'bg-amber-50 text-amber-700'">{{ systemCostKindLabel(e.systemCostKind) }}</span>
              </td>
              <td class="text-ink-500">{{ e.categoryName || e.category }}</td>
              <td class="num">{{ formatIDR(e.amount) }}</td>
            </tr>
            <tr v-if="!exec.expenses.length"><td colspan="4" class="text-center text-ink-500 py-6">Belum ada biaya. Contoh: server, domain, lisensi, freelancer.</td></tr>
          </tbody>
        </table>
      </div>
    </div>

    <AppModal v-if="form" title="Catat biaya proyek" @close="form = null">
      <form class="space-y-3" @submit.prevent="save">
        <div class="grid grid-cols-2 gap-3">
          <div><label class="label">Tanggal</label><DateInput v-model="form.date" required /></div>
          <div>
            <label class="label">Kategori</label>
            <AppSelect v-model="form.category" :options="usable.map((c) => ({ value: c.key, label: c.name }))" placeholder="Pilih kategori" search-placeholder="Cari kategori…" />
          </div>
        </div>
        <div><label class="label">Keterangan</label><input v-model="form.description" class="input" required placeholder="Sewa VPS 3 bulan" /></div>
        <div><label class="label">Jumlah</label><IdrInput v-model="form.amount" required /></div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="form = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving">Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
