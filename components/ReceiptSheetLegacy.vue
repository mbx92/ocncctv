<script setup>
// Lembar kwitansi sesuai Penpot "10 · Dokumen · Kwitansi". 794×560 px = A5 mendatar pada 96 dpi,
// jadi ukuran layar dan cetak sama persis.
const props = defineProps({
  receipt: { type: Object, required: true }
})

const MONTHS = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember']
const MONTHS_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des']
function longDate(value, short = false) {
  const m = String(value || '').match(/^(\d{4})-(\d{2})-(\d{2})/)
  if (!m) return '-'
  return `${Number(m[3])} ${(short ? MONTHS_SHORT : MONTHS)[Number(m[2]) - 1]} ${m[1]}`
}

const amountDigits = computed(() => formatIDR(props.receipt.amount).replace(/^Rp\s*/, ''))
const contact = computed(() =>
  [props.receipt.business?.address, props.receipt.business?.phone]
    .filter(Boolean)
    .join(' · ')
    .replace(/\s*\n\s*/g, ', ')
)
const rows = computed(() => [
  { label: 'Sudah terima dari', value: props.receipt.from },
  { label: 'Uang sejumlah', value: props.receipt.amountWords, italic: true },
  { label: 'Untuk pembayaran', value: props.receipt.purpose },
  { label: 'Cara bayar', value: props.receipt.method }
])
</script>

<template>
  <article class="receipt-sheet" :class="{ 'is-void': receipt.voided }">
    <aside class="band">
      <img src="/pwa-192x192.png" alt="" class="band-logo" />
      <div class="band-title">KWITANSI</div>
      <div class="band-kind">{{ receipt.kindLabel }}</div>
    </aside>

    <div class="body">
      <header class="head">
        <div class="min-w-0">
          <h1 class="biz">{{ receipt.business?.name || 'OCN' }}</h1>
          <p v-if="contact" class="contact">{{ contact }}</p>
        </div>
        <div class="number-block">
          <div class="muted text-[10px]">Nomor</div>
          <div class="number">{{ receipt.number }}</div>
          <div class="muted text-[11px]">{{ longDate(receipt.issuedAt, true) }}</div>
        </div>
      </header>
      <div class="rule-dark"></div>
      <div class="rule-accent"></div>

      <div class="fields">
        <div v-for="row in rows" :key="row.label" class="field">
          <span class="field-label">{{ row.label }}</span>
          <span class="field-colon">:</span>
          <span class="field-value" :class="{ italic: row.italic }">{{ row.value || '—' }}</span>
        </div>
      </div>

      <div class="lower">
        <div class="money">
          <div class="amount-box">
            <span class="rp">Rp</span>
            <span class="amount">{{ amountDigits }}</span>
          </div>
          <div class="summary">
            <div class="summary-title">{{ receipt.summaryTitle || 'RINGKASAN PROYEK' }}</div>
            <div
              v-for="row in receipt.summary?.rows || []"
              :key="row.label"
              class="summary-row"
              :class="{ strong: row.strong }"
            >
              <span class="truncate">{{ row.label }}</span>
              <span class="font-mono">{{ formatIDR(row.value) }}</span>
            </div>
          </div>
        </div>

        <div class="stamp" :style="{ color: receipt.stamp?.color, borderColor: receipt.stamp?.color }">
          <span>{{ receipt.stamp?.text }}</span>
        </div>

        <div class="sign">
          <div>{{ receipt.city || 'Denpasar' }}, {{ longDate(receipt.issuedAt) }}</div>
          <div>Penerima,</div>
          <div class="sign-space"></div>
          <div class="sign-name">{{ receipt.signer }}</div>
        </div>
      </div>

      <footer class="foot">{{ receipt.footer }}</footer>
    </div>
  </article>
</template>

