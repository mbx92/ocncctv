<script setup>
// Lembar invoice / penawaran sesuai Penpot "11 · Dokumen · Invoice & Penawaran".
// `doc` dari utils/docModel.js (invoiceDoc / quoteDoc); mode 'ringkas' (pita kiri) atau 'resmi' (kop surat).
// Layar ≥ 640 px dan cetak: lebar A4 (794 px). Ponsel: pita jadi bilah atas, tabel jadi kartu.
const props = defineProps({
  doc: { type: Object, required: true },
  mode: { type: String, default: 'ringkas' }
})

const resmi = computed(() => props.mode === 'resmi')
const contact = computed(() => [props.doc.business.address, props.doc.business.phone].filter(Boolean).join(' · '))
const tableSections = computed(() =>
  resmi.value && props.doc.kind !== 'invoice' && props.doc.kind !== 'notice' ? [{ title: null, items: props.doc.rows }] : props.doc.sections
)
const resmiTotals = computed(() => [...props.doc.totals, { ...props.doc.grand, strong: true }])
</script>

<template>
  <!-- ============================ RINGKAS ============================ -->
  <article v-if="!resmi" class="doc ringkas">
    <aside class="band">
      <img src="/pwa-192x192.png" alt="" class="band-logo" />
      <div class="band-word">{{ doc.bandWord }}</div>
      <div class="band-kind">{{ doc.kindLabel }}</div>
    </aside>

    <div class="body">
      <header class="head">
        <div class="min-w-0">
          <h1 class="biz">{{ doc.business.name }}</h1>
          <p v-if="contact" class="contact">{{ contact }}</p>
        </div>
        <div class="number-block">
          <div class="muted text-[10px]">Nomor</div>
          <div class="number">{{ doc.number }}</div>
          <div class="muted text-[11px]">{{ doc.date }}</div>
        </div>
      </header>
      <div class="rule-dark"></div>
      <div class="rule-accent"></div>

      <section class="info">
        <div class="min-w-0">
          <div class="lab">{{ doc.to.label }}</div>
          <div class="info-name">{{ doc.to.name }}</div>
        </div>
        <div v-if="doc.project" class="min-w-0">
          <div class="lab">{{ doc.project.label }}</div>
          <div class="info-project">{{ doc.project.value }}</div>
        </div>
        <div v-else></div>
        <div class="info-right">
          <template v-if="doc.right">
            <div class="lab">{{ doc.right.label }}</div>
            <div class="info-right-value">{{ doc.right.value }}</div>
          </template>
          <span v-if="doc.badge" class="badge" :class="`badge-${doc.badge.tone}`">{{ doc.badge.text }}</span>
        </div>
      </section>

      <table class="items">
        <thead>
          <tr>
            <th class="c-no">No</th>
            <th>Item</th>
            <th class="c-num w-[84px]">Qty</th>
            <th class="c-num w-[118px]">Harga</th>
            <th class="c-num w-[118px]">Jumlah</th>
          </tr>
        </thead>
        <tbody v-for="(section, s) in doc.sections" :key="s">
          <tr v-if="section.title" class="section-row">
            <td></td>
            <td colspan="4">{{ section.title }}</td>
          </tr>
          <tr v-for="item in section.items" :key="item.no" class="item-row">
            <td class="c-no muted">{{ item.no }}</td>
            <td class="c-name">
              {{ item.name }}
              <div v-if="item.note" class="item-note">{{ item.note }}</div>
              <div class="item-mobile">
                <span>{{ item.qtyLabel }} × {{ item.price }}</span>
                <span class="font-mono text-[var(--ink900)]">{{ item.amount }}</span>
              </div>
            </td>
            <td class="c-num c-qty">{{ item.qtyLabel }}</td>
            <td class="c-num font-mono text-[var(--ink600)]">{{ item.price }}</td>
            <td class="c-num font-mono">{{ item.amount }}</td>
          </tr>
        </tbody>
        <tbody v-if="!doc.rows.length">
          <tr><td colspan="5" class="empty">Belum ada item.</td></tr>
        </tbody>
      </table>
      <div class="table-end"></div>

      <section class="lower">
        <div class="lower-right">
          <dl v-if="doc.totals.length" class="totals">
            <div v-for="row in doc.totals" :key="row.label">
              <dt>{{ row.label }}</dt>
              <dd class="font-mono">{{ row.value }}</dd>
            </div>
          </dl>
          <div class="amount-box">
            <div class="lab !text-[#164f71]">{{ doc.box.label }}</div>
            <div class="amount-line">
              <span class="rp">Rp</span>
              <span class="amount">{{ doc.box.amount }}</span>
            </div>
          </div>
        </div>
        <div class="lower-left">
          <div class="lab">Terbilang</div>
          <p class="terbilang">{{ doc.terbilang }}</p>
          <template v-if="doc.left">
            <div class="lab mt-6">{{ doc.left.title }}</div>
            <p v-for="(line, i) in doc.left.lines" :key="i" class="left-line">{{ line }}</p>
          </template>
        </div>
      </section>

      <section v-if="doc.note || doc.signInRingkas || doc.stamp" class="closing">
        <div class="min-w-0">
          <template v-if="doc.note">
            <div class="lab">Catatan</div>
            <p class="left-line whitespace-pre-line">{{ doc.note }}</p>
          </template>
        </div>
        <div v-if="doc.stamp" class="stamp"><span>{{ doc.stamp.text }}</span></div>
        <div v-if="doc.signInRingkas" class="sign">
          <div>{{ doc.sign.place }}, {{ doc.sign.date }}</div>
          <div>{{ doc.sign.role }}</div>
          <div class="sign-space"></div>
          <div class="sign-name">{{ doc.sign.name }}</div>
        </div>
      </section>

      <footer v-if="doc.footer" class="foot whitespace-pre-line">{{ doc.footer }}</footer>
    </div>
  </article>

  <!-- ============================ RESMI ============================ -->
  <article v-else class="doc resmi">
    <div class="strip"></div>
    <header class="kop">
      <div class="kop-biz">
        <div class="kop-logo"><img src="/pwa-192x192.png" alt="" /></div>
        <div class="min-w-0">
          <h1 class="biz">{{ doc.business.name }}</h1>
          <p v-if="doc.business.address" class="contact !whitespace-normal">{{ doc.business.address }}</p>
          <p v-if="doc.business.phone" class="contact">{{ doc.business.phone }}</p>
        </div>
      </div>
      <dl class="meta">
        <div v-for="m in doc.meta" :key="m.label">
          <dt>{{ m.label }}</dt>
          <dd :class="m.mono ? 'font-mono font-bold' : 'font-semibold'">{{ m.value }}</dd>
        </div>
      </dl>
    </header>
    <div class="rule-dark"></div>
    <div class="rule-accent"></div>

    <div class="title">
      <h2>{{ doc.official.title }}</h2>
      <div class="title-accent"></div>
      <p v-if="doc.official.subtitle">{{ doc.official.subtitle }}</p>
    </div>

    <section class="letter">
      <div v-if="doc.kind !== 'package'" class="mb-6">
        <div class="text-[var(--ink600)]">Kepada Yth.</div>
        <div class="yth-name">{{ doc.to.name }}</div>
        <div class="text-[var(--ink600)]">di tempat</div>
      </div>
      <p>{{ doc.official.greeting }}</p>
      <p class="mt-2">{{ doc.official.intro }}</p>
    </section>

    <table class="items items-resmi">
      <thead>
        <tr>
          <th class="c-no">No</th>
          <th>Uraian</th>
          <th class="c-num w-[56px]">Qty</th>
          <th class="w-[56px]">Sat.</th>
          <th class="c-num w-[118px]">Harga</th>
          <th class="c-num w-[128px]">Jumlah</th>
        </tr>
      </thead>
      <tbody v-for="(section, s) in tableSections" :key="s">
        <tr v-if="section.title" class="section-row section-resmi">
          <td></td>
          <td colspan="5">{{ section.title }}</td>
        </tr>
        <tr v-for="item in section.items" :key="item.no" class="item-row">
          <td class="c-no muted">{{ item.no }}</td>
          <td class="c-name">
            {{ item.name }}
            <div v-if="item.note" class="item-note">{{ item.note }}</div>
            <div class="item-mobile">
              <span>{{ item.qtyLabel }} × {{ item.price }}</span>
              <span class="font-mono text-[var(--ink900)]">{{ item.amount }}</span>
            </div>
          </td>
          <td class="c-num c-qty font-mono">{{ item.qty }}</td>
          <td class="c-qty text-[var(--ink600)]">{{ item.unit }}</td>
          <td class="c-num font-mono text-[var(--ink600)]">{{ item.price }}</td>
          <td class="c-num font-mono">{{ item.amount }}</td>
        </tr>
      </tbody>
      <tbody v-if="!doc.rows.length">
        <tr><td colspan="6" class="empty">Belum ada item.</td></tr>
      </tbody>
      <tfoot>
        <tr v-for="row in resmiTotals" :key="row.label" :class="{ strong: row.strong }">
          <td colspan="5" class="t-label">{{ row.label }}</td>
          <td class="c-num font-mono t-value">{{ row.value }}</td>
        </tr>
      </tfoot>
    </table>

    <p class="terbilang-resmi">Terbilang: {{ doc.terbilang }}</p>

    <section v-if="doc.official.terms.length" class="terms">
      <div class="lab">Keterangan</div>
      <ul>
        <li v-for="(t, i) in doc.official.terms" :key="i">{{ t }}</li>
      </ul>
    </section>
    <p v-if="doc.official.closing" class="closing-text">{{ doc.official.closing }}</p>

    <section class="sign-resmi">
      <div v-if="doc.stamp" class="stamp stamp-resmi"><span>{{ doc.stamp.text }}</span></div>
      <div class="sign">
        <div>{{ doc.sign.place }}, {{ doc.sign.date }}</div>
        <div>{{ doc.sign.role }}</div>
        <div class="h-[84px]"></div>
        <div class="sign-name sign-name-resmi">{{ doc.sign.name }}</div>
        <div class="text-[11px] text-[var(--ink600)]">{{ doc.sign.org }}</div>
        <div class="text-[10px] text-[var(--ink400)]">{{ doc.sign.hint }}</div>
      </div>
    </section>

    <footer class="foot foot-resmi">{{ [doc.business.name, doc.business.address, doc.business.phone].filter(Boolean).join(' · ') }}</footer>
  </article>
