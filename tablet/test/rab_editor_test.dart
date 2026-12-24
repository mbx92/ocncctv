import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocn_tablet/features/auth/auth.dart';
import 'package:ocn_tablet/features/rab/rab_data.dart' show JobType;
import 'package:ocn_tablet/features/rab/rab_editor_controller.dart';
import 'package:ocn_tablet/widgets/common.dart' show SegmentedTabs;

import 'helpers.dart';

const admin = AppUser(id: 1, username: 'wayan', role: 'admin');

Future<void> openEditor(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('nav-/rab')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('rab-1')));
  await tester.pumpAndSettle();
}

/// Jumlah di baris ke-[i].
Finder qty(int i, String text) => inside(Key('line-$i'), text);

/// Lewati jeda autosave + request simpan palsu.
Future<void> settleSave(WidgetTester tester) async {
  await tester.pump(RabEditor.autosaveDelay + const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => RabEditor.autosaveDelay = const Duration(milliseconds: 900));

  testWidgets('buka RAB dari daftar: header, baris, total & margin', (tester) async {
    await pumpApp(tester, user: admin);
    await openEditor(tester);

    expect(find.text('Lobby & Parkir'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('rab-subtitle'))).data, contains('Hotel Tunjungan'));
    expect(find.text('Tersimpan'), findsOneWidget);
    expect(find.text('3 baris'), findsOneWidget); // 2 item dan perlengkapan
    expect(qty(0, '12 unit'), findsOneWidget);
    expect(inside(const Key('line-0'), 'Rp 1.050.000 per unit'), findsOneWidget);
    expect(inside(const Key('line-0'), 'Rp 12.600.000'), findsOneWidget);
    expect(inside(const Key('line-lot'), 'Rp 50.000'), findsOneWidget);
    expect(find.text('Rp 16.550.000'), findsOneWidget);
    expect(find.byKey(const Key('pick-search')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tambah kabel dari katalog, stepper per roll, lalu tersimpan otomatis', (tester) async {
    final rab = FakeRabRepository();
    await pumpApp(tester, user: admin, rab: rab);
    await openEditor(tester);

    expect(find.textContaining('Ketik minimal 2 huruf'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('pick-search')), 'kabel');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.textContaining('1 roll 305 m'), findsOneWidget);
    expect(find.text('Rp 15.000 per meter'), findsOneWidget);
    await tester.tap(find.byKey(const Key('add-cat-201')));
    await tester.pump();
    expect(find.text('Menyimpan'), findsOneWidget);
    expect(qty(2, '305 meter'), findsOneWidget);

    await tester.tap(find.byKey(const Key('plus-cat-201')));
    await tester.pump();
    expect(qty(2, '610 meter'), findsOneWidget);
    expect(find.text('Rp 9.150.000'), findsOneWidget);

    await settleSave(tester);
    expect(find.text('Tersimpan'), findsOneWidget);
    expect(rab.saved, hasLength(1));
    expect(
      rab.saved.single.lines.last.toJson(),
      allOf(containsPair('catalogItemId', 201), containsPair('quantity', 610)),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('kamera yang sudah ada di RAB tampil dengan stepper, bukan tombol Tambah', (tester) async {
    await pumpApp(tester, user: admin);
    await openEditor(tester);
    await tester.enterText(find.byKey(const Key('pick-search')), 'kamera');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add-cat-101')), findsNothing);
    expect(find.byKey(const Key('plus-cat-101')), findsOneWidget);
    await tester.tap(find.byKey(const Key('minus-cat-101')));
    await tester.pump();
    expect(qty(0, '11 unit'), findsOneWidget);
    await settleSave(tester);
  });

  testWidgets('jasa dari master, jasa ketik sendiri, stok gudang', (tester) async {
    final rab = FakeRabRepository();
    await pumpApp(tester, user: admin, rab: rab);
    await openEditor(tester);

    await tester.tap(find.byKey(const Key('pick-src-service')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-svc-7')));
    await tester.pump();
    expect(qty(2, '1 titik'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pick-custom-service')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('line-save')));
    await tester.pump();
    expect(find.text('Nama jasa wajib diisi.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('line-name')), 'Setting aplikasi HP');
    await tester.enterText(find.byKey(const Key('line-qty')), '3');
    await tester.enterText(find.byKey(const Key('line-price')), '150000');
    await tester.pump();
    expect(find.text('Rp 450.000'), findsWidgets);
    await tester.tap(find.byKey(const Key('line-save')));
    await tester.pumpAndSettle();
    expect(inside(const Key('line-3'), 'Setting aplikasi HP'), findsOneWidget);
    expect(qty(3, '3 titik'), findsOneWidget);
    expect(inside(const Key('line-3'), 'Rp 150.000 per titik'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pick-src-stock')));
    await tester.pumpAndSettle();
    expect(find.text('Stok 3 pcs'), findsOneWidget);
    await tester.tap(find.byKey(const Key('add-stock-5')));
    await tester.pumpAndSettle();
    expect(find.text('6 baris'), findsOneWidget);

    await settleSave(tester);
    expect(rab.saved.last.lines.map((l) => l.lineType.name), ['catalog', 'catalog', 'service', 'service', 'product']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ubah qty & harga baris, hapus baris, ganti harga lot', (tester) async {
    await pumpApp(tester, user: admin);
    await openEditor(tester);

    await tester.tap(find.byKey(const Key('line-0')));
    await tester.pumpAndSettle();
    expect(find.text('Modal per unit'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('line-qty')), '10');
    await tester.enterText(find.byKey(const Key('line-price')), '1100000');
    expect(find.text('1.100.000'), findsOneWidget); // titik ribuan saat mengetik
    await tester.tap(find.byKey(const Key('line-save')));
    await tester.pumpAndSettle();
    expect(qty(0, '10 unit'), findsOneWidget);

    await tester.tap(find.byKey(const Key('line-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('line-delete')));
    await tester.pumpAndSettle();
    expect(find.text('NVR 16 Channel PoE'), findsNothing);

    await tester.tap(find.byKey(const Key('line-lot')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lot-100000')));
    await tester.tap(find.byKey(const Key('lot-save')));
    await tester.pumpAndSettle();
    expect(inside(const Key('line-lot'), 'Rp 100.000'), findsOneWidget);
    // 10 × 1.100.000 + 100.000
    expect(find.byKey(const Key('rab-total')), findsOneWidget);
    expect(find.text('Rp 11.100.000'), findsOneWidget);
    await settleSave(tester);
  });

  testWidgets('Deal mengunci RAB: panel katalog hilang, muncul info proyek', (tester) async {
    final rab = FakeRabRepository();
    await pumpApp(tester, user: admin, rab: rab);
    await openEditor(tester);

    await tester.tap(find.byKey(const Key('rab-deal')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Akan dibuat proyek baru'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-ok')));
    await tester.pumpAndSettle();

    expect(rab.actions, ['deal']);
    expect(find.byKey(const Key('rab-locked')), findsOneWidget);
    expect(find.text('Buka proyek'), findsOneWidget);
    expect(find.byKey(const Key('pick-search')), findsNothing);
    expect(find.byKey(const Key('rab-menu')), findsNothing);
    expect(find.byKey(const Key('line-minus-0')), findsNothing);
  });

  testWidgets('Bagikan: tautan publik, salin, kirim via WhatsApp', (tester) async {
    final opened = <Uri>[];
    await pumpApp(tester, user: admin, opened: opened);
    await openEditor(tester);

    await tester.tap(find.byKey(const Key('rab-share')));
    await tester.pumpAndSettle();
    expect(find.text('http://10.0.2.2:3000/q/tok123'), findsOneWidget);
    expect(find.textContaining('Berlaku sampai 8 Des 2026'), findsOneWidget);
    await tester.tap(find.byKey(const Key('share-wa')));
    await tester.pumpAndSettle();
    expect(opened.single.host, 'wa.me');
    expect(opened.single.queryParameters['text'], contains('Hotel Tunjungan'));
  });

  testWidgets('Presentasikan: layar pelanggan tanpa modal/margin, unduh PDF, keluar', (tester) async {
    final opened = <Uri>[];
    await pumpApp(tester, user: admin, opened: opened);
    await openEditor(tester);

    await tester.tap(find.byKey(const Key('rab-present')));
    await tester.pumpAndSettle();
    expect(find.text('Penawaran OCN Networks untuk Hotel Tunjungan'), findsOneWidget);
    expect(find.text('Lobby & Parkir'), findsOneWidget);
    expect(find.text('13 unit'), findsOneWidget);
    expect(find.text('Kamera IP 4MP ColorVu'), findsOneWidget);
    expect(find.text('Rp 16.550.000'), findsOneWidget);
    expect(find.textContaining('Modal'), findsNothing);
    expect(find.textContaining('Margin'), findsNothing);
    expect(find.byKey(const Key('nav-/rab')), findsNothing); // tanpa nav rail

    await tester.tap(find.byKey(const Key('present-pdf')));
    await tester.pumpAndSettle();
    expect(opened.single.toString(), 'http://10.0.2.2:3000/api/public/quotes/tok123/pdf');

    await tester.tap(find.byKey(const Key('present-exit')));
    await tester.pumpAndSettle();
    expect(find.text('Lobby & Parkir'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tambah RAB dari daftar langsung membuka editor kosong', (tester) async {
    final rab = FakeRabRepository();
    await pumpApp(tester, user: admin, rab: rab);
    await tester.tap(find.byKey(const Key('nav-/rab')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('rab-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rab-form-submit')));
    await tester.pump();
    expect(find.text('Nama pelanggan dan judul pekerjaan wajib diisi.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('rab-form-customer')), 'Ruko Darmo Permai');
    await tester.enterText(find.byKey(const Key('rab-form-title')), 'CCTV 2 lantai');
    // Tipe pekerjaan: dua pilihan sejajar dalam satu baris (tidak menumpuk), setinggi tombol tanggal.
    final install = tester.getRect(find.byKey(const Key('rab-form-job-install')));
    final maint = tester.getRect(find.byKey(const Key('rab-form-job-maintenance')));
    expect(maint.top, install.top);
    expect(maint.left, greaterThanOrEqualTo(install.right));
    expect(
      tester.getSize(find.byType(SegmentedTabs<JobType>)).height,
      tester.getSize(find.byKey(const Key('rab-form-date'))).height,
    );
    await tester.tap(find.byKey(const Key('rab-form-job-maintenance')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('rab-form-submit')));
    await tester.pumpAndSettle();

    expect(rab.created, 1);
    expect(rab.createdJobType, JobType.maintenance);
    expect(find.text('CCTV 2 lantai'), findsOneWidget);
    expect(find.textContaining('Belum ada baris'), findsOneWidget);
  });

  testWidgets('potret 800×1280: editor pakai tab Isi RAB / Tambah item tanpa overflow', (tester) async {
    await pumpApp(tester, user: admin);
    tester.view.physicalSize = const Size(800, 1280);
    await tester.pumpAndSettle();
    await openEditor(tester);

    expect(find.byKey(const Key('pick-search')), findsNothing);
    expect(find.text('Rp 16.550.000'), findsOneWidget);
    await tester.tap(find.byKey(const Key('rab-add-items')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pick-search')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
