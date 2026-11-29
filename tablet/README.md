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

> **Kunci debug ada di komputer yang membuild** (`~/.android/debug.keystore`). Android hanya mau memasang
> pembaruan yang ditandatangani dengan kunci yang sama. Build semua rilis dari komputer yang sama, atau salin
> `debug.keystore` ke komputer lain.

## Rilis versi baru (pembaruan otomatis)

Setelah login, aplikasi memeriksa `GET /api/app-releases/latest` saat dibuka dan saat kembali aktif (paling sering
tiap 30 menit). Cek versi dan unduh APK hanya dilayani untuk aplikasi tablet yang sudah login (cookie sesi + header
`x-ocn-app`), tidak bisa dari browser.
Kalau ada build yang lebih baru, muncul dialog **Versi baru tersedia**. Pengguna mengetuk **Perbarui sekarang**,
APK diunduh dan dicek (ukuran + SHA-256), lalu penginstal Android terbuka.

1. Naikkan `version` di `pubspec.yaml`. Angka setelah `+` (build) wajib lebih besar dari rilis sebelumnya,
   mis. `0.2.0+2` → `0.3.0+3`.
2. Build APK release (perintah di atas).
3. Di web, buka **Pengaturan → Aplikasi tablet**. Unggah `build/app/outputs/flutter-apk/app-release.apk`, isi
   catatan rilis, lalu centang **Wajib diperbarui** bila perlu. Versi dibaca otomatis dari APK.

Saat pertama kali memperbarui, Android meminta izin **Izinkan dari sumber ini** untuk aplikasi OCN. Dialog di
aplikasi punya tombol **Buka pengaturan** untuk itu. Versi 0.1.0 belum punya fitur ini, jadi 0.2.0 dipasang
manual sekali (file APK dari komputer build). Tablet baru juga dipasang manual dengan cara yang sama.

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
  core/        config, klien API (dio + cookie), format Rp/tanggal, tema & token Penpot,
               app_update (cek & pasang versi baru lewat channel `ocn/app`)
  widgets/     Panel, StatusBadge, PageHeader, StatTile, AppSelect (dropdown bergaya), Loading/Error/ComingSoon
  features/
    auth/      U1 · Masuk, sesi pengguna
    shell/     nav rail 88 px (9 menu, 3 untuk teknisi; tinggi item menyesuaikan layar, tanpa scroll), pita status bar, panel profil, dialog pembaruan
    dashboard/ U2 · Dashboard
    calendar/  U3–U4 · Kalender bulan + agenda hari (jadwal & tanggal proyek)
    projects/  K5–K7 daftar + detail (Info · File · Item · Invoice · Revenue)
    sales/     K8 daftar + detail · K9 catat pembayaran · K10 invoice (ringkas & resmi)
    rab/       K1 daftar · K2 tambah · T1 editor (simpan otomatis) · T2 mode presentasi
    packages/  Paket: daftar, editor isi (item picker yang sama dengan RAB), sync harga, bagikan /p/<token>
    stock/     S1–S8 · Stok gudang & perlengkapan (pakai/koreksi stok)
    catalog/   Katalog supplier (harga beli per brand, sync admin)
    finance/   F1–F4 · Laba rugi bulanan, laporan (rentang bebas: laba rugi, per proyek, pengeluaran,
               tren 12 bulan + grafik), pengeluaran, modal & kas
    settings/  U5–U12 · Akun & server, tampilan, aplikasi (versi & pembaruan), usaha & harga
    technician/ R1–R3 · Beranda, Proyek saya, Upah
  app.dart     router (go_router) + pengalihan login & peran
```

`android/.../MainActivity.kt` menyediakan channel `ocn/app`:

- versi terpasang
- izin "pasang aplikasi tak dikenal"
- pasang APK lewat `PackageInstaller`
- buka file proyek lewat `FileProvider`

Token warna dan radius di `core/theme/tokens.dart` sama persis dengan token set Penpot (`core`,
`theme/workshop`, `theme/professional`). Tema bisa diganti dari panel profil (avatar di nav rail) atau Pengaturan.

## Status layar

| Layar | Status |
|---|---|
| U1 Masuk, U2 Dashboard, K1 Daftar RAB | ✅ |
| K2 Tambah RAB, T1 Editor RAB, T2 Mode presentasi | ✅ |
| K5–K7 Proyek: daftar, Info, File, Item, Revenue (+ upah teknisi), tab Invoice | ✅ (unggah file masih lewat web) |
| K8–K10 Penjualan: daftar bulanan, catat penjualan, catat pembayaran, invoice ringkas & resmi + tautan publik | ✅ |
| Paket: daftar, buat, ubah isi & qty, sync harga, bagikan, hapus | ✅ |
| Kalender: grid bulan, agenda, tambah/ubah/hapus jadwal | ✅ |
| Stok: gudang & perlengkapan, filter menipis/habis, pakai/koreksi stok | ✅ (tambah barang & pembelian lewat web) |
| Katalog supplier: brand, cari, salin nama, sync (admin) | ✅ |
| Keuangan: laba rugi, laporan (per proyek, pengeluaran, tren 12 bulan), pengeluaran (+ catat), modal & kas | ✅ |
| Pengaturan: akun & server, tema, versi & pembaruan, usaha & harga (admin) | ✅ (teks surat resmi lewat web) |
| Teknisi: beranda, proyek saya, upah | ✅ |
