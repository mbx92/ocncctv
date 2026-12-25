<script setup>
import { docCase, docMoney, docText } from '~/utils/docModel.js'

// Lembar invoice / penawaran. `doc` dari utils/docModel.js atau utils/systemDocs.js;
// mode 'ringkas' atau 'resmi' (kop surat). PDF-nya digambar server/utils/docPdfNew.js dengan susunan yang sama.
// Layar ≥ 640 px dan cetak: lebar A4 (794 px). HP: satu kolom, jumlah × harga di bawah nama.
const props = defineProps({
  doc: { type: Object, required: true },
  mode: { type: String, default: 'ringkas' }
})

const resmi = computed(() => props.mode === 'resmi')
const contact = computed(() => [props.doc.business.address, props.doc.business.phone].filter(Boolean).join(', '))
// Invoice memakai dua kolom kecuali barisnya banyak; penawaran merinci jumlah dan harga di kolom sendiri.
const columns = computed(() => resmi.value || props.doc.kind !== 'invoice' || props.doc.rows.length > 12)
const sections = computed(() =>
  resmi.value && props.doc.kind !== 'invoice' && props.doc.kind !== 'notice' ? [{ title: null, items: props.doc.rows }] : props.doc.sections
)
const foot = computed(() => (resmi.value ? [props.doc.business.name, contact.value].filter(Boolean).join(', ') : props.doc.footer))
const terms = computed(() => (resmi.value ? { title: 'Keterangan', lines: props.doc.official.terms } : props.doc.left))
</script>