<style scoped>
.receipt-sheet {
  --ink900: #1f2429;
  --ink700: #3b424b;
  --ink600: #48515c;
  --ink500: #5b6672;
  --ink400: #7a8592;
  --ink300: #aab2bc;
  --ink100: #e9ebee;
  position: relative;
  display: flex;
  width: 794px;
  height: 560px;
  margin: 0 auto;
  background: #fff;
  color: var(--ink900);
  box-shadow: 0 8px 24px rgb(0 0 0 / 0.1);
  overflow: hidden;
  font-family: Inter, -apple-system, 'Segoe UI', Helvetica, Arial, sans-serif;
  -webkit-print-color-adjust: exact;
  print-color-adjust: exact;
}
.muted {
  color: var(--ink500);
}
.band {
  position: relative;
  width: 80px;
  flex-shrink: 0;
  background: var(--ink900);
  border-right: 4px solid #1f7aab;
}
.band-logo {
  position: absolute;
  top: 24px;
  left: 18px;
  width: 40px;
  height: 40px;
  border-radius: 8px;
}
.band-title {
  position: absolute;
  top: 50%;
  left: 38px;
  transform: translate(-50%, -50%) rotate(-90deg);
  color: #fff;
  font-size: 26px;
  font-weight: 800;
  letter-spacing: 10px;
  white-space: nowrap;
}
.band-kind {
  position: absolute;
  bottom: 28px;
  left: 0;
  width: 76px;
  text-align: center;
  color: #e2eef6;
  font-size: 8.5px;
  font-weight: 700;
  letter-spacing: 1px;
}
.body {
  position: relative;
  flex: 1;
  padding: 30px 40px 0 32px;
  display: flex;
  flex-direction: column;
}
.head {
  display: flex;
  justify-content: space-between;
  gap: 16px;
  min-height: 56px;
}
.biz {
  font-size: 20px;
  font-weight: 800;
  letter-spacing: 0.5px;
  line-height: 1.3;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.contact {
  margin-top: 4px;
  font-size: 11px;
  color: var(--ink500);
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
  max-width: 352px;
}
.number-block {
  text-align: right;
  flex-shrink: 0;
}
.number {
  font-family: ui-monospace, 'JetBrains Mono', Consolas, monospace;
  font-size: 15px;
  font-weight: 700;
  margin: 2px 0;
}
.rule-dark {
  margin-top: 6px;
  height: 2px;
  background: var(--ink900);
}
.rule-accent {
  margin-top: 2px;
  height: 1px;
  background: #1f7aab;
}
.fields {
  margin-top: 18px;
}
.field {
  display: grid;
  grid-template-columns: 132px 14px 1fr;
  height: 40px;
}
.field-label,
.field-colon {
  font-size: 12px;
  color: var(--ink500);
  padding-top: 2px;
}
.field-value {
  font-size: 13.5px;
  font-weight: 500;
  min-height: 27px;
  align-self: start;
  border-bottom: 1px dotted var(--ink300);
  line-height: 17px;
  display: -webkit-box;
  -webkit-box-orient: vertical;
  -webkit-line-clamp: 2;
  overflow: hidden;
}
.lower {
  position: relative;
  margin-top: 24px;
  display: flex;
  justify-content: space-between;
  align-items: flex-start;
}
.money {
  width: 270px;
}
.amount-box {
  position: relative;
  display: flex;
  align-items: center;
  gap: 10px;
  height: 60px;
  padding-left: 24px;
  background: #f1f6fa;
  border: 1.5px solid #18628c;
  border-left-width: 8px;
  border-radius: 6px;
}
.rp {
  font-size: 14px;
  font-weight: 600;
  color: #164f71;
}
.amount {
  font-family: ui-monospace, 'JetBrains Mono', Consolas, monospace;
  font-size: 27px;
  font-weight: 800;
}
.summary {
  margin-top: 16px;
}
.summary-title {
  font-size: 9.5px;
  font-weight: 700;
  letter-spacing: 1.2px;
  color: var(--ink500);
  margin-bottom: 4px;
}
.summary-row {
  display: flex;
  justify-content: space-between;
  gap: 8px;
  font-size: 11.5px;
  line-height: 19px;
  color: var(--ink600);
}
.summary-row .font-mono {
  color: var(--ink900);
}
.summary-row.strong {
  margin-top: 4px;
  padding-top: 3px;
  border-top: 1px solid var(--ink300);
  font-weight: 700;
  color: var(--ink900);
}
.stamp {
  position: absolute;
  left: 306px;
  top: 30px;
  min-width: 110px;
  padding: 3px;
  border: 3px solid;
  border-radius: 8px;
  transform: rotate(-12deg);
  opacity: 0.85;
}
.stamp span {
  display: block;
  padding: 6px 18px;
  border: 1px solid currentColor;
  border-radius: 5px;
  text-align: center;
  font-size: 24px;
  font-weight: 800;
  letter-spacing: 4px;
}
.sign {
  width: 200px;
  text-align: center;
  font-size: 12px;
  color: var(--ink700);
  line-height: 18px;
}
.sign-space {
  height: 92px;
  border-bottom: 1px solid var(--ink400);
}
.sign-name {
  margin-top: 4px;
  font-size: 12.5px;
  font-weight: 700;
  color: var(--ink900);
}
.foot {
  position: absolute;
  left: 32px;
  right: 40px;
  bottom: 18px;
  padding-top: 8px;
  border-top: 1px solid var(--ink100);
  font-size: 9.5px;
  color: var(--ink400);
}
.is-void .amount,
.is-void .field-value {
  text-decoration: line-through;
  text-decoration-color: rgb(122 133 146 / 0.6);
}
@media print {
  @page {
    size: A5 landscape;
    margin: 0;
  }
  .receipt-sheet {
    box-shadow: none;
    margin: 0;
  }
}
</style>
