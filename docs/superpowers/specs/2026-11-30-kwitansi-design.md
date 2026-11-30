# Kwitansi DP & Pelunasan — Desain

Tanggal: 30 Nov 2026 · Status: menunggu persetujuan

## Maksud

Pelanggan membayar uang muka (DP) dan pelunasan untuk proyek. OCN perlu menerbitkan **kwitansi** sebagai bukti terima.
Kwitansi dicetak dan dikirim sebagai **PDF lewat WhatsApp**.

Ada tiga kemungkinan soal DP:
- proyek tanpa DP;
- DP dicatat saat proyek dimulai;
- pelanggan mengirim DP lebih dulu, kapan saja setelah deal.

Desain visual: Penpot, halaman **"10 · Dokumen · Kwitansi"**. Ada dua board:
- **Kwitansi · Uang muka (DP)**
- **Kwitansi · Pelunasan**

Ukurannya A5 mendatar (794×560 pt pada 96 dpi).

## Tujuan

1. Setiap DP yang dicatat mendapat kwitansi bernomor tetap.
2. Saat invoice ditandai lunas, terbit kwitansi pelunasan untuk sisa tagihan (total invoice − DP).
3. Kwitansi bisa:
   - dilihat dan dicetak di web;
   - diunduh sebagai PDF;
   - dibagikan lewat tautan publik (tombol WhatsApp).
4. Ringkasan proyek di kwitansi otomatis dan konsisten dengan invoice: nilai proyek, dibayar sampai kwitansi ini, sisa.

## Bukan tujuan (fase ini)

- **Cicilan** di antara DP dan pelunasan. Ini menjadi pendekatan B kelak.
- Kwitansi untuk penjualan non-proyek (marketplace/stok). Kode dibuat agar bisa diperluas, tetapi UI hanya untuk proyek.
- Mengubah perhitungan laporan modal, dasbor, invoice, atau pengingat jatuh tempo.

## Anti-tujuan

- Nomor kwitansi berubah atau bergeser setelah DP lain diedit atau dihapus.
- Angka "sisa tagihan" di kwitansi berbeda dari invoice.
- Edit DP dari tablet versi lama rusak.

## Pendekatan

| | Pendekatan | Untung / rugi |
|---|---|---|
| **A (dipilih)** | Kwitansi menempel ke data yang ada: DP (`project_down_payments`) dan status lunas invoice (`sales`). | Laporan tidak tersentuh, pekerjaan sedang. Belum ada cicilan. |
| B | Buku penerimaan tunggal untuk semua uang masuk, status lunas dihitung dari total. | Siap cicilan, tetapi migrasi DP dan mengubah modal/dasbor/invoice/pengingat. Sekitar 3× lebih besar dan berisiko menggeser angka. |
| C | Kwitansi sebagai dokumen manual lepas. | Cepat, tetapi sisa tagihan bisa tidak cocok dengan invoice. Ditolak. |

Pemilik memilih **A**.

## Desain

### Data

Tabel baru **`payment_receipts`** adalah register kwitansi yang terbit. Isinya bukan sumber angka keuangan.

| Kolom | Isi |
|---|---|
| `id` | serial |
| `number` | teks unik, format `KWT/YYMM/NNNN` |
| `kind` | `dp` \| `settlement` |
| `product_id` | FK proyek, `on delete cascade` |
| `down_payment_id` | FK `project_down_payments`, `on delete set null`; hanya untuk `dp` |
| `sale_id` | FK `sales`, `on delete set null`; hanya untuk `settlement` |
| `issued_at` | date |
| `voided_at` | timestamp null; diisi saat DP dihapus atau invoice dibatalkan lunas |
| `created_at` | timestamp |

Unik parsial:
- satu kwitansi aktif per `down_payment_id`;
- satu kwitansi aktif per `sale_id` (kind settlement).

**`invoice_share_links` tidak dipakai untuk kwitansi.** Dibuat tabel baru `receipt_share_links` (`receipt_id`, `token`, `expires_at`), meniru tabel invoice. Masa berlaku memakai pengaturan yang sama (`invoiceShareTtlDays`).

**Nomor kwitansi:**
- Format `KWT/YYMM/NNNN`. `YYMM` diambil dari tanggal terbit.
- Urutan per bulan, gabungan DP dan pelunasan, dialokasikan di dalam transaksi seperti `allocateInvoiceNumber`.
- Nomor tidak pernah dipakai ulang. Kwitansi yang dibatalkan tetap memegang nomornya.

### Kapan kwitansi terbit

- **DP:** terbit otomatis saat DP disimpan (baru). Tanggal terbit = tanggal DP.
  - Mengubah jumlah, tanggal, atau metode DP tidak mengubah nomor. Isi kwitansi selalu dirender dari data DP terkini.
  - Menghapus DP mengisi `voided_at` kwitansinya.
- **Pelunasan:** terbit otomatis saat invoice proyek ditandai **lunas**, lewat `PUT /api/sales/:id/payment` dan pembuatan penjualan dengan status lunas. Tanggal terbit = `paidAt`.
  - Ditandai belum lunas lagi → kwitansi dibatalkan.
  - Lunas lagi → kwitansi baru dengan nomor baru.
  - Jika sisa tagihan Rp 0 (DP sudah menutup semuanya), kwitansi pelunasan tetap terbit dengan nominal Rp 0, cap LUNAS.

