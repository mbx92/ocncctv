<script setup>
import { docCase, docText, formatDocDate } from '~/utils/docModel.js'

// Lembar kwitansi 794 × 560 px (A5 mendatar pada 96 dpi), jadi ukuran layar dan cetak sama.
// Di HP susunannya satu kolom. PDF-nya digambar server/utils/receiptPdfNew.js.
const props = defineProps({ receipt: { type: Object, required: true } })
const contact = computed(() => docText([props.receipt.business?.address, props.receipt.business?.phone].filter(Boolean).join(', ').replace(/\s*\n\s*/g, ', ')))
const rows = computed(() => [
  ['Sudah terima dari', props.receipt.from],
  ['Uang sejumlah', props.receipt.amountWords],
  ['Untuk pembayaran', docText(props.receipt.purpose)],
  ['Cara bayar', props.receipt.method]
])
</script>

<template>
  <article class="receipt-sheet doc" :class="{ 'is-void': receipt.voided }">
    <aside class="band"><OcnMark class="mark" /><span class="band-title">Kwitansi</span></aside>
    <div class="body">
      <header class="head">
        <div class="min-w-0"><h2>Kwitansi</h2><p class="muted number">{{ receipt.number }}, {{ docCase(receipt.kindLabel).toLowerCase() }}</p></div>
        <div class="issuer"><p class="strong">{{ formatDocDate(receipt.issuedAt) }}</p><p class="biz">{{ receipt.business?.name || 'OCN' }}</p><p v-if="contact" class="biz muted">{{ contact }}</p></div>
      </header>
      <dl class="fields"><div v-for="[label, value] in rows" :key="label"><dt>{{ label }}</dt><dd>{{ value || '–' }}</dd></div></dl>
      <div class="paid"><span class="amount">{{ formatIDR(receipt.amount) }}</span><span class="pill">{{ receipt.voided ? 'Batal' : 'Dibayar' }}</span></div>
      <div class="lower">
        <dl v-if="receipt.summary?.rows?.length" class="summary">
          <p class="muted">{{ docCase(receipt.summaryTitle || 'RINGKASAN PROYEK') }}</p>
          <div v-for="row in receipt.summary.rows" :key="row.label" :class="{ strong: row.strong }"><dt>{{ docText(row.label) }}</dt><dd>{{ formatIDR(row.value) }}</dd></div>
        </dl>
        <div class="sign"><p>{{ receipt.city || 'Denpasar' }}, {{ formatDocDate(receipt.issuedAt) }}</p><p>Penerima,</p><p class="signer">{{ receipt.signer }}</p></div>
      </div>
      <footer v-if="receipt.footer" class="muted foot">{{ docText(receipt.footer) }}</footer>
    </div>
  </article>
</template>

<style scoped>
.receipt-sheet { --ink: #181d20; --soft: #48545e; --muted: #5d6973; margin: 0 auto; width: 100%; background: #fff; color: var(--ink); font-size: 13px; line-height: 1.4; border-radius: 4px; overflow: hidden; -webkit-print-color-adjust: exact; print-color-adjust: exact; }
.muted { color: var(--muted); }
.strong { font-weight: 600; }
.band { display: flex; align-items: center; justify-content: space-between; padding: 14px 20px; background: var(--ink); color: #fff; }
.band-title { font-size: 16px; font-weight: 600; }
.mark { width: 28px; height: 28px; }
.body { padding: 20px; }
.head { display: flex; justify-content: space-between; gap: 16px; }
.head h2 { display: none; }
.issuer { text-align: right; flex-shrink: 0; }
.issuer .biz { display: none; }
.fields { margin-top: 14px; }
.fields > div { padding: 5px 0; }
.fields dt { font-size: 12px; color: var(--muted); }
.fields dd { font-weight: 500; overflow-wrap: anywhere; }
.paid { display: flex; align-items: center; justify-content: space-between; gap: 14px; margin-top: 14px; }
.amount { border-radius: 12px; background: #dcecf9; padding: 10px 20px; font-size: 22px; font-weight: 600; letter-spacing: -0.02em; color: #0a6ebd; }
.pill { border-radius: 8px; background: #d5f2e4; padding: 2px 9px; font-size: 11.5px; font-weight: 500; color: #0b6b46; }
.lower { display: flex; flex-direction: column; gap: 22px; margin-top: 18px; }
.summary { font-size: 12px; }
.summary > div { display: flex; justify-content: space-between; gap: 12px; padding: 1px 0; }
.summary > div:not(.strong) dt { color: var(--soft); }
.sign { align-self: flex-end; width: 210px; text-align: center; font-size: 12px; color: var(--soft); }
.signer { margin-top: 48px; font-size: 13.5px; font-weight: 600; color: var(--ink); }
.foot { margin-top: 20px; font-size: 11px; }
.is-void .amount { background: #e4e9ec; color: var(--muted); text-decoration: line-through; }
.is-void .pill { background: #e4e9ec; color: var(--soft); }
@media (min-width: 640px), print {
  .receipt-sheet { position: relative; display: flex; width: 794px; height: 560px; }
  .band { display: block; width: 97px; flex-shrink: 0; padding: 34px 24px; }
  .band-title { display: none; }
  .mark { width: 49px; height: 49px; }
  .body { position: relative; flex: 1; min-width: 0; padding: 30px 54px 0 43px; }
  .head h2 { display: block; font-size: 28px; font-weight: 600; line-height: 1.2; letter-spacing: -0.02em; }
  .issuer { max-width: 280px; }
  .issuer .biz { display: block; font-size: 11.5px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .fields { margin-top: 26px; }
  .fields > div { display: grid; grid-template-columns: 150px minmax(0, 1fr); padding: 0; min-height: 38px; }
  .fields dt { font-size: 13px; }
  .fields dd { display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2; overflow: hidden; line-height: 17px; }
  .paid { justify-content: flex-start; margin-top: 12px; }
  .amount { font-size: 24px; }
  .lower { flex-direction: row; justify-content: space-between; margin-top: 20px; }
  .summary { width: 290px; }
  .sign { align-self: flex-start; }
  .signer { margin-top: 56px; }
  .foot { position: absolute; left: 43px; right: 54px; bottom: 20px; margin: 0; }
}
@media print { .receipt-sheet { margin: 0; border-radius: 0; } }
</style>
