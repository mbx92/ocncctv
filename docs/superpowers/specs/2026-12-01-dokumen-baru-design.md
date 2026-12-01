# Tampilan baru invoice & penawaran (ringkas + resmi)

## Intent

Desain Penpot "11 · Dokumen · Invoice & Penawaran" (disetujui 1 Des 2026) diterapkan ke semua tempat dokumen tampil: halaman web (admin dan tautan publik `/i`, `/q`, `/p`), PDF, dan layar invoice tablet. Invoice, penawaran, dan kwitansi menjadi satu keluarga visual.

## Desain (dari Penpot)

- **Ringkas**: pita gelap kiri (76 px + aksen biru 4 px) dengan logo dan kata dokumen tegak (INVOICE / PENAWARAN / PAKET), label jenis di bawah pita. Kop: nama usaha, alamat · telepon; kanan: Nomor, nomor, tanggal. Info 3 kolom (kepada · proyek/pekerjaan · jatuh tempo/tanggal lunas/jenis pekerjaan + label status). Tabel NO · ITEM · QTY · HARGA · JUMLAH dengan seksi. Total di kanan, kotak nominal biru. Kiri: terbilang + blok (Pembayaran / Kwitansi terkait / Keterangan). Catatan + tanda tangan. Cap LUNAS bila lunas. Kaki.
- **Resmi**: kop surat (strip gelap atas, logo di kotak gelap, nama, alamat, meta kanan No./Tanggal/Status/Jatuh tempo atau Dibayar). Judul tengah + garis aksen + subjudul. Kepada Yth. … di tempat, salam, pengantar. Tabel NO · URAIAN · QTY · SAT. · HARGA · JUMLAH (seksi untuk invoice), baris total di dalam tabel, baris akhir disorot. Terbilang, KETERANGAN berbutir, penutup, tanda tangan (kota, tanggal, salam penutup, nama, nama usaha, petunjuk). Cap LUNAS bila lunas. Kaki.

## Pemetaan data (keputusan builder)

1. Alamat/telepon pelanggan tidak ada di sistem → tidak ditampilkan; kolom kepada berisi nama pelanggan saja.
2. Tagline "CCTV · Jaringan · Keamanan" tidak ada di pengaturan → tidak ditampilkan.
3. Ringkas invoice belum lunas: blok kiri "PEMBAYARAN" = `official.terms` (teks keterangan invoice dari Pengaturan, tempat rekening ditulis).
4. Invoice lunas: blok "KWITANSI TERKAIT" = kwitansi aktif proyek (DP + pelunasan). Payload invoice mendapat `receipts: [{number, kind, date, amount}]`. Bila tidak ada kwitansi, blok kembali ke "PEMBAYARAN".
5. Baris DP: "Uang muka · KWT/…" bila tepat satu kwitansi DP; "Uang muka · N kwitansi" bila lebih; "Uang muka (DP)" bila tidak ada.
6. Catatan = `notes` (sembunyi bila kosong). Kaki = `business.footer`.
7. Tanda tangan ringkas & resmi: kota = `receiptCity` (bawaan Denpasar), tanggal = tanggal lunas (invoice lunas) atau tanggal dokumen, nama = `official.signer` atau nama usaha.
8. Penawaran ringkas mengelompokkan item Barang/Jasa (dari `lineType`); penawaran resmi daftar datar seperti sekarang.
9. Paket (`docLabel: 'Paket'`, tanpa pelanggan) memakai lembar penawaran: pita "PAKET", kolom kepada diganti nama paket.
10. Diskon tampil sebagai baris total bila > 0.

## Pendekatan

Satu model dokumen bersama (`utils/docModel.js`, fungsi murni): `invoiceDoc(invoice)` dan `quoteDoc(quote)` menghasilkan objek siap-gambar (teks sudah diformat). Renderer hanya menggambar: `DocSheet.vue` (web, responsif), `server/utils/docPdf.js` (pdf-lib, A4, multi-halaman, kepala tabel diulang), dan model + widget Dart di tablet untuk invoice. Alternatif (menulis ulang tiap renderer langsung dari payload) ditolak: empat salinan logika label/total yang mudah berbeda.

## Batasan

- Tampilan web tetap terbaca di ponsel (tautan publik): di bawah `sm`, pita menjadi bilah atas dan tabel menjadi kartu.
- PDF memakai font standar (Helvetica/Courier, WinAnsi) seperti kwitansi.
- Nama fungsi publik tetap: `buildInvoicePdf(invoice, {style})`, `buildRabQuotePdf(quote, {style})`, `invoicePdfFilename`, `rabQuotePdfFilename`.
- Item banyak → PDF berlanjut ke halaman berikut; desain halaman lanjutan: pita/kop tetap, tabel dilanjutkan dengan kepala tabel.
