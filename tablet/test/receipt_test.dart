import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocn_tablet/features/projects/project_tabs.dart';
import 'package:ocn_tablet/features/receipts/receipt_data.dart';
import 'package:ocn_tablet/features/sales/sales_data.dart';

import 'helpers.dart';
import 'project_test.dart' show admin, openProject9, openProjects, staff;

/// Gulir tab Info sampai [key] terlihat.
Future<void> showInInfo(WidgetTester tester, Key key) async {
  await tester.scrollUntilVisible(
    find.byKey(key),
    200,
    scrollable: find.descendant(of: find.byType(ProjectInfoTab), matching: find.byType(Scrollable)).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  group('model kwitansi', () {
    test('DP dari JSON server: kwitansi opsional', () {
      final dp = DownPayment.fromJson(const {
        'id': 41,
        'date': '2026-11-20',
        'amount': 6000000,
        'method': 'cash',
        'receipt': {'id': 51, 'number': 'KWT/2611/0001'},
      });
      expect(dp.id, 41);
      expect(dp.method, PayMethod.cash);
      expect(dp.receipt!.number, 'KWT/2611/0001');
      expect(DownPayment.fromJson(const {'id': 42, 'date': '2026-11-25', 'amount': 1, 'receipt': null}).receipt, isNull);
      expect(ReceiptRef.fromJson(const {'id': 0, 'number': 'x'}), isNull);
    });

    test('body simpan DP: cocokkan per id, DP baru tanpa id', () {
      final body = downPaymentsBody([
        DownPayment(id: 41, date: DateTime(2026, 11, 20), amount: 6000000, method: PayMethod.transfer),
        DownPayment(date: DateTime(2026, 12, 1), amount: 2500000, method: PayMethod.cash, notes: 'tunai'),
      ]);
      expect(body['matchById'], isTrue);
      expect(body['downPayments'], [
        {'id': 41, 'date': '2026-11-20', 'amount': 6000000, 'method': 'transfer', 'notes': ''},
        {'date': '2026-12-01', 'amount': 2500000, 'method': 'cash', 'notes': 'tunai'},
      ]);
    });
  });

  testWidgets('Info: daftar DP dengan nomor kwitansi, bagikan via WhatsApp', (tester) async {
    final opened = <Uri>[];
    final receipts = FakeReceiptRepository(FakeProjectRepository());
    await pumpApp(tester, user: admin, receipts: receipts, opened: opened);
    await openProject9(tester);
    await showInInfo(tester, const Key('dp-row-1'));

    expect(find.text('Rp 6.000.000'), findsOneWidget);
    expect(find.text('20 Nov 2026 · Transfer · BCA'), findsOneWidget);
    expect(find.text('KWT/2611/0001'), findsOneWidget);
    expect(find.byKey(const Key('dp-issue-1')), findsOneWidget); // DP lama belum punya kwitansi

    await tester.tap(find.byKey(const Key('dp-receipt-0')));
    await tester.pumpAndSettle();
    expect(receipts.actions, ['share:51']);
    expect(find.text('Bagikan kwitansi'), findsOneWidget);
    expect(find.text('http://10.0.2.2:3000/k/kw51'), findsOneWidget);

    await tester.tap(find.byKey(const Key('share-wa')));
    await tester.pumpAndSettle();
    final wa = Uri.decodeComponent(opened.single.toString());
    expect(wa, contains('berikut kwitansi "KWT/2611/0001"'));
    expect(wa, contains('/k/kw51'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Catat DP: simpan tanpa menggeser DP lama, lalu tawarkan kirim kwitansi', (tester) async {
    final receipts = FakeReceiptRepository(FakeProjectRepository());
    await pumpApp(tester, user: admin, receipts: receipts);
    await openProject9(tester);
    await showInInfo(tester, const Key('dp-add'));

    await tester.tap(find.byKey(const Key('dp-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dp-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dp-error')), findsOneWidget);
    expect(receipts.saved, isEmpty);

    await tester.enterText(find.byKey(const Key('dp-amount')), '2500000');
    await tester.tap(find.byKey(const Key('dp-method-cash')));
    await tester.enterText(find.byKey(const Key('dp-notes')), 'tunai di lokasi');
    await tester.tap(find.byKey(const Key('dp-save')));
    await tester.pumpAndSettle();

    final sent = (receipts.saved.single['downPayments'] as List).cast<Map<String, dynamic>>();
    expect(sent.map((d) => d['id']), [41, 42, null]);
    expect(sent.last, containsPair('amount', 2500000));
    expect(sent.last, containsPair('method', 'cash'));
    // Kwitansi DP baru langsung siap dibagikan.
    expect(receipts.actions, ['share:160']);
    expect(find.text('Bagikan kwitansi'), findsOneWidget);
    await tester.tap(find.text('Salin'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    await showInInfo(tester, const Key('dp-row-2'));
    expect(find.text('KWT/2612/0001'), findsOneWidget);
    expect(find.text('Rp 12.500.000'), findsOneWidget); // total DP di ringkasan
    expect(tester.takeException(), isNull);
  });

  testWidgets('Hapus DP: konfirmasi menyebut kwitansi yang dibatalkan', (tester) async {
    final receipts = FakeReceiptRepository(FakeProjectRepository());
    await pumpApp(tester, user: admin, receipts: receipts);
    await openProject9(tester);
    await showInInfo(tester, const Key('dp-row-1'));

    await tester.tap(find.byKey(const Key('dp-delete-0')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Kwitansi KWT/2611/0001 akan dibatalkan.'), findsOneWidget);
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();

    final sent = (receipts.saved.single['downPayments'] as List).cast<Map<String, dynamic>>();
    expect(sent.map((d) => d['id']), [42]);
    expect(find.text('KWT/2611/0001'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DP lama: terbitkan kwitansi lalu bagikan', (tester) async {
    final receipts = FakeReceiptRepository(FakeProjectRepository());
    await pumpApp(tester, user: admin, receipts: receipts);
    await openProject9(tester);
    await showInInfo(tester, const Key('dp-issue-1'));

    await tester.tap(find.byKey(const Key('dp-issue-1')));
    await tester.pumpAndSettle();
    expect(receipts.actions, ['issue:42', 'share:99']);
    expect(find.text('Bagikan kwitansi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('staf hanya bisa membagikan, tidak mengubah DP', (tester) async {
    await pumpApp(tester, user: staff);
    await openProject9(tester);
    await showInInfo(tester, const Key('dp-row-1'));

    expect(find.byKey(const Key('dp-receipt-0')), findsOneWidget);
    expect(find.byKey(const Key('dp-add')), findsNothing);
    expect(find.byKey(const Key('dp-delete-0')), findsNothing);
    expect(find.byKey(const Key('dp-issue-1')), findsNothing);
  });

  testWidgets('proyek tanpa DP menampilkan keterangan', (tester) async {
    await pumpApp(tester, user: admin);
    await openProjects(tester);
    await tester.tap(find.byKey(const Key('project-filter-all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('project-row-5')));
    await tester.pumpAndSettle();
    await showInInfo(tester, const Key('dp-section'));
    expect(find.text('Belum ada DP. Kwitansi terbit otomatis saat DP dicatat.'), findsOneWidget);
  });

  testWidgets('Invoice lunas: tombol kwitansi pelunasan', (tester) async {
    final receipts = FakeReceiptRepository(FakeProjectRepository());
    await pumpApp(tester, user: admin, receipts: receipts);
    await tester.tap(find.byKey(const Key('nav-/sales')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sale-row-13')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sale-invoice')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('invoice-receipt')));
    await tester.pumpAndSettle();
    expect(receipts.actions, ['share:83']);
    expect(find.text('Bagikan kwitansi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
