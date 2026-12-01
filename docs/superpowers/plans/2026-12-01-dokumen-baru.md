# Dokumen baru (invoice & penawaran) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Invoice & penawaran (ringkas + resmi) tampil sesuai desain Penpot di web, PDF, dan tablet.

**Architecture:** `utils/docModel.js` (murni) mengubah payload invoice/penawaran menjadi model dokumen; renderer web (`DocSheet.vue`), PDF (`server/utils/docPdf.js`), dan tablet (Dart) hanya menggambar model.

**Tech Stack:** Nuxt 3, pdf-lib, node:test, Flutter.

**Spec:** `docs/superpowers/specs/2026-12-01-dokumen-baru-design.md`

## Global Constraints

- Warna: ink900 #1F2429, ink700 #3B424B, ink600 #48515C, ink500 #5B6672, ink400 #7A8592, ink300 #AAB2BC, ink100 #E9EBEE, a50 #F1F6FA, a100 #E2EEF6, a500 #1F7AAB, a600 #18628C, a700 #164F71; belum lunas #B45309/#FEF3C7; lunas #15803D/#DCFCE7; cap LUNAS #B42318.
- A4 794×1123 px = 595.28×841.89 pt.
- Fungsi publik PDF tidak berubah namanya.

## Review Focus

1. Invoice tanpa item / tanpa DP / dengan diskon persen — baris total benar, tanpa baris kosong.
2. Item sangat banyak (40+) — PDF berlanjut ke halaman 2+ tanpa teks menimpa kaki.
3. Teks di luar WinAnsi (emoji, "≈") di nama item — PDF tidak crash.
4. Paket tanpa pelanggan — lembar penawaran tetap utuh.
5. Ponsel 360 px — tautan publik terbaca (tanpa gulir horizontal).

### Task 1: Payload — kwitansi terkait & kota
- Modify: `server/utils/invoice.js` (`buildInvoicePayload` menambah `receipts`, `city`; `toInvoicePayload` menambah `city`), `server/utils/rabQuote.js` (`city`), `server/utils/packages.js` (`city`).
- Produces: `invoice.receipts: [{number, kind:'dp'|'settlement', date:'YYYY-MM-DD', amount}]`, `invoice.city`, `quote.city`.

### Task 2: Model dokumen
- Create: `utils/docModel.js`, Test: `tests/server/docModel.test.mjs`.
- Produces: `invoiceDoc(invoice) → Doc`, `quoteDoc(quote) → Doc`, `formatDocIDR(n)`, `formatDocDate(ymd, short)`.
- Doc: `{ kind, bandWord, kindLabel, number, date, dateLong, to:{label,name,sub}, project:{label,value}|null, right:{label,value}|null, badge:{text,tone}|null, stamp:{text}|null, sections:[{title, items:[{no,name,service,qty,unit,qtyLabel,price,amount,note}]}], rows: flat items, totals:[{label,value,strong}], box:{label,amount}, terbilang, left:{title,lines}|null, note, sign:{place,date,role,name,org,hint}, official:{title,subtitle,greeting,intro,terms,closing}, meta:[{label,value,mono}], footer, business:{name,address,phone} }`.
- Tests: label DP (0/1/2 kwitansi), diskon, lunas vs belum (badge, stamp, box label, left block), paket tanpa pelanggan, pengelompokan Barang/Jasa penawaran, terbilang.

### Task 3: PDF
- Create: `server/utils/docPdf.js` (`renderDocPdf(doc, mode)`), Modify: `invoicePdf.js`, `rabQuotePdf.js` jadi pembungkus tipis. Test: `tests/server/docPdf.test.mjs` (A4, 50 item → ≥2 halaman, teks non-WinAnsi tidak crash, kedua mode).

### Task 4: Web
- Create: `components/DocSheet.vue` (prop `doc`, `mode`). Modify: 4 lembar lama jadi pembungkus `<DocSheet>`.
- Verifikasi: `npm run build`, tangkapan layar headless desktop + 360 px.

### Task 5: Tablet
- Create: `tablet/lib/features/sales/doc_model.dart`, `doc_paper.dart` (ringkas & resmi). Modify: `invoice_screen.dart`, `sales_data.dart` (receipts, city). Hapus `invoice_official.dart` & `_Paper`. Test: unit model + widget. Versi 0.2.4+6, APK.