</template>

<style scoped>
.doc {
  --ink900: #1f2429;
  --ink700: #3b424b;
  --ink600: #48515c;
  --ink500: #5b6672;
  --ink400: #7a8592;
  --ink300: #aab2bc;
  --ink100: #e9ebee;
  --a50: #f1f6fa;
  --a100: #e2eef6;
  --a500: #1f7aab;
  --a600: #18628c;
  --a700: #164f71;
  position: relative;
  margin: 0 auto;
  width: 100%;
  background: #fff;
  color: var(--ink900);
  font-family: Inter, -apple-system, 'Segoe UI', Helvetica, Arial, sans-serif;
  font-size: 12.5px;
  overflow-wrap: anywhere;
  -webkit-print-color-adjust: exact;
  print-color-adjust: exact;
}
.muted {
  color: var(--ink500);
}
.lab {
  font-size: 9.5px;
  font-weight: 700;
  letter-spacing: 1.2px;
  text-transform: uppercase;
  color: var(--ink500);
}
.biz {
  font-size: 20px;
  font-weight: 800;
  letter-spacing: 0.5px;
  line-height: 1.25;
}
.contact {
  margin-top: 4px;
  font-size: 11px;
  color: var(--ink500);
}
.rule-dark {
  height: 2px;
  background: var(--ink900);
}
.rule-accent {
  margin-top: 2px;
  height: 1px;
  background: var(--a500);
}