<template>
  <article class="doc" :class="[resmi ? 'resmi' : 'ringkas', { 'has-columns': columns }]">
    <header class="head">
      <div class="brand">
        <OcnMark class="mark" />
        <div class="min-w-0">
          <p class="biz">{{ doc.business.name }}</p>
          <p v-if="contact" class="muted small">{{ contact }}</p>
        </div>
      </div>
      <div class="kind">
        <h2 v-if="!resmi">{{ docCase(doc.bandWord) }}</h2>
        <p v-if="!resmi" class="muted small">{{ doc.number }}</p>
        <dl v-else class="meta">
          <div v-for="m in doc.meta" :key="m.label"><dt>{{ docCase(m.label) }}</dt><dd>{{ docText(m.value) }}</dd></div>
        </dl>
      </div>
    </header>
    <div class="rule"></div>

    <section v-if="!resmi" class="info">
      <div class="min-w-0">
        <p class="muted small">{{ docCase(doc.to.label) }}</p>
        <p class="strong">{{ doc.to.name }}</p>
        <p v-if="doc.project" class="soft">{{ doc.project.value }}</p>
      </div>
      <div class="info-right">
        <p class="muted small">Tanggal</p>
        <p class="strong">{{ doc.dateLong }}</p>
        <p v-if="doc.right" class="soft">{{ docCase(doc.right.label) }} {{ doc.right.value }}</p>
        <span v-if="doc.badge" class="pill" :class="`pill-${doc.badge.tone}`">{{ docCase(doc.badge.text) }}</span>
      </div>
    </section>
    <section v-else class="letter">
      <h2>{{ docCase(doc.official.title) }}</h2>
      <p v-if="doc.official.subtitle" class="soft">{{ doc.official.subtitle }}</p>
      <div v-if="doc.kind !== 'package'" class="yth"><p class="soft">Kepada Yth.</p><p class="strong">{{ doc.to.name }}</p><p class="soft">di tempat</p></div>
      <p>{{ doc.official.greeting }}</p>
      <p class="intro">{{ doc.official.intro }}</p>
    </section>

    <table class="items">
      <thead v-if="columns"><tr><th>Uraian</th><th class="c-qty">Jumlah</th><th class="num">Harga</th><th class="num">Total</th></tr></thead>
      <tbody v-for="(section, s) in sections" :key="s">
        <tr v-if="section.title" class="section"><td :colspan="columns ? 4 : 2">{{ docText(section.title) }}</td></tr>
        <tr v-for="item in section.items" :key="item.no" class="item">
          <td>
            <span class="name">{{ docText(item.name) }}</span>
            <span v-if="item.note" class="muted small block">{{ docText(item.note) }}</span>
            <span class="muted small each">{{ item.qtyLabel }} × {{ docMoney(item.price) }}</span>
          </td>
          <td v-if="columns" class="c-qty">{{ item.qtyLabel }}</td>
          <td v-if="columns" class="num c-price">{{ docMoney(item.price) }}</td>
          <td class="num name">{{ docMoney(item.amount) }}</td>
        </tr>
      </tbody>
      <tbody v-if="!doc.rows.length"><tr><td :colspan="columns ? 4 : 2" class="empty">Belum ada item.</td></tr></tbody>
    </table>

    <dl class="totals">
      <div v-for="row in doc.totals" :key="row.label"><dt>{{ docText(row.label) }}</dt><dd>{{ docMoney(row.value) }}</dd></div>
      <div class="grand"><dt>{{ doc.grand.label }}</dt><dd>{{ docMoney(doc.grand.value) }}</dd></div>
    </dl>
    <p class="terbilang">Terbilang: {{ doc.terbilang }}</p>

    <section class="closing">
      <div class="notes">
        <div v-if="terms?.lines.length">
          <p class="strong">{{ docCase(terms.title) }}</p>
          <p v-for="(line, i) in terms.lines" :key="i" class="line">{{ docText(line) }}</p>
        </div>
        <div v-if="!resmi && doc.note"><p class="strong">Catatan</p><p class="line whitespace-pre-line">{{ doc.note }}</p></div>
        <p v-if="resmi && doc.official.closing" class="line">{{ doc.official.closing }}</p>
      </div>
      <div class="sign">
        <p>{{ doc.sign.place }}, {{ doc.sign.date }}</p>
        <p v-if="resmi || doc.signInRingkas">{{ doc.sign.role }}</p>
        <div class="sign-space"><span v-if="resmi && doc.stamp" class="stamp">{{ docCase(doc.stamp.text) }}</span></div>
        <p class="strong">{{ doc.sign.name }}</p>
        <template v-if="resmi"><p v-if="doc.sign.org !== doc.sign.name">{{ doc.sign.org }}</p><p class="muted small">{{ doc.sign.hint }}</p></template>
      </div>
    </section>

    <footer v-if="foot" class="foot">{{ docText(foot) }}</footer>
  </article>
</template>

<style scoped>
.doc {
  --ink: #181d20;
  --soft: #48545e;
  --muted: #5d6973;
  --line: #dde2e6;
  --blue: #0a6ebd;
  display: flex;
  flex-direction: column;
  width: 100%;
  margin: 0 auto;
  padding: 20px 20px 24px;
  background: #fff;
  color: var(--ink);
  font-size: 13px;
  line-height: 1.45;
  overflow-wrap: anywhere;
  -webkit-print-color-adjust: exact;
  print-color-adjust: exact;
}
.muted { color: var(--muted); }
.soft { color: var(--soft); }
.small { font-size: 11.5px; }
.strong { font-weight: 600; }
.block { display: block; }

.head { display: flex; justify-content: space-between; gap: 16px; align-items: flex-start; }
.brand { display: flex; gap: 12px; align-items: center; min-width: 0; }
.mark { width: 32px; height: 32px; flex-shrink: 0; }
.biz { font-size: 14px; font-weight: 600; }
.kind { flex-shrink: 0; text-align: right; }
.kind h2 { font-size: 17px; font-weight: 600; line-height: 1.2; letter-spacing: -0.02em; }
.meta { font-size: 11.5px; }
.meta > div { display: flex; justify-content: flex-end; gap: 8px; }
.meta dt { color: var(--muted); }
.meta dd { font-weight: 600; }
.rule { height: 3px; margin-top: 18px; background: var(--blue); }

