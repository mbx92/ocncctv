# OCN Tablet (Flutter)

Aplikasi tablet Android untuk ruang kerja OCN. Desain mengacu ke file Penpot **OCN New Face**
(halaman 03 dan 06–09, layar 1280×800). Datanya diambil dari server Nuxt di repo ini (`../server/api`).

## Menjalankan

```bash
cd tablet
flutter pub get
flutter run                                   # emulator: server default http://10.0.2.2:3000
flutter run --dart-define=API_BASE_URL=https://apps.ocnetworks.web.id   # server produksi
```

Alamat server juga bisa diganti dari layar Masuk lewat **Ubah server**. Pengaturan ini disimpan di perangkat.

Login memakai cookie sesi `ocn_session` yang sama dengan versi web (berlaku 30 hari). Server tidak perlu diubah.

## Build APK untuk tablet

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://apps.ocnetworks.web.id
```

APK ini masih ditandatangani dengan kunci debug: cukup untuk dipasang manual, belum untuk Play Store.

## Test

```bash
flutter analyze
flutter test        # unit (format, API, model, navigasi) + alur widget di 1280×800 dan 800×1280
```

## Editor RAB (T1)

- Item diambil dari tiga sumber: katalog supplier (`/api/catalog/search`), stok gudang (`/api/packaging`), dan master jasa (`/api/services`).
- Harga jual otomatis memakai margin dan pembulatan dari Pengaturan, dengan rumus yang sama seperti web.
- Kabel roll dijual per meter: tombol + menambah 1 roll.
- Perubahan tersimpan otomatis sekitar 1 detik setelah sentuhan terakhir. Satu PUT mengirim header dan semua baris, sama seperti tombol "Simpan baris" di web.
- Perubahan yang belum terkirim tetap dikirim saat pindah halaman.
- RAB berstatus Deal atau Tidak deal hanya bisa dilihat, tidak bisa diubah.
- **Bagikan** dan **Unduh PDF** memakai tautan publik `/q/<token>` dan `/api/public/quotes/<token>/pdf`.
- **Kirim via WhatsApp** membuka `wa.me` berisi tautan itu. Nomor pelanggan dipilih di WhatsApp, karena RAB belum menyimpan nomor HP.

## Proyek (K5–K7)

- **Qty aktual baris RAB hanya bisa dikurangi** (aturan server `rabAdjustments`). Kebutuhan lebih dicatat sebagai "Tambahan di luar RAB" (`extraLines`), lalu disimpan lewat tombol **Simpan item**.
- **Ubah info, item, upah teknisi, dan Tambah Proyek** khusus admin, sama seperti di server.
- **Mulai, selesai, dan jadwal** juga bisa dilakukan staf.
- **Angka pendapatan, modal, upah, dan laba** diambil dari server (`finance`), tidak dihitung ulang di tablet.

## Penjualan (K8–K10)

- **Daftar per bulan,** bisa digeser dengan tombol ‹ ›.
- **Angka KPI:**
  - "Sudah dibayar" = nilai penjualan yang lunas + DP penjualan yang belum lunas.
  - "Sisa tagihan" = nilai − DP dari penjualan yang belum lunas.
- **Catat penjualan:** satu proyek hanya bisa dicatat sekali, sesuai aturan server. Harga bawaan diambil dari nilai proyek. DP proyek dipotong otomatis oleh server.
- **PDF dan WhatsApp invoice** memakai tautan publik `/i/<token>` dan `/api/public/invoices/<token>/pdf`. Pilihan "Resmi" menambahkan `?tampilan=resmi`; pratinjau di layar selalu tampilan ringkas.
- **Item proyek berubah setelah penjualan dicatat:** detail penjualan menampilkan peringatan. Admin bisa memilih "Hitung ulang" atau "Pertahankan nilai invoice".

## Struktur

```
lib/
  core/        config, klien API (dio + cookie), format Rp/tanggal, tema & token Penpot
  widgets/     Panel, StatusBadge, PageHeader, Loading/Error/ComingSoon
  features/
    auth/      U1 · Masuk, sesi pengguna
    shell/     nav rail 88 px (7 menu, 3 menu untuk teknisi)
    dashboard/ U2 · Dashboard
    projects/  K5–K7 daftar + detail (Info · Item · Revenue)
    sales/     K8 daftar + detail · K9 catat pembayaran · K10 invoice
    rab/       K1 daftar · K2 tambah · T1 editor (simpan otomatis) · T2 mode presentasi
  app.dart     router (go_router) + pengalihan login & peran
```

Token warna dan radius di `core/theme/tokens.dart` sama persis dengan token set Penpot (`core`,
`theme/workshop`, `theme/professional`). Tema bisa diganti lewat menu avatar di nav rail.

## Status layar

| Layar | Status |
|---|---|
| U1 Masuk, U2 Dashboard, K1 Daftar RAB | ✅ |
| K2 Tambah RAB, T1 Editor RAB, T2 Mode presentasi | ✅ |
| K5–K7 Proyek: daftar, Info, Item, Revenue (+ upah teknisi), tab Invoice | ✅ (tab File masih arahkan ke web) |
| K8–K10 Penjualan: daftar bulanan, catat penjualan, catat pembayaran, invoice + tautan publik | ✅ |
| Kalender, Stok, Keuangan, Pengaturan, layar teknisi | Placeholder "Segera hadir" |