/* ---------- tabel (dipakai kedua mode) ---------- */
.items {
  width: 100%;
  border-collapse: collapse;
}
.items thead tr {
  background: var(--a50);
}
.items th {
  padding: 10px 6px;
  font-size: 9.5px;
  font-weight: 700;
  letter-spacing: 1px;
  text-transform: uppercase;
  color: var(--a700);
  text-align: left;
  white-space: nowrap;
  border-bottom: 1.5px solid var(--a600);
}
.items td {
  padding: 8px 6px;
  vertical-align: top;
}
.items .c-no {
  width: 40px;
  padding-left: 12px;
}
.items .c-num {
  text-align: right;
  white-space: nowrap;
}
.item-row td {
  border-bottom: 1px solid var(--ink100);
  font-size: 12px;
}
.item-row .c-name {
  font-size: 12.5px;
  font-weight: 500;
}
.item-note {
  margin-top: 2px;
  font-size: 10.5px;
  font-weight: 400;
  color: var(--ink400);
}
.item-mobile {
  display: none;
}
.item-row {
  break-inside: avoid;
}
.section-row td {
  padding: 12px 6px 4px;
  font-size: 9px;
  font-weight: 700;
  letter-spacing: 1.2px;
  text-transform: uppercase;
  color: var(--ink500);
}
.empty {
  padding: 24px;
  text-align: center;
  color: var(--ink400);
}