.info { display: flex; justify-content: space-between; gap: 16px; padding: 18px 0 14px; }
.info-right { flex-shrink: 0; text-align: right; }
.pill { display: inline-block; margin-top: 6px; border-radius: 8px; padding: 2px 9px; font-size: 11.5px; font-weight: 500; }
.pill-paid { background: #d5f2e4; color: #0b6b46; }
.pill-unpaid { background: #fdebc5; color: #855000; }

.letter { padding: 22px 0 14px; }
.letter h2 { font-size: 18px; font-weight: 600; letter-spacing: -0.02em; }
.yth { margin: 16px 0; }
.intro { margin-top: 6px; }

.items { width: 100%; border-collapse: collapse; }
.items thead { display: none; }
.items th { padding: 0 0 8px; font-size: 11.5px; font-weight: 400; color: var(--muted); text-align: left; border-bottom: 1px solid var(--line); }
.items td { padding: 10px 0; vertical-align: middle; border-bottom: 1px solid var(--line); }
.items .num { text-align: right; white-space: nowrap; padding-left: 14px; }
.items .c-qty, .items .c-price { display: none; }
.items .section td { padding: 16px 0 6px; font-size: 11.5px; color: var(--muted); }
.name { font-weight: 500; }
.each { display: block; }
.item { break-inside: avoid; }
.empty { text-align: center; color: var(--muted); }

.totals { margin-top: 16px; }
.totals > div { display: flex; align-items: baseline; justify-content: space-between; gap: 16px; padding: 4px 0; }
.totals dt { color: var(--soft); }
.totals dd { font-weight: 500; white-space: nowrap; }
.totals .grand dd { font-size: 17px; font-weight: 600; letter-spacing: -0.015em; }
.terbilang { margin-top: 14px; color: var(--soft); }

.closing { display: flex; justify-content: space-between; gap: 20px; margin-top: 22px; font-size: 11.5px; break-inside: avoid; }
.notes { min-width: 0; flex: 1; }
.notes > * + * { margin-top: 12px; }
.line { margin-top: 2px; color: var(--soft); }
.sign { width: 150px; flex-shrink: 0; text-align: center; color: var(--soft); }
.sign .strong { color: var(--ink); font-size: 13px; }
.sign-space { display: grid; place-items: center; min-height: 52px; }
.stamp { border: 2px solid #c02a1f; border-radius: 8px; padding: 3px 14px; font-size: 16px; font-weight: 600; color: #c02a1f; transform: rotate(-8deg); }
.foot { margin-top: 24px; padding-top: 10px; border-top: 1px solid var(--line); font-size: 11px; color: var(--muted); white-space: pre-line; }

/* Layar lebar dan cetak: lembar A4 */
@media (min-width: 640px), print {
  .doc { width: 794px; min-height: 1123px; padding: 52px 54px 36px; border-radius: 4px; }
  .mark { width: 46px; height: 46px; }
  .biz { font-size: 15px; }
  .brand { max-width: 400px; }
  .kind h2 { font-size: 30px; }
  .rule { margin-top: 24px; }
  .info { padding: 28px 0 22px; }
  .info .strong { font-size: 14.5px; }
  .letter { padding: 26px 0 18px; }
  .letter h2 { font-size: 22px; }
  .items td { padding: 11px 0; }
  .has-columns .items thead { display: table-header-group; }
  .has-columns .items .c-qty { display: table-cell; width: 104px; padding-left: 14px; }
  .has-columns .items .c-price { display: table-cell; }
  .has-columns .each { display: none; }
  .totals { width: 330px; margin: 22px 0 0 auto; }
  .totals .grand dd { font-size: 19px; }
  .terbilang { margin-top: 20px; }
  .closing { margin-top: 34px; gap: 48px; }
  .sign { width: 210px; }
  .sign-space { min-height: 68px; }
  .foot { margin-top: auto; }
}
@media print {
  .doc { margin: 0; border-radius: 0; }
}
</style>
