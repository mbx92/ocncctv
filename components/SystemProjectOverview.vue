<script setup>
import { systemQuoteStatusLabel, systemQuoteStatusBadge } from '~/utils/systemQuote.js'
import { CHANGE_REQUEST_STATUSES } from '~/utils/systemExecution.js'
import { daysBetween, plainText, shortDate } from '~/utils/dateText.js'

// Tab Ringkasan Proyek Sistem: yang perlu dilakukan, change request, aktivitas,
// progres modul (atau penawaran sebelum kontrak), dan info proyek.
const props = defineProps({
  project: { type: Object, required: true },
  today: { type: String, required: true },
  creating: { type: Boolean, default: false }
})
const emit = defineEmits(['go', 'contract', 'handover', 'edit', 'create-quote', 'share-quote'])

const exec = computed(() => props.project.execution)
const isClosed = computed(() => ['lost', 'cancelled'].includes(props.project.stage))
const crCode = (cr) => `CR-${String(cr.seq).padStart(2, '0')}`
const day = (d) => shortDate(d, props.today)
const activeQuotes = computed(() => (props.project.quotes || []).filter((q) => q.status !== 'replaced'))
const modulesDone = computed(() => (exec.value?.modules || []).filter((m) => m.progress >= 100).length)

function dueText(left, date) {
  if (left < 0) return `terlambat ${-left} hari`
  if (left === 0) return 'jatuh tempo hari ini'
  return `jatuh tempo ${day(date)}, ${left} hari lagi`
}

// tone: red = mendesak, amber = segera, ink = biasa.
const todos = computed(() => {
  const p = props.project
  const ex = exec.value
  if (isClosed.value || !ex) return []
  const list = []
  const quotes = activeQuotes.value

  if (!ex.contractCreated) {
    const draft = quotes.find((q) => q.status === 'draft')
    const sent = quotes.find((q) => q.status === 'sent')
    if (ex.approvedQuote) {
      list.push({ key: 'contract', tone: 'amber', title: 'Buat kontrak', sub: `${ex.approvedQuote.number} versi ${ex.approvedQuote.version} sudah disetujui`, cta: 'Buat', emit: ['contract'] })
    } else if (sent) {
      list.push({ key: 'sent', tone: 'ink', title: 'Tunggu jawaban klien', sub: `${sent.number} versi ${sent.version}${sent.sentAt ? `, dikirim ${day(sent.sentAt)}` : ''}`, amount: sent.total, cta: 'Buka', to: `/system-projects/quotes/${sent.id}` })
    } else if (draft) {
      list.push({ key: 'draft', tone: 'ink', title: 'Lengkapi dan kirim penawaran', sub: `${draft.number} versi ${draft.version} masih draf`, amount: draft.total, cta: 'Buka', to: `/system-projects/quotes/${draft.id}` })
    } else if (!quotes.length) {
      list.push({ key: 'noquote', tone: 'ink', title: 'Susun penawaran', sub: 'Bisa diambil dari template modul', cta: 'Buat', emit: ['create-quote'] })
    }
  }

  for (const pay of ex.payments.filter((x) => x.status === 'invoiced')) {
    const left = pay.dueDate ? daysBetween(props.today, pay.dueDate) : null
    list.push({
      key: `pay-${pay.id}`, tone: left != null && left < 0 ? 'red' : left != null && left <= 3 ? 'amber' : 'ink',
      title: `Tagih ${plainText(pay.label)}`, sub: [pay.invoiceNumber, left != null && dueText(left, pay.dueDate)].filter(Boolean).join(', '),
      amount: pay.amount, cta: 'Catat bayar', emit: ['go', 'termin', `pay-${pay.id}`]
    })
  }
  if (ex.contractCreated && !ex.payments.some((x) => x.status === 'invoiced')) {
    const planned = ex.payments.find((x) => x.status === 'planned')
    if (planned) list.push({ key: `plan-${planned.id}`, tone: 'ink', title: `Termin berikutnya, ${plainText(planned.label)}`, sub: planned.trigger || 'Belum ditagihkan', amount: planned.amount, cta: 'Tagihkan', emit: ['go', 'termin', `invoice-${planned.id}`] })
  }

  for (const cr of ex.changeRequests.filter((c) => c.status === 'proposed')) {
    list.push({ key: `cr-${cr.id}`, tone: 'amber', title: `Tunggu keputusan ${crCode(cr)}`, sub: cr.title, amount: cr.amount, cta: 'Lihat', emit: ['go', 'lingkup'] })
  }

  if (ex.contractCreated && p.targetHandoverAt && !p.handoverAt) {
    const left = daysBetween(props.today, p.targetHandoverAt)
    const lagging = ex.modules.filter((m) => (m.progress || 0) < 100)
    if (left <= 14 && lagging.length) {
      list.push({
        key: 'target', tone: left < 0 ? 'red' : 'amber', title: `Selesaikan ${lagging.length} modul`,
        sub: `Target serah terima ${left < 0 ? `terlewat ${-left} hari` : left === 0 ? 'hari ini' : `${day(p.targetHandoverAt)}, ${left} hari lagi`}`,
        cta: 'Lihat', emit: ['go', 'lingkup']
      })
    }
  }
  if (ex.contractCreated && !p.handoverAt && (['uat', 'handover'].includes(p.stage) || (ex.modules.length && ex.summary.progress >= 100))) {
    list.push({ key: 'bast', tone: 'amber', title: 'Catat BAST', sub: ex.summary.recurringTotal ? 'Langganan pemeliharaan mulai setelahnya' : 'Dibutuhkan sebelum pemeliharaan', cta: 'Catat', emit: ['handover'] })
  }
  if (p.nextAction) {
    const left = p.nextActionDate ? daysBetween(props.today, p.nextActionDate) : null
    list.push({ key: 'next', tone: left != null && left < 0 ? 'red' : 'ink', title: p.nextAction, sub: left == null ? 'Langkah berikutnya' : left < 0 ? `${day(p.nextActionDate)}, lewat ${-left} hari` : day(p.nextActionDate), cta: 'Ubah', emit: ['edit'] })
  }
  const sub = (p.subscriptions || []).find((s) => s.status === 'active' && s.nextDueDate)
  if (sub) list.push({ key: 'sub', tone: 'ink', title: 'Tagihan langganan', sub: `Jatuh tempo ${day(sub.nextDueDate)}`, amount: sub.amount, cta: 'Lihat', emit: ['go', 'langganan'] })
  const order = { red: 0, amber: 1, ink: 2 }
  return list.sort((a, b) => order[a.tone] - order[b.tone])
})