.badge {
  display: inline-block;
  margin-top: 8px;
  padding: 4px 11px;
  border-radius: 999px;
  font-size: 9.5px;
  font-weight: 700;
  letter-spacing: 1px;
}
.badge-unpaid {
  color: #b45309;
  background: #fef3c7;
}
.badge-paid {
  color: #15803d;
  background: #dcfce7;
}
.stamp {
  color: #b42318;
  border: 3px solid currentColor;
  border-radius: 8px;
  padding: 3px;
  transform: rotate(-12deg);
  opacity: 0.8;
  width: max-content;
}
.stamp span {
  display: block;
  padding: 6px 26px;
  border: 1px solid currentColor;
  border-radius: 5px;
  font-size: 24px;
  font-weight: 800;
  letter-spacing: 4px;
}
.sign {
  text-align: center;
  font-size: 12px;
  line-height: 18px;
  color: var(--ink700);
}
.sign-name {
  font-size: 12.5px;
  font-weight: 700;
  color: var(--ink900);
}

/* ============================ RINGKAS ============================ */
.ringkas {
  display: flex;
  flex-direction: column;
}
.ringkas .band {
  display: flex;
  align-items: center;
  gap: 12px;
  padding: 10px 16px;
  background: var(--ink900);
  border-bottom: 4px solid var(--a500);
  color: #fff;
}
.band-logo {
  width: 32px;
  height: 32px;
  border-radius: 8px;
}
.band-word {
  font-size: 16px;
  font-weight: 800;
  letter-spacing: 6px;
}
.band-kind {
  display: none;
  margin-left: auto;
  font-size: 9px;
  font-weight: 700;
  letter-spacing: 1px;
  color: var(--a100);
}
.ringkas .body {
  padding: 20px 16px 16px;
  display: flex;
  flex-direction: column;
  flex: 1;
}
.head {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  gap: 8px 16px;
  padding-bottom: 12px;
}
.number-block {
  text-align: left;
}
.number {
  font-family: ui-monospace, 'JetBrains Mono', Consolas, monospace;
  font-size: 15px;
  font-weight: 700;
  margin: 2px 0;
}
.info {
  display: grid;
  grid-template-columns: 1fr;
  gap: 14px;
  padding: 20px 0 22px;
}
.info-name {
  margin-top: 6px;
  font-size: 14px;
  font-weight: 700;
}
.info-project {
  margin-top: 6px;
  font-size: 13px;
  font-weight: 600;
}
.info-right-value {
  margin-top: 6px;
  font-size: 13px;
  font-weight: 700;
}
.table-end {
  height: 1px;
  background: var(--ink900);
  margin-top: 6px;
}
.lower {
  display: flex;
  flex-direction: column-reverse;
  gap: 20px;
  padding-top: 18px;
}
.totals > div {
  display: flex;
  justify-content: space-between;
  gap: 12px;
  font-size: 12px;
  line-height: 22px;
  color: var(--ink600);
}
.totals dd {
  color: var(--ink900);
}
.totals {
  border-bottom: 1px solid var(--ink300);
  padding-bottom: 6px;
  margin-bottom: 12px;
}
.amount-box {
  padding: 10px 12px 10px 24px;
  background: var(--a50);
  border: 1.5px solid var(--a600);
  border-left-width: 8px;
  border-radius: 6px;
}
.amount-line {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 10px;
  margin-top: 6px;
}
.rp {
  font-size: 14px;
  font-weight: 600;
  color: var(--a700);
}
.amount {
  font-family: ui-monospace, 'JetBrains Mono', Consolas, monospace;
  font-size: 26px;
  font-weight: 800;
  line-height: 1.1;
}
.terbilang {
  margin-top: 6px;
  font-size: 13px;
  font-weight: 500;
  font-style: italic;
}
.left-line {
  margin-top: 6px;
  font-size: 11.5px;
  line-height: 1.6;
  color: var(--ink600);
}
.closing {
  position: relative;
  display: flex;
  flex-direction: column;
  gap: 20px;
  padding-top: 36px;
}
.closing .stamp {
  align-self: center;
}
.closing .sign {
  width: 200px;
  align-self: flex-end;
}
.sign-space {
  height: 92px;
  border-bottom: 1px solid var(--ink400);
}
.closing .sign-name {
  margin-top: 4px;
}
.foot {
  margin-top: 32px;
  padding-top: 8px;
  border-top: 1px solid var(--ink100);
  font-size: 9.5px;
  color: var(--ink400);
}

