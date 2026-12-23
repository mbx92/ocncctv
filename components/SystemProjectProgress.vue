<script setup>
import { shortDate, ymd } from '~/utils/dateText.js'

// Panel gelap Proyek Sistem: tahap dengan tanggalnya, angka kontrak atau modal, dan lingkaran.
const props = defineProps({
  project: { type: Object, required: true },
  stages: { type: Array, required: true },
  investment: { type: Boolean, default: false },
  today: { type: String, required: true }
})
const emit = defineEmits(['stage'])

const exec = computed(() => props.project.execution)
const s = computed(() => exec.value?.summary || {})
const closed = computed(() => ['lost', 'cancelled'].includes(props.project.stage))
const index = computed(() => props.stages.findIndex((x) => x.value === props.project.stage))
const quotes = computed(() => props.project.quotes || [])
const activeQuote = computed(() => quotes.value.find((q) => q.status === 'approved') || quotes.value.find((q) => q.status !== 'replaced') || null)

const day = (v) => (v ? shortDate(ymd(v), props.today) : '')
// Tanggal yang memang tercatat; tahap tanpa catatan tanggal dibiarkan kosong.
const reachedOn = computed(() => {
  const p = props.project
  const first = [...quotes.value].map((q) => ymd(q.createdAt)).sort()[0]
  return {
    prospect: day(p.createdAt),
    quote: day(first),
    deal: day(quotes.value.find((q) => q.status === 'approved')?.approvedAt),
    development: day(p.startedAt),
    handover: day(p.handoverAt)
  }
})
function currentNote(stage) {
  const p = props.project
  const mods = exec.value?.modules || []
  if (stage === 'prospect') return p.nextAction || 'Sedang dibahas'
  if (stage === 'quote') return activeQuote.value?.status === 'sent' ? `Dikirim ${day(activeQuote.value.sentAt) || 'ke klien'}` : 'Disusun'
  if (stage === 'deal') return exec.value?.contractCreated ? 'Kontrak dibuat' : 'Menunggu kontrak'
  if (stage === 'development') return mods.length ? `${mods.filter((m) => m.progress >= 100).length} dari ${mods.length} modul` : 'Dikerjakan'
  if (stage === 'uat') return 'Sedang diuji'
  if (stage === 'handover') {
    if (p.handoverAt) return day(p.handoverAt)
    if (p.targetHandoverAt === props.today) return 'Target hari ini'
    return p.targetHandoverAt ? `Target ${day(p.targetHandoverAt)}` : 'Menunggu BAST'
  }
  return ''
}
const steps = computed(() => props.stages.map((st, i) => {
  const last = i === props.stages.length - 1
  // Tahap terakhir berarti sudah berjalan, bukan pekerjaan yang ditunggu.
  const state = closed.value || i > index.value ? 'todo' : i < index.value || last ? 'done' : 'current'
  let note = ''
  if (state === 'current') note = currentNote(st.value)
  else if (state === 'done') note = last ? (props.project.handoverAt ? `Sejak ${day(props.project.handoverAt)}` : 'Berjalan') : reachedOn.value[st.value] || 'Selesai'
  else if (st.value === 'handover' && props.project.targetHandoverAt && !closed.value) note = `Target ${day(props.project.targetHandoverAt)}`
  return { label: st.label, note, state, onClick: closed.value || i === index.value ? null : () => emit('stage', st) }
}))
const stageText = computed(() => {
  if (closed.value) return props.project.stage === 'lost' ? 'Proyek kalah' : 'Proyek batal'
  const st = steps.value[index.value]
  return st ? `Tahap ${index.value + 1} dari ${steps.value.length}, ${st.label}${st.note ? `: ${st.note.charAt(0).toLowerCase()}${st.note.slice(1)}` : ''}` : ''
})

const margin = computed(() => (s.value.contractValue > 0 ? Math.round((s.value.grossProfit / s.value.contractValue) * 100) : null))
const view = computed(() => {
  if (props.investment) {
    const inv = props.project.investment?.summary || {}
    return {
      outer: Math.round(inv.paybackPercent || 0), inner: null, text: 'kembali',
      figures: [
        { label: 'Modal kas', value: formatIDR(inv.cashInvested) },
        { label: 'Hasil diterima', value: formatIDR(inv.returned) },
        inv.paidBack ? { label: 'Untung bersih', value: formatIDR(inv.net) } : { label: 'Belum kembali', value: formatIDR(Math.max(-(inv.net || 0), 0)) },
        { label: 'Nilai kerja tim', value: formatIDR(inv.laborValue) }
      ]
    }
  }
  if (exec.value?.contractCreated) {
    return {
      outer: Math.min(s.value.paidPercent || 0, 100), inner: Math.max(margin.value || 0, 0), text: 'terbayar',
      figures: [
        { label: 'Nilai kontrak', value: formatIDR(s.value.contractValue) },
        { label: 'Sudah dibayar', value: formatIDR(s.value.paid) },
        { label: 'Belum dibayar', value: formatIDR(s.value.remaining) },
        { label: margin.value == null ? 'Laba' : `Laba, margin ${margin.value}%`, value: formatIDR(s.value.grossProfit), bad: s.value.grossProfit < 0 }
      ]
    }
  }
  const q = activeQuote.value
  return {
    outer: 0, inner: 0, text: 'terbayar',
    figures: [
      { label: q ? 'Nilai penawaran' : 'Perkiraan nilai', value: formatIDR(q?.total ?? props.project.estimatedValue ?? 0) },
      ...(q ? [{ label: `Modul, ${formatNumber(q.totalDays, q.totalDays % 1 ? 1 : 0)} hari kerja`, value: `${q.moduleCount} modul` }] : []),
      ...(q?.recurringTotal ? [{ label: `Berulang per ${q.recurringCycle === 'yearly' ? 'tahun' : 'bulan'}`, value: formatIDR(q.recurringTotal) }] : [])
    ]
  }
})
</script>

<template>
  <StagePanel :steps="steps" :figures="view.figures" :outer="view.outer" :inner="view.inner" :ring-text="view.text" :stage-text="stageText" />
</template>