### Simpan DP tanpa merusak tablet lama

`PUT /api/products/:id/down-payments` saat ini menghapus semua DP lalu menulis ulang. Endpoint diubah menjadi sinkronisasi berdasarkan `id`:
- baris dengan `id` yang dikenal → **update**;
- baris tanpa `id` → **insert** (dan terbitkan kwitansi);
- `id` lama yang tidak dikirim lagi → **delete** (dan batalkan kwitansi).

Tablet lama tidak mengirim `id`. Untuk klien seperti itu, baris dicocokkan ke DP lama menurut urutan (tanggal, id). Dengan begitu nomor kwitansi tetap stabil saat tablet lama menyimpan daftar yang sama. Respons kini memuat `id` dan `receipt` per baris.

### Isi kwitansi (render)

Fungsi `buildReceipt(receiptId)` di server menghasilkan objek yang dipakai oleh halaman web, PDF, dan tablet.

| Bagian | Sumber |
|---|---|
| Kop | Nama usaha, alamat, telepon, logo dari Pengaturan, sama seperti invoice |
| Nomor, tanggal | `number`, `issued_at` |
| Sudah terima dari | `products.customer_name` → fallback nama pelanggan di invoice → "Pelanggan" |
| Uang sejumlah | `terbilangRupiah(amount)` |
| Untuk pembayaran (DP) | "Uang muka {nama proyek}" + catatan DP jika ada |
| Untuk pembayaran (pelunasan) | "Pelunasan invoice {INV-…} · {nama proyek}" |
| Cara bayar | metode (Tunai / Transfer / Lainnya) + catatan metode |
| Nominal (DP) | jumlah DP |
| Nominal (pelunasan) | `saleSettled().due`, yaitu total invoice − DP |
| Ringkasan: nilai proyek | jika ada invoice → net invoice (setelah diskon); jika belum → pendapatan proyek dari baris RAB + tambahan (`summarizeProjectRevenue().revenue`) |
| Ringkasan: dibayar | DP: kumulatif DP aktif sampai kwitansi ini (urut tanggal, id). Pelunasan: baris "Uang muka" (total DP, beserta nomor kwitansi DP) dan "Dibayar dengan kwitansi ini" |
| Ringkasan: sisa | nilai proyek − dibayar, minimal 0 |
| Cap | DP: "DP" oranye. Pelunasan: "LUNAS" merah. Dibatalkan: "BATAL" abu-abu |
| Penanda tangan | `signer` invoice resmi (Pengaturan) → nama usaha |
| Kota | pengaturan baru `receiptCity` (bawaan "Denpasar") |

### Tampilan

- **Web, halaman proyek (ProjectWorkspace):**
  - panel "Uang muka (DP)" mendapat nomor kwitansi dan tombol **Kwitansi** di tiap baris;
  - tab invoice mendapat tombol **Kwitansi pelunasan** saat lunas.
- **Halaman kwitansi** `/receipts/:id` (admin) dan publik `/k/:token`: lembar sesuai desain Penpot, dengan tombol Cetak, Unduh PDF, dan Bagikan WhatsApp. WhatsApp dibuka lewat `https://wa.me/?text=` berisi pesan dan tautan.
- **PDF:** `GET /api/receipts/:id/pdf` dan `GET /api/public/receipts/:token/pdf`, dibuat dengan pdf-lib seperti `invoicePdf.js`, A5 mendatar.
- **Cetak dari browser:** CSS `@page { size: A5 landscape }`.

### Tablet (fase 2, setelah web jalan)

- Tab DP proyek menampilkan nomor kwitansi, dengan tombol buka PDF dan bagikan tautan.
- Kwitansi pelunasan tampil di layar invoice.
- Rilis lewat pembaruan otomatis.

## Batasan

- Migrasi SQL manual + `meta/_journal.json`; migrator berjalan di entrypoint Docker.
- DP lama yang sudah ada: migrasi **tidak** menerbitkan kwitansi otomatis. Kwitansi untuk DP lama terbit saat admin menekan "Terbitkan kwitansi" di baris itu. Ini mencegah ratusan nomor terbit sekaligus untuk proyek lama.
- Hak akses: membuat dan melihat kwitansi hanya untuk admin/staf, sama seperti invoice. Teknisi tidak.
- Setiap terbit dan batal dicatat di audit log.

## Keputusan yang diambil builder (bisa dikoreksi)

1. Nomor `KWT/YYMM/NNNN`, urutan per bulan.
2. Kwitansi pelunasan Rp 0 tetap terbit jika DP menutup seluruh tagihan.
3. DP lama tidak otomatis diberi kwitansi.
4. Tablet dikerjakan setelah web (fase 2).
5. Isi kwitansi dirender langsung dari data terkini, bukan snapshot. Edit DP sesudah kwitansi terkirim ikut mengubah isi kwitansi, nomornya tetap.

## Diserahkan ke builder

- Tata letak komponen Vue/PDF mengikuti board Penpot.
- Nama file, endpoint pembantu, dan test.