/* Ponsel: tabel jadi kartu */
@media screen and (max-width: 639px) {
    .items thead {
      display: none;
    }
    /* Tabel jadi blok: kolom tersembunyi tidak lagi menyempitkan uraian */
    .items,
    .items tbody,
    .items tfoot {
      display: block;
    }
    .items tr {
      display: flex;
    }
    .items .c-name,
    .section-row td:last-child {
      flex: 1;
      min-width: 0;
    }
    .items tfoot tr {
      justify-content: space-between;
    }
    .items-resmi tfoot tr.strong {
      background: var(--a50);
      border-bottom: 1.5px solid var(--ink900);
    }
    .items-resmi tfoot tr.strong td {
      border-bottom: 0;
    }
    .items .c-no,
    .items .c-num,
    .items .c-qty {
      display: none;
    }
    .item-row .c-name {
      padding: 10px 0;
    }
    .item-mobile {
      display: flex;
      justify-content: space-between;
      gap: 12px;
      margin-top: 4px;
      font-size: 12px;
      font-weight: 400;
      color: var(--ink500);
    }
    .section-row td:first-child {
      display: none;
    }
    .section-row td {
      padding-left: 0;
    }
    .items tfoot td.t-label {
      text-align: left;
    }
    .items tfoot td.c-num {
      display: table-cell;
    }
}

/* Layar lebar & cetak: lembar A4 sesuai desain */
@media (min-width: 640px), print {
  .doc {
    width: 794px;
    min-height: 1123px;
    margin: 24px auto;
    box-shadow: 0 8px 24px rgb(0 0 0 / 0.08);
  }
  .ringkas {
    flex-direction: row;
  }
  .ringkas .band {
    position: relative;
    display: block;
    width: 80px;
    flex-shrink: 0;
    padding: 0;
    border-bottom: 0;
    border-right: 4px solid var(--a500);
  }
  .band-logo {
    position: absolute;
    top: 24px;
    left: 18px;
    width: 40px;
    height: 40px;
  }
  .band-word {
    position: absolute;
    top: 50%;
    left: 38px;
    transform: translate(-50%, -50%) rotate(-90deg);
    font-size: 26px;
    letter-spacing: 10px;
    white-space: nowrap;
  }
  .band-kind {
    display: block;
    position: absolute;
    bottom: 32px;
    left: 0;
    width: 76px;
    margin: 0;
    text-align: center;
    font-size: 8.5px;
  }
  .ringkas .body {
    padding: 30px 40px 18px 32px;
  }
  .info {
    grid-template-columns: 288px 1fr 180px;
    gap: 0;
  }
  .info-right,
  .number-block {
    text-align: right;
  }
  .lower {
    display: grid;
    grid-template-columns: 1fr 284px;
    gap: 28px;
  }
  .lower-left {
    grid-column: 1;
    grid-row: 1;
  }
  .lower-right {
    grid-column: 2;
    grid-row: 1;
  }
  .closing {
    display: grid;
    grid-template-columns: 1fr 200px;
    padding-top: 44px;
  }
  .closing .stamp {
    position: absolute;
    left: 250px;
    top: 92px;
  }
  .closing .sign {
    grid-column: 2;
  }
  .ringkas .foot {
    margin-top: auto;
  }
}
@media print {
  .doc {
    margin: 0;
    box-shadow: none;
  }
  /* Pita menempel di setiap halaman cetak */
  .ringkas .band {
    position: fixed;
    top: 0;
    bottom: 0;
    left: 0;
  }
  .ringkas .body {
    margin-left: 80px;
  }
  .items thead {
    display: table-header-group;
  }
}

