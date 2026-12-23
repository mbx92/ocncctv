import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocn_tablet/core/format.dart';
import 'package:ocn_tablet/features/auth/auth.dart';
import 'package:ocn_tablet/features/sales/sales_data.dart';

import 'helpers.dart';

const admin = AppUser(id: 1, username: 'wayan', role: 'admin');
const staff = AppUser(id: 2, username: 'dewi', role: 'staff');

Future<void> openSales(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('nav-/sales')));
  await tester.pumpAndSettle();
}

Future<void> openSale(WidgetTester tester, int id) async {
  await openSales(tester);
  await tester.tap(find.byKey(ValueKey('sale-row-$id')));
  await tester.pumpAndSettle();
}

String kpi(WidgetTester tester, int i) => tester.widget<Text>(find.byKey(Key('sale-kpi-$i'))).data!;

void main() {
  group('unit', () {
    test('terbilang', () {
      expect(terbilang(16426200), 'enam belas juta empat ratus dua puluh enam ribu dua ratus rupiah');
      expect(terbilang(1000), 'seribu rupiah');
      expect(terbilang(1001000), 'satu juta seribu rupiah');
      expect(terbilang(111), 'seratus sebelas rupiah');
      expect(terbilang(2500000000), 'dua miliar lima ratus juta rupiah');
      expect(terbilang(0), 'nol rupiah');
    });

    test('penjualan & ringkasan bulan', () {
      final rows = [
        Sale.fromJson(
          saleJson(id: 1, date: '2026-11-28', productId: 1, name: 'a', customer: 'x', gross: 1000000, dp: 300000),
        ),
        Sale.fromJson(
          saleJson(
            id: 2,
            date: '2026-11-20',
            productId: 2,
            name: 'b',
            customer: 'y',
            gross: 500000,
            discount: 50000,
            paid: true,
          ),
        ),
      ];
      expect(rows[0].remaining, 700000);
      expect(rows[0].received, 300000);
      expect(rows[1].remaining, 0);
      expect(rows[1].received, 450000);
      final t = SalesTotals.of(rows);
      expect((t.gross, t.net, t.received, t.outstanding), (1500000, 1450000, 750000, 700000));
      expect((t.unpaid, t.margin), (1, 1450000));
      expect(rows[0].matches('INV-2611-001'), isTrue);
      expect(monthRange(DateTime(2026, 2)).end, DateTime(2026, 2, 28));
    });
  });

  testWidgets('K8: ringkasan, filter, cari, ganti bulan', (tester) async {
    final repo = FakeSaleRepository();
    await pumpApp(tester, user: admin, sales: repo);
    await openSales(tester);

    expect(find.text('3 penjualan'), findsOneWidget);
    expect(kpi(tester, 0), 'Rp 63.126.200');
    expect(kpi(tester, 2), 'Rp 41.800.000');
    expect(kpi(tester, 3), 'Rp 21.326.200');
    expect(inside(const ValueKey('sale-row-13'), 'Lunas'), findsOneWidget);
    // Layar lebar langsung membuka penjualan terbaru.
    expect(tester.widget<Text>(find.byKey(const Key('sale-title'))).data, 'Hotel Tunjungan — Lobby & Parkir');

    await tester.tap(find.byKey(const Key('sale-filter-unpaid')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sale-row-13')), findsNothing);
    expect(find.byKey(const ValueKey('sale-row-9')), findsOneWidget);
    await tester.tap(find.byKey(const Key('sale-filter-all')));
    await tester.enterText(find.byKey(const Key('sale-search')), 'INV-2611-013');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sale-row-13')), findsOneWidget);
    expect(find.byKey(const ValueKey('sale-row-14')), findsNothing);

    final before = repo.ranges.last.start;
    await tester.tap(find.byKey(const Key('sale-month-prev')));
    await tester.pumpAndSettle();
    expect(repo.ranges.last.start, DateTime(before.year, before.month - 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('detail: ringkasan barang/jasa, DP, sisa tagihan', (tester) async {
    await pumpApp(tester, user: admin);
    await openSale(tester, 14);
    expect(find.text('Hotel Tunjungan, INV-2611-014, 28 Nov 2026, jatuh tempo 12 Des'), findsOneWidget);
    expect(find.text('Rp 22.226.200'), findsOneWidget);
    expect(find.text('Rp 4.200.000'), findsOneWidget);
    expect(inside(const Key('sale-due'), 'Rp 10.000.000'), findsOneWidget);
    expect(find.text('Rp 17.480.000'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('sale-remaining'))).data, 'Rp 16.426.200');
    expect(find.byKey(const Key('sale-outofsync')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('K9: catat pembayaran lunas tunai', (tester) async {
    final repo = FakeSaleRepository();
    await pumpApp(tester, user: admin, sales: repo);
    await openSale(tester, 14);
    await tester.tap(find.byKey(const Key('sale-pay')));
    await tester.pumpAndSettle();

    expect(tester.widget<Text>(find.byKey(const Key('pay-due'))).data, 'Rp 16.426.200');
    await tester.tap(find.byKey(const Key('pay-method-cash')));
    await tester.enterText(find.byKey(const Key('pay-notes')), 'Tunai di lokasi');
    await tester.pump();
    await tester.tap(find.byKey(const Key('pay-save')));
    await tester.pumpAndSettle();

    expect(repo.payments.single, allOf(containsPair('paid', true), containsPair('method', PayMethod.cash)));
    expect(find.text('Pembayaran disimpan'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('sale-remaining'))).data, 'Rp 0');
    expect(kpi(tester, 3), 'Rp 4.900.000');
    expect(tester.takeException(), isNull);
  });

  testWidgets('diskon di K9 mengurangi sisa tagihan', (tester) async {
    await pumpApp(tester, user: admin);
    await openSale(tester, 14);
    await tester.tap(find.byKey(const Key('sale-pay')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pay-status-unpaid')));
    await tester.pump();
    expect(find.byKey(const Key('pay-method-cash')), findsNothing);
    await tester.enterText(find.byKey(const Key('pay-discount')), '426200');
    await tester.pump();
    expect(tester.widget<Text>(find.byKey(const Key('pay-due'))).data, 'Rp 16.000.000');
  });

  testWidgets('tandai belum bayar & hapus (admin)', (tester) async {
    final repo = FakeSaleRepository();
    await pumpApp(tester, user: admin, sales: repo);
    await openSale(tester, 13);
    await tester.tap(find.byKey(const Key('sale-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('menu-unpaid')));
    await tester.pumpAndSettle();
    expect(repo.payments.single['paid'], isFalse);
    expect(tester.widget<Text>(find.byKey(const Key('sale-remaining'))).data, 'Rp 14.800.000');

    await tester.tap(find.byKey(const Key('sale-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('menu-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-ok')));
    await tester.pumpAndSettle();
    expect(repo.actions, ['delete:13']);
    expect(find.byKey(const ValueKey('sale-row-13')), findsNothing);
  });

  testWidgets('staf tidak melihat hapus & hitung ulang', (tester) async {
    await pumpApp(tester, user: staff);
    await openSale(tester, 9);
    expect(find.byKey(const Key('sale-outofsync')), findsOneWidget);
    expect(find.byKey(const Key('sale-resync')), findsNothing);
    await tester.tap(find.byKey(const Key('sale-menu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('menu-delete')), findsNothing);
  });

  testWidgets('nilai berubah dari proyek: admin bisa hitung ulang', (tester) async {
    final repo = FakeSaleRepository();
    await pumpApp(tester, user: admin, sales: repo);
    await openSale(tester, 9);
    expect(find.textContaining('Nilai tercatat Rp 20.000.000'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sale-resync')));
    await tester.pumpAndSettle();
    expect(repo.actions, ['resync:9']);
  });

  testWidgets('Catat Penjualan dari proyek yang belum dijual', (tester) async {
    final repo = FakeSaleRepository();
    await pumpApp(tester, user: admin, sales: repo);
    await openSales(tester);
    await tester.tap(find.byKey(const Key('sale-add')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byKey(const Key('sale-project')), matching: find.text('Kantor Notaris Wulan')),
      findsOneWidget,
    );
    expect(find.text('11.480.000'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sale-save')));
    await tester.pumpAndSettle();
    expect(repo.actions, ['create:5:11480000']);
    expect(find.byKey(const Key('sale-title')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('sale-title'))).data, 'Kantor Notaris Wulan');
  });

  testWidgets('K10: invoice, terbilang, PDF ringkas/resmi, kembali', (tester) async {
    final opened = <Uri>[];
    await pumpApp(tester, user: admin, opened: opened);
    await openSale(tester, 14);
    await tester.tap(find.byKey(const Key('sale-invoice')));
    await tester.pumpAndSettle();

    // Ringkas: judul Invoice, sisa tagihan, label belum lunas.
    expect(find.byKey(const Key('invoice-paper')), findsOneWidget);
    expect(find.text('Invoice'), findsOneWidget);
    expect(find.text('Kamera IP 4MP ColorVu'), findsOneWidget);
    expect(find.text('Sisa tagihan'), findsOneWidget);
    expect(find.text('Belum lunas'), findsOneWidget);
    expect(find.text('Uang muka (DP)'), findsOneWidget);
    expect(find.byKey(const Key('doc-stamp')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const Key('invoice-terbilang'))).data,
      'Terbilang: Enam belas juta empat ratus dua puluh enam ribu dua ratus rupiah',
    );

    await tester.tap(find.byKey(const Key('invoice-pdf')));
    await tester.pumpAndSettle();
    expect(opened.last.toString(), 'http://10.0.2.2:3000/api/public/invoices/inv14/pdf');
    expect(find.text('http://10.0.2.2:3000/i/inv14'), findsOneWidget); // kartu tautan publik
    await tapVisible(tester, find.byKey(const Key('invoice-style-resmi')));
    await tester.pumpAndSettle();
    // Pratinjau resmi = lembar surat seperti web (InvoiceOfficialSheet).
    expect(find.byKey(const Key('invoice-official-paper')), findsOneWidget);
    expect(find.byKey(const Key('invoice-paper')), findsNothing);
    expect(find.byKey(const Key('invoice-official-title')), findsOneWidget);
    expect(find.text('Kepada Yth.'), findsOneWidget);
    expect(find.text('Hotel Tunjungan'), findsWidgets);
    expect(
      find.text('Bersama ini kami sampaikan tagihan untuk Hotel Tunjungan — Lobby & Parkir sebagai berikut:'),
      findsOneWidget,
    );
    expect(find.text('Uraian'), findsOneWidget);
    expect(find.text('Transfer ke BCA 123-456-789 a.n. OCN'), findsOneWidget);
    expect(find.text('Wayan Sudarma'), findsOneWidget);
    expect(find.text('(tanda tangan / stempel)'), findsOneWidget);
    expect(find.text('Sisa tagihan'), findsOneWidget);
    await tester.tap(find.byKey(const Key('invoice-pdf')));
    await tester.pumpAndSettle();
    expect(opened.last.queryParameters['tampilan'], 'resmi');

    await tester.tap(find.byKey(const Key('header-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sale-title')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('K10: invoice lunas — label lunas di ringkas, cap di resmi, tanpa overflow', (tester) async {
    await pumpApp(tester, user: admin);
    await openSale(tester, 13);
    await tester.tap(find.byKey(const Key('sale-invoice')));
    await tester.pumpAndSettle();

    expect(find.text('Total dibayar'), findsOneWidget);
    expect(find.textContaining('Tanggal lunas'), findsOneWidget);
    expect(inside(const Key('doc-badge'), 'Lunas'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('invoice-style-resmi')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('invoice-official-paper')), findsOneWidget);
    expect(find.text('Total dibayar'), findsOneWidget);
    expect(find.textContaining('Telah dibayar lunas.'), findsOneWidget);
    expect(find.byKey(const Key('doc-stamp')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bagikan invoice lewat WhatsApp', (tester) async {
    final opened = <Uri>[];
    await pumpApp(tester, user: admin, opened: opened);
    await openSale(tester, 14);
    await tester.tap(find.byKey(const Key('sale-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sale-share')));
    await tester.pumpAndSettle();
    expect(find.text('Bagikan invoice'), findsOneWidget);
    await tester.tap(find.byKey(const Key('share-wa')));
    await tester.pumpAndSettle();
    expect(opened.single.queryParameters['text'], contains('invoice "INV-2611-014"'));
  });

  testWidgets('tab Invoice di proyek: buka invoice / catat penjualan', (tester) async {
    await pumpApp(tester, user: admin);
    await tester.tap(find.byKey(const Key('nav-/projects')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('project-row-9')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('project-tab-invoice')));
    await tester.pumpAndSettle();
    expect(find.text('INV-2611-014'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('project-sale-invoice')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('invoice-paper')), findsOneWidget);
    await tester.tap(find.byKey(const Key('header-back')));
    await tester.pumpAndSettle();

    await tapVisible(tester, find.byKey(const Key('project-filter-waiting')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('project-row-5')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('project-tab-invoice')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('project-sale-create')), findsOneWidget);
  });

  testWidgets('potret 800×1280: daftar lalu detail dengan tombol kembali', (tester) async {
    await pumpApp(tester, user: admin);
    tester.view.physicalSize = const Size(800, 1280);
    await tester.pumpAndSettle();
    await openSale(tester, 14);
    expect(find.byKey(const Key('sale-kpi-0')), findsNothing);
    await tester.tap(find.byKey(const Key('sale-pay')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('header-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sale-kpi-0')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
