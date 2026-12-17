<script setup>
import { ArrowRightIcon, PlusIcon, ShareIcon, DocumentDuplicateIcon } from '@heroicons/vue/24/outline'
import { systemQuoteStatusLabel, systemQuoteStatusBadge } from '~/utils/systemQuote.js'
import { CHANGE_REQUEST_STATUSES } from '~/utils/systemExecution.js'

// Tab Ringkasan Proyek Sistem: perlu dilakukan, progres modul, info proyek,
// penawaran (sebelum kontrak) dan aktivitas terbaru.
const props = defineProps({
  project: { type: Object, required: true },
  creating: { type: Boolean, default: false }
})
const emit = defineEmits(['go', 'contract', 'handover', 'edit', 'create-quote', 'share-quote'])

const exec = computed(() => props.project.execution)
const isClosed = computed(() => ['lost', 'cancelled'].includes(props.project.stage))

function localToday() {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}
function dayDiff(from, to) {
  return Math.round((Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / 86400000)
}

// Daftar "Perlu dilakukan": tone red = mendesak, amber = segera, ink = biasa.
const todos = computed(() => {
  const p = props.project
  const ex = exec.value
  if (isClosed.value || !ex) return []
  const today = localToday()
  const list = []
  const quotes = (p.quotes || []).filter((q) => q.status !== 'replaced')

  if (!ex.contractCreated) {
    const draft = quotes.find((q) => q.status === 'draft')
    const sent = quotes.find((q) => q.status === 'sent')
    if (ex.approvedQuote) {
      list.push({ key: 'contract', tone: 'amber', text: `${ex.approvedQuote.number} v${ex.approvedQuote.version} disetujui — buat kontrak untuk menyalin termin & modul`, cta: 'Buat kontrak', emit: ['contract'] })
    } else if (sent) {
      list.push({ key: 'sent', tone: 'ink', text: `${sent.number} v${sent.version} terkirim, menunggu jawaban klien`, cta: 'Buka', to: `/system-projects/quotes/${sent.id}` })
    } else if (draft) {
      list.push({ key: 'draft', tone: 'ink', text: `${draft.number} v${draft.version} masih draf — lengkapi lalu kirim ke klien`, cta: 'Buka', to: `/system-projects/quotes/${draft.id}` })
    } else if (!quotes.length) {
      list.push({ key: 'noquote', tone: 'ink', text: 'Belum ada penawaran — susun dari template modul', cta: 'Penawaran baru', emit: ['create-quote'] })
    }
  }

  for (const pay of ex.payments.filter((x) => x.status === 'invoiced')) {
    const late = pay.dueDate ? dayDiff(pay.dueDate, today) : null
    const when = late == null ? '' : late > 0 ? `lewat jatuh tempo ${late} hari` : late === 0 ? 'jatuh tempo hari ini' : `jatuh tempo ${formatDate(pay.dueDate)} (${-late} hari lagi)`
    list.push({
      key: `pay-${pay.id}`,
      tone: late != null && late > 0 ? 'red' : late != null && late >= -3 ? 'amber' : 'ink',
      text: `${pay.label} sudah ditagih${when ? `, ${when}` : ''} · ${formatIDR(pay.amount)}`,
      cta: 'Catat bayar',
      emit: ['go', 'termin', `pay-${pay.id}`]
    })
  }
  if (ex.contractCreated && !ex.payments.some((x) => x.status === 'invoiced')) {
    const planned = ex.payments.find((x) => x.status === 'planned')
    if (planned) {
      list.push({ key: `plan-${planned.id}`, tone: 'ink', text: `Termin berikutnya: ${planned.label}${planned.trigger ? ` (${planned.trigger})` : ''} · ${formatIDR(planned.amount)}`, cta: 'Tagihkan', emit: ['go', 'termin', `invoice-${planned.id}`] })
    }
  }

  for (const cr of ex.changeRequests.filter((c) => c.status === 'proposed')) {
    list.push({ key: `cr-${cr.id}`, tone: 'amber', text: `CR-${String(cr.seq).padStart(2, '0')} ${cr.title} menunggu keputusan klien`, cta: 'Lihat CR', emit: ['go', 'lingkup'] })
  }

  if (ex.contractCreated && p.targetHandoverAt && !p.handoverAt) {
    const left = dayDiff(today, p.targetHandoverAt)
    const lagging = ex.modules.filter((m) => (m.progress || 0) < 100)
    if (left <= 14 && lagging.length) {
      list.push({
        key: 'target',
        tone: left < 0 ? 'red' : 'amber',
        text: left < 0
          ? `Target serah terima ${formatDate(p.targetHandoverAt)} terlewat ${-left} hari · ${lagging.length} modul belum selesai`
          : `Target serah terima ${formatDate(p.targetHandoverAt)} (${left} hari lagi) · ${lagging.length} modul belum selesai`,
        cta: 'Ruang lingkup',
        emit: ['go', 'lingkup']
      })
    }
  }

  if (ex.contractCreated && !p.handoverAt && (['uat', 'handover'].includes(p.stage) || (ex.modules.length && ex.summary.progress >= 100))) {
    list.push({ key: 'bast', tone: 'amber', text: 'Pekerjaan siap diserahkan — catat BAST untuk memulai langganan', cta: 'Catat BAST', emit: ['handover'] })
  }

  if (p.nextAction) {
    const late = p.nextActionDate ? dayDiff(p.nextActionDate, today) : null
    list.push({ key: 'next', tone: late != null && late > 0 ? 'red' : 'ink', text: `${p.nextAction}${p.nextActionDate ? ` · ${formatDate(p.nextActionDate)}` : ''}`, cta: 'Ubah', emit: ['edit'] })
  }

  const sub = (p.subscriptions || []).find((s) => s.status === 'active' && s.nextDueDate)
  if (sub) {
    list.push({ key: 'sub', tone: 'ink', text: `Langganan aktif — jatuh tempo berikutnya ${formatDate(sub.nextDueDate)}`, cta: 'Langganan', emit: ['go', 'langganan'] })
  }
  const order = { red: 0, amber: 1, ink: 2 }
  return list.sort((a, b) => order[a.tone] - order[b.tone])
})

function runTodo(t) {
  if (t.to) return navigateTo(t.to)
  const [name, ...args] = t.emit
  emit(name, ...args)
}

const TONE_DOT = { red: 'text-red-600', amber: 'text-amber-600', ink: 'text-ink-400' }


const info = computed(() => {
  const p = props.project
  const ex = exec.value
  const quote = ex?.approvedQuote
  return [
    ['Klien', p.customerName],
    ['Kontak klien', p.customerContact],
    ['Alamat', p.customerAddress],
    ['Jenis', p.kind],
    ['PIC internal', p.picName],
    ['Asal penawaran', quote && `${quote.number} v${quote.version}`],
    ['Kontrak', [p.contractNumber, p.startedAt && formatDate(p.startedAt)].filter(Boolean).join(' · ')],
    ['Target serah terima', p.targetHandoverAt && formatDate(p.targetHandoverAt)],
    ['Serah terima (BAST)', p.handoverAt && formatDate(p.handoverAt)],
    ['Tim', p.team]
  ].filter(([, v]) => v)
})

const crSeq = (cr) => `CR-${String(cr.seq).padStart(2, '0')}`

function activityDate(ts) {
  return new Date(ts).toLocaleDateString('id-ID', { day: 'numeric', month: 'short' })
}
</script>

<template>
  <div class="space-y-4">
    <div v-if="todos.length" class="panel">
      <div class="panel-header">
        <span class="panel-title">Perlu dilakukan</span>
        <span class="text-xs text-ink-500">{{ todos.length }} hal</span>
      </div>
      <ul class="divide-y divide-ink-100">
        <li v-for="t in todos" :key="t.key" class="flex items-center gap-3 px-4 py-2.5">
          <span class="w-3 text-center font-bold shrink-0" :class="TONE_DOT[t.tone]">{{ t.tone === 'red' ? '!' : '•' }}</span>
          <span class="text-sm flex-1 min-w-0" :class="t.tone === 'red' ? 'text-red-700' : 'text-ink-800'">{{ t.text }}</span>
          <button type="button" class="text-sm text-accent-700 hover:underline whitespace-nowrap inline-flex items-center gap-1" @click="runTodo(t)">
            {{ t.cta }}<ArrowRightIcon class="w-3.5 h-3.5" />
          </button>
        </li>
      </ul>
    </div>

    <div class="grid grid-cols-1 md:grid-cols-2 gap-4 items-start">
      <div v-if="exec?.modules.length" class="panel">
        <div class="panel-header">
          <span class="panel-title">Progres modul</span>
          <button type="button" class="text-xs text-ink-500 hover:text-ink-800" title="Tertimbang nilai modul" @click="emit('go', 'lingkup')">Total {{ exec.summary.progress }}%</button>
        </div>
        <ul class="px-4 py-2 space-y-3">
          <li v-for="m in exec.modules" :key="m.id">
            <div class="flex items-baseline justify-between gap-2 text-sm">
              <span class="truncate">{{ m.name }}</span>
              <span class="font-mono text-xs tabular-nums" :class="m.progress >= 100 ? 'text-emerald-700 font-semibold' : 'text-ink-600'">{{ m.progress || 0 }}%</span>
            </div>
            <div class="mt-1 h-1.5 rounded-full bg-ink-100 overflow-hidden">
              <div class="h-full" :class="m.progress >= 100 ? 'bg-emerald-700' : 'bg-teal-600'" :style="{ width: `${Math.min(m.progress || 0, 100)}%` }" />
            </div>
          </li>
        </ul>
      </div>

      <div v-else-if="!exec?.contractCreated" class="panel md:col-span-1">
        <div class="panel-header">
          <span class="panel-title">Penawaran</span>
          <button type="button" class="btn-secondary !py-1 text-xs" :disabled="creating" @click="emit('create-quote')">
            <PlusIcon class="w-3.5 h-3.5" />Baru
          </button>
        </div>
        <ul class="divide-y divide-ink-100">
          <li v-for="q in project.quotes.filter((x) => x.status !== 'replaced')" :key="q.id" class="flex items-center gap-2 px-4 py-2.5">
            <div class="min-w-0 flex-1">
              <NuxtLink :to="`/system-projects/quotes/${q.id}`" class="font-mono text-sm hover:underline">{{ q.number }} v{{ q.version }}</NuxtLink>
              <div class="text-xs text-ink-500">{{ q.moduleCount }} modul · {{ q.totalDays }} hari</div>
            </div>
            <span class="badge" :class="systemQuoteStatusBadge(q.status)">{{ systemQuoteStatusLabel(q.status) }}</span>
            <span class="font-mono text-sm tabular-nums">{{ formatIDR(q.total) }}</span>
            <button type="button" class="btn-action" title="Bagikan ke klien" @click="emit('share-quote', q)"><ShareIcon class="w-3.5 h-3.5" /></button>
            <button type="button" class="btn-action" title="Versi baru" :disabled="creating" @click="emit('create-quote', q.id)"><DocumentDuplicateIcon class="w-3.5 h-3.5" /></button>
          </li>
          <li v-if="!project.quotes.some((x) => x.status !== 'replaced')" class="px-4 py-6 text-center text-sm text-ink-500">Belum ada penawaran.</li>
        </ul>
      </div>

      <div class="panel" :class="!exec?.modules.length && exec?.contractCreated ? 'md:col-span-2' : ''">
        <div class="panel-header">
          <span class="panel-title">Info proyek</span>
          <button type="button" class="text-sm text-accent-700 hover:underline" @click="emit('edit')">Ubah</button>
        </div>
        <dl class="px-4 py-3 space-y-2 text-sm">
          <div v-for="[label, value] in info" :key="label" class="grid grid-cols-[8.5rem_1fr] gap-3">
            <dt class="text-ink-500">{{ label }}</dt>
            <dd class="min-w-0 break-words">{{ value }}</dd>
          </div>
        </dl>
      </div>
    </div>

    <div v-if="exec?.changeRequests.length" class="panel">
      <div class="panel-header">
        <span class="panel-title">Change request</span>
        <button type="button" class="text-sm text-accent-700 hover:underline" @click="emit('go', 'lingkup')">Ruang lingkup</button>
      </div>
      <ul class="divide-y divide-ink-100">
        <li v-for="cr in exec.changeRequests" :key="cr.id" class="flex items-center gap-3 px-4 py-2.5 text-sm">
          <span class="font-mono text-xs text-ink-500">{{ crSeq(cr) }}</span>
          <span class="flex-1 min-w-0 truncate">{{ cr.title }}</span>
          <span class="badge" :class="CHANGE_REQUEST_STATUSES[cr.status]?.badge">{{ CHANGE_REQUEST_STATUSES[cr.status]?.label || cr.status }}</span>
          <span class="font-mono tabular-nums">{{ formatIDR(cr.amount) }}</span>
        </li>
      </ul>
    </div>

    <div v-if="project.description || project.notes" class="panel p-4 space-y-3 text-sm">
      <div v-if="project.description">
        <div class="text-xs font-semibold text-ink-500 uppercase tracking-wide mb-1">Kebutuhan</div>
        <p class="whitespace-pre-line">{{ project.description }}</p>
      </div>
      <div v-if="project.notes">
        <div class="text-xs font-semibold text-ink-500 uppercase tracking-wide mb-1">Catatan internal</div>
        <p class="whitespace-pre-line text-ink-600">{{ project.notes }}</p>
      </div>
    </div>

    <div v-if="project.activity?.length" class="panel">
      <div class="panel-header"><span class="panel-title">Aktivitas terbaru</span></div>
      <ul class="divide-y divide-ink-100">
        <li v-for="a in project.activity" :key="a.id" class="grid grid-cols-[4rem_1fr_auto] gap-3 px-4 py-2.5 text-sm">
          <span class="font-mono text-xs text-ink-500 pt-0.5">{{ activityDate(a.createdAt) }}</span>
          <span class="min-w-0 break-words">{{ a.summary }}</span>
          <span class="text-xs text-ink-400 pt-0.5">{{ a.username }}</span>
        </li>
      </ul>
    </div>
  </div>
</template>