/* ============================ RESMI ============================ */
.resmi {
  padding: 0 16px 16px;
  font-size: 12.5px;
}
.strip {
  margin: 0 -16px 24px;
  height: 8px;
  background: var(--ink900);
  border-bottom: 2px solid var(--a500);
}
.kop {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  gap: 12px 24px;
  padding-bottom: 14px;
}
.kop-biz {
  display: flex;
  gap: 14px;
  min-width: 0;
}
.kop-logo {
  width: 52px;
  height: 52px;
  flex-shrink: 0;
  display: grid;
  place-items: center;
  border-radius: 10px;
  background: var(--ink900);
}
.kop-logo img {
  width: 40px;
  height: 40px;
  border-radius: 8px;
}
.meta > div {
  display: flex;
  justify-content: space-between;
  gap: 24px;
  font-size: 11px;
  line-height: 17px;
}
.meta dt {
  color: var(--ink500);
}
.meta {
  min-width: 230px;
}
.title {
  padding: 24px 0 4px;
  text-align: center;
}
.title h2 {
  font-size: 20px;
  font-weight: 800;
  letter-spacing: 3px;
}
.title-accent {
  width: 48px;
  height: 3px;
  margin: 8px auto 10px;
  background: var(--a500);
}
.title p {
  font-size: 12.5px;
  font-weight: 500;
  color: var(--ink600);
}
.letter {
  padding: 22px 0 16px;
  line-height: 1.5;
}
.yth-name {
  font-size: 14px;
  font-weight: 700;
}
.items-resmi thead tr th {
  border-top: 1px solid var(--a600);
  border-bottom: 1px solid var(--a600);
}
.items-resmi thead tr th:first-child {
  border-left: 1px solid var(--a600);
}
.items-resmi thead tr th:last-child {
  border-right: 1px solid var(--a600);
}
.section-resmi td {
  background: #fafbfc;
  padding: 6px;
  border-bottom: 1px solid var(--ink100);
}
.items-resmi tfoot td {
  padding: 7px 6px;
  font-size: 12px;
  color: var(--ink600);
}
.items-resmi tfoot .t-label {
  text-align: right;
}
.items-resmi tfoot .t-value {
  color: var(--ink900);
}
.items-resmi tfoot tr.strong td {
  background: var(--a50);
  padding: 9px 6px;
  font-size: 12.5px;
  font-weight: 700;
  color: var(--ink900);
  border-bottom: 1.5px solid var(--ink900);
}
.items-resmi tfoot tr.strong .t-value {
  font-size: 14px;
  font-weight: 800;
}
.terbilang-resmi {
  margin-top: 12px;
  font-weight: 500;
  font-style: italic;
}
.terms {
  margin-top: 22px;
}
.terms ul {
  margin-top: 8px;
}
.terms li {
  position: relative;
  padding-left: 16px;
  margin-top: 3px;
  font-size: 12px;
  line-height: 17px;
  color: var(--ink700);
}
.terms li::before {
  content: '';
  position: absolute;
  left: 2px;
  top: 6px;
  width: 4px;
  height: 4px;
  border-radius: 2px;
  background: var(--a500);
}
.closing-text {
  margin-top: 14px;
  line-height: 1.5;
}
.sign-resmi {
  position: relative;
  display: flex;
  justify-content: flex-end;
  padding-top: 30px;
  break-inside: avoid;
}
.sign-resmi .sign {
  width: 250px;
}
.sign-name-resmi {
  display: inline-block;
  min-width: 150px;
  padding-bottom: 2px;
  border-bottom: 1px solid var(--ink900);
  font-size: 13px;
}
.stamp-resmi {
  position: absolute;
  left: 160px;
  top: 70px;
}
.foot-resmi {
  text-align: center;
}
@media (max-width: 639px) {
  .stamp-resmi {
    left: 0;
  }
}
@media (min-width: 640px), print {
  .resmi {
    display: flex;
    flex-direction: column;
    padding: 0 64px 18px;
  }
  .strip {
    margin: 0 -64px 28px;
  }
  .foot-resmi {
    margin-top: auto;
  }
}
</style>