function runTodo(t) {
  if (t.to) return navigateTo(t.to)
  const [name, ...args] = t.emit
  emit(name, ...args)
}

function moduleState(m) {
  if (m.progress >= 100) return { label: 'Selesai', badge: 'bg-emerald-100 text-emerald-700' }
  if (m.progress > 0) return { label: `${m.progress}%`, badge: 'bg-accent-100 text-accent-700' }
  return { label: 'Belum', badge: 'bg-ink-100 text-ink-600' }
}

const info = computed(() => {
  const p = props.project
  const quote = exec.value?.approvedQuote
  return [
    ['Klien', p.customerName],
    ['Kontak', p.customerContact],
    ['Alamat', p.customerAddress],
    ['Jenis', p.kind],
    ['PIC internal', p.picName],
    ['Tim', p.team],
    ['Penawaran', quote && `${quote.number} versi ${quote.version}`],
    ['Kontrak', p.contractNumber],
    ['Mulai', p.startedAt && formatDate(p.startedAt)],
    ['Target selesai', p.targetHandoverAt && formatDate(p.targetHandoverAt)],
    ['BAST', p.handoverAt && formatDate(p.handoverAt)]
  ].filter(([, v]) => v)
})

function activityTime(ts) {
  const d = new Date(ts)
  const local = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
  return `${day(local)}, ${String(d.getHours()).padStart(2, '0')}.${String(d.getMinutes()).padStart(2, '0')}`
}
</script>

<template>
  <div class="grid grid-cols-1 lg:grid-cols-3 gap-3 md:gap-4 items-start">
    <div class="lg:col-span-2 space-y-3 md:space-y-4 min-w-0">
      <section v-if="todos.length" class="panel p-4 md:p-6">
        <div class="flex items-center justify-between gap-3">
          <h2 class="panel-title">Perlu dilakukan</h2>
          <span class="text-sm text-ink-500">{{ todos.length }} hal</span>
        </div>
        <ul class="mt-1 divide-y divide-ink-200">
          <li v-for="t in todos" :key="t.key" class="flex items-center gap-3 py-3">
            <div class="min-w-0 flex-1">
              <p class="text-sm font-semibold break-words">{{ t.title }}</p>
              <p class="text-xs" :class="t.tone === 'red' ? 'text-red-600' : 'text-ink-500'">{{ t.sub }}</p>
              <p v-if="t.amount" class="mt-0.5 text-sm font-medium sm:hidden">{{ formatIDR(t.amount) }}</p>
            </div>
            <span v-if="t.amount" class="shrink-0 max-sm:hidden text-sm font-medium">{{ formatIDR(t.amount) }}</span>
            <button type="button" class="btn-secondary shrink-0" :disabled="t.key === 'noquote' && creating" @click="runTodo(t)">{{ t.cta }}</button>
          </li>
        </ul>
      </section>

      <section v-if="!exec?.contractCreated" class="panel p-4 md:p-6">
        <div class="flex items-center justify-between gap-3">
          <h2 class="panel-title">Penawaran</h2>
          <button type="button" class="link-action" :disabled="creating" @click="emit('create-quote')">Buat baru</button>
        </div>
        <ul v-if="activeQuotes.length" class="mt-1 divide-y divide-ink-200">
          <li v-for="q in activeQuotes" :key="q.id" class="flex items-center gap-2 py-3">
            <NuxtLink :to="`/system-projects/quotes/${q.id}`" class="group min-w-0 flex-1">
              <span class="block text-sm font-semibold group-hover:text-accent-600">{{ q.number }}, versi {{ q.version }}</span>
              <span class="block text-xs text-ink-500">{{ q.moduleCount }} modul, {{ formatNumber(q.totalDays, q.totalDays % 1 ? 1 : 0) }} hari kerja</span>
            </NuxtLink>
            <span class="shrink-0 text-right"><span class="block text-sm font-medium">{{ formatIDR(q.total) }}</span><span class="badge mt-1" :class="systemQuoteStatusBadge(q.status)">{{ systemQuoteStatusLabel(q.status) }}</span></span>
            <RowMenu
              :items="[{ label: 'Bagikan ke klien', onClick: () => emit('share-quote', q) }, { label: 'Buat versi baru', disabled: creating, onClick: () => emit('create-quote', q.id) }]"
              :label="`Aksi ${q.number} versi ${q.version}`"
            />
          </li>
        </ul>
        <p v-else class="mt-2 text-sm text-ink-500">Belum ada penawaran.</p>
      </section>

      <section v-if="exec?.contractCreated" class="panel p-4 md:p-6">
        <div class="flex items-center justify-between gap-3">
          <h2 class="panel-title">Change request</h2>
          <button type="button" class="link-action" @click="emit('go', 'lingkup', exec.changeRequests.length ? undefined : 'cr-baru')">{{ exec.changeRequests.length ? 'Semua' : 'Ajukan' }}</button>
        </div>
        <ul v-if="exec.changeRequests.length" class="mt-1 divide-y divide-ink-200">
          <li v-for="cr in exec.changeRequests" :key="cr.id" class="flex items-start gap-3 py-3">
            <div class="min-w-0 flex-1">
              <p class="text-sm font-semibold break-words">{{ cr.title }}</p>
              <p class="text-xs text-ink-500">{{ crCode(cr) }}<template v-if="cr.days">, {{ formatNumber(cr.days, cr.days % 1 ? 1 : 0) }} hari kerja</template></p>
            </div>
            <div class="shrink-0 text-right">
              <p class="text-sm font-medium">{{ formatIDR(cr.amount) }}</p>
              <span class="badge mt-1" :class="CHANGE_REQUEST_STATUSES[cr.status]?.badge">{{ CHANGE_REQUEST_STATUSES[cr.status]?.label || cr.status }}</span>
            </div>
          </li>
        </ul>
        <p v-else class="mt-2 text-sm text-ink-500">Belum ada. Permintaan di luar kontrak dicatat di sini.</p>
      </section>

      <section v-if="project.activity?.length" class="panel p-4 md:p-6">
        <h2 class="panel-title">Aktivitas</h2>
        <ul class="mt-1 divide-y divide-ink-200">
          <li v-for="a in project.activity" :key="a.id" class="py-3">
            <p class="text-sm font-semibold break-words">{{ plainText(a.summary) }}</p>
            <p class="text-xs text-ink-500"><ClientOnly>{{ activityTime(a.createdAt) }}, </ClientOnly>{{ a.username || 'sistem' }}</p>
          </li>
        </ul>
      </section>
    </div>

    <div class="space-y-3 md:space-y-4 min-w-0">
      <section v-if="exec?.modules.length" class="panel p-4 md:p-6">
        <div class="flex items-center justify-between gap-3">
          <h2 class="panel-title">Progres modul</h2>
          <button type="button" class="link-action" @click="emit('go', 'lingkup')">{{ modulesDone }} dari {{ exec.modules.length }}</button>
        </div>
        <ul class="mt-3 space-y-2.5">
          <li v-for="m in exec.modules" :key="m.id" class="flex items-center justify-between gap-3 text-sm">
            <span class="min-w-0 break-words text-ink-600">{{ plainText(m.name) }}</span>
            <span class="badge shrink-0" :class="moduleState(m).badge">{{ moduleState(m).label }}</span>
          </li>
        </ul>
      </section>
      <section class="panel p-4 md:p-6">
        <div class="flex items-center justify-between gap-3">
          <h2 class="panel-title">Info proyek</h2>
          <button type="button" class="link-action" @click="emit('edit')">Ubah</button>
        </div>
        <dl class="mt-3 space-y-2.5 text-sm">
          <div v-for="[label, value] in info" :key="label" class="flex justify-between gap-3">
            <dt class="shrink-0 text-ink-500">{{ label }}</dt>
            <dd class="min-w-0 break-words text-right font-medium">{{ value }}</dd>
          </div>
        </dl>
      </section>
      <section v-for="box in [['Kebutuhan', project.description], ['Catatan internal', project.notes]].filter(([, v]) => v)" :key="box[0]" class="panel p-4 md:p-6">
        <h2 class="panel-title">{{ box[0] }}</h2>
        <p class="mt-2 whitespace-pre-line break-words text-sm text-ink-600">{{ box[1] }}</p>
      </section>
    </div>
  </div>
</template>
