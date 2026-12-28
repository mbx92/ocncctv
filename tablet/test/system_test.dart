import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocn_tablet/core/api/api_client.dart';
import 'package:ocn_tablet/core/format.dart';
import 'package:ocn_tablet/core/json.dart';
import 'package:ocn_tablet/features/access/access_data.dart' show waNumber, whatsappUri;
import 'package:ocn_tablet/features/system/system_data.dart';

import 'fake_api.dart';
import 'helpers.dart';

String _day(int offset) => toYmd(addDays(today(), offset));

Json _role(int id, String name, int rate, {bool active = true}) => {
  'id': id,
  'name': name,
  'dayRate': rate,
  'dayCost': rate ~/ 2,
  'active': active,
};

Json _line(int id, String name, num days, int rate) => {
  'roleId': id,
  'roleName': name,
  'days': days,
  'dayRate': rate,
  'dayCost': rate ~/ 2,
};

Json _quote({String status = 'draft'}) => {
  'id': 11,
  'projectId': 3,
  'number': 'PNW-001',
  'version': 2,
  'status': status,
  'recurringCycle': 'monthly',
  'discount': 0,
  'modules': [
    {
      'name': 'Booking',
      'description': '',
      'roles': [_line(1, 'Developer', 8, 900000), _line(2, 'Desainer', 2, 800000)],
    },
  ],
  'fixedItems': [
    {'name': 'Domain', 'amount': 1200000},
  ],
  'recurringItems': [
    {'name': 'Hosting', 'amount': 400000, 'costAmount': 150000},
  ],
  'terms': [
    {'label': 'DP', 'trigger': 'Tanda tangan kontrak', 'percent': 40},
    {'label': 'Pelunasan', 'trigger': 'Selesai UAT', 'percent': 60},
  ],
  'versions': [
    {'id': 10, 'version': 1, 'status': 'rejected'},
    {'id': 11, 'version': 2, 'status': status},
  ],
  'project': {'name': 'Booking kos', 'customerName': 'Kost Melati'},
};

Json _project() => {
  'id': 3,
  'name': 'Sistem kasir',
  'customerName': 'Toko Mentari',
  'customerContact': 'Bu Ratna, 0812 3456 7890',
  'stage': 'development',
  'businessModel': 'sale',
  'quotes': const <Object>[],
  'execution': {
    'contractCreated': true,
    'contractValue': 10000000,
    'paid': 3000000,
    'remaining': 7000000,
    'expenseTotal': 0,
    'grossProfit': 10000000,
    'payments': [
      {
        'id': 21,
        'label': 'DP',
        'percent': 30,
        'amount': 3000000,
        'status': 'paid',
        'paidAt': _day(-20),
        'invoiceNumber': 'INVS-1',
        'receiptNumber': 'KWT-1',
      },
      {
        'id': 22,
        'label': 'Demo',
        'percent': 40,
        'amount': 4000000,
        'status': 'invoiced',
        'dueDate': _day(-4),
        'invoiceNumber': 'INVS-2',
      },
      {'id': 23, 'label': 'Pelunasan', 'percent': 30, 'amount': 3000000, 'status': 'planned'},
    ],
  },
};

FakeApi _api({Json? project, Json? quote, Map<String, Object?> more = const {}}) => FakeApi({
  '/api/system-projects': [
    {
      'id': 3,
      'name': 'Sistem kasir',
      'customerName': 'Toko Mentari',
      'stage': 'development',
      'contract': {'value': 10000000},
    },
    {'id': 4, 'name': 'Menu QR', 'customerName': 'Kafe Senja', 'stage': 'prospect', 'estimatedValue': 5000000},
  ],
  '/api/subscriptions': const <Object>[],
  '/api/system-projects/3': project ?? _project(),
  '/api/system-quotes/11': quote ?? _quote(),
  '/api/system-roles': [
    _role(1, 'Developer', 1000000),
    _role(2, 'Desainer', 800000),
    _role(3, 'Penguji', 600000),
    _role(4, 'Lama', 500000, active: false),
  ],
  '/api/system-module-templates': [
    {
      'id': 31,
      'name': 'Laporan',
      'category': 'Umum',
      'description': 'Harian',
      'days': 3,
      'price': 3000000,
      'roles': [
        {'roleId': 1, 'roleName': 'Developer', 'days': 3, 'roleActive': true},
      ],
    },
    {'id': 32, 'name': 'Antrean', 'category': '', 'days': 1, 'price': 600000, 'roles': const <Object>[]},
  ],
  ...more,
});

void main() {
  test('nomor WhatsApp diambil dari kontak bebas', () {
    expect(waNumber('Bu Ratna, 0812 3456 7890'), '6281234567890');
    expect(waNumber('+62 812-3456-7890'), '6281234567890');
    expect(waNumber('Bu Ratna'), isNull);
    expect(whatsappUri('Bu Ratna', 'a').toString(), 'https://wa.me/?text=a');
  });

  test('hitungan penawaran sama dengan versi web', () {
    final t = QuoteTotals({..._quote(), 'discount': 1000000}, rounding: 0);
    expect(t.modulesTotal, 8800000);
    expect(t.totalDays, 10);
    expect(t.total, 9000000);
    expect(t.recurringTotal, 400000);
    expect(t.percentSum, 100);
    expect(t.termAmounts, [3600000, 5400000]);
    expect(t.internalCost, 4400000);
  });

  testWidgets('papan, daftar, lalu buka satu proyek', (tester) async {
    await openRoute(tester, _api(), '/system-projects');
    expect(find.text('Sistem kasir'), findsOneWidget);
    expect(find.text('Menu QR'), findsOneWidget);
    await tester.tap(find.byKey(const Key('system-view-list')));
    await tester.pumpAndSettle();
    expect(find.text('Nilai atau modal'), findsOneWidget);
    await tester.tap(find.text('Sistem kasir'));
    await tester.pumpAndSettle();
    expect(inside(const Key('system-title'), 'Sistem kasir'), findsNothing);
    expect(tester.widget<Text>(find.byKey(const Key('system-title'))).data, 'Sistem kasir');
  });

  testWidgets('proyek yang tidak ada', (tester) async {
    await openRoute(
      tester,
      _api(more: {'/api/system-projects/9': ApiException('x', statusCode: 404)}),
      '/system-projects/9',
    );
    expect(find.byKey(const Key('system-title')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('termin: telat, catat bayar, dan batalkan hanya untuk admin', (tester) async {
    final api = _api();
    await openRoute(tester, api, '/system-projects/3?tab=termin');
    expect(find.text('telat 4 hari'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('payment-action-22')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    expect(api.body('POST /api/system-payments/22/pay'), {'date': _day(0), 'method': 'transfer'});

    await tapVisible(tester, find.byTooltip('Aksi DP'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batalkan pembayaran'));
    await tester.pumpAndSettle();
    expect(find.textContaining('KWT-1 dipakai lagi'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-ok')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('POST /api/system-payments/21/unpay'));
  });

  testWidgets('termin: batalkan invoice yang belum dibayar', (tester) async {
    final api = _api();
    await openRoute(tester, api, '/system-projects/3?tab=termin');
    await tapVisible(tester, find.byTooltip('Aksi Demo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batalkan invoice'));
    await tester.pumpAndSettle();
    expect(find.textContaining('INVS-2'), findsWidgets);
    await tester.tap(find.byKey(const Key('confirm-ok')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('POST /api/system-payments/22/void-invoice'));
  });

  testWidgets('staf tidak melihat pembatalan pembayaran', (tester) async {
    await openRoute(tester, _api(), '/system-projects/3?tab=termin', admin: false);
    await tapVisible(tester, find.byTooltip('Aksi DP'));
    await tester.pumpAndSettle();
    expect(find.text('Bagikan kwitansi'), findsOneWidget);
    expect(find.text('Batalkan pembayaran'), findsNothing);
  });

  testWidgets('ubah penawaran: total ikut berubah, simpan, dan peringatan saat ditinggalkan', (tester) async {
    final api = _api();
    await openRoute(tester, api, '/system-projects/quotes/11');
    String total() => tester.widget<Text>(find.byKey(const Key('quote-total'))).data!;
    expect(total(), 'Rp 10.000.000');
    expect(tester.widget<OutlinedButton>(find.byKey(const Key('quote-save'))).enabled, isFalse);
    expect(find.text('1 baris memakai tarif lama.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('quote-discount')), '500000');
    await tester.pumpAndSettle();
    expect(total(), 'Rp 9.500.000');

    // Ditinggalkan sebelum disimpan: ditanya dulu, dan batal tetap di halaman.
    await tester.tap(find.byKey(const Key('header-back')));
    await tester.pumpAndSettle();
    expect(find.text('Perubahan belum disimpan. Tinggalkan halaman?'), findsOneWidget);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quote-total')), findsOneWidget);

    await tester.tap(find.byKey(const Key('quote-save')));
    await tester.pumpAndSettle();
    final body = api.body('PUT /api/system-quotes/11')! as Json;
    expect(body['discount'], 500000);
    expect((body['modules'] as List).length, 1);
    expect(body.keys, containsAll(['validUntil', 'recurringCycle', 'termsText', 'terms', 'fixedItems']));

    await tester.tap(find.byKey(const Key('header-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('system-title')), findsOneWidget);
  });

  testWidgets('modul dari template memakai tarif sekarang', (tester) async {
    final api = _api();
    await openRoute(tester, api, '/system-projects/quotes/11');
    await tester.tap(find.byKey(const Key('quote-from-template')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('template-add-31')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Selesai'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('quote-total'))).data, 'Rp 13.000.000');
    await tester.tap(find.byKey(const Key('quote-save')));
    await tester.pumpAndSettle();
    final modules = (api.body('PUT /api/system-quotes/11')! as Json)['modules'] as List;
    expect(modules.last['name'], 'Laporan');
    expect(modules.last['roles'][0]['dayRate'], 1000000);
  });

  testWidgets('penawaran terkirim terkunci dan bisa disetujui', (tester) async {
    final api = _api(quote: _quote(status: 'sent'));
    await openRoute(tester, api, '/system-projects/quotes/11');
    expect(find.textContaining('hanya bisa dilihat'), findsOneWidget);
    expect(find.byKey(const Key('quote-save')), findsNothing);
    expect(find.byKey(const Key('quote-from-template')), findsNothing);
    await tester.tap(find.byKey(const Key('quote-approve')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-ok')));
    await tester.pumpAndSettle();
    expect(api.body('POST /api/system-quotes/11/status'), {'status': 'approved'});
  });

  testWidgets('template: saring kategori dan tambah', (tester) async {
    final api = _api();
    await openRoute(tester, api, '/system-projects/templates');
    expect(find.text('Laporan'), findsOneWidget);
    await tester.tap(find.text('Lainnya').first);
    await tester.pumpAndSettle();
    expect(find.text('Laporan'), findsNothing);
    await tester.tap(find.byKey(const Key('template-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('f-name')), 'Absensi');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    expect(api.body('POST /api/system-module-templates'), {
      'name': 'Absensi',
      'category': '',
      'description': '',
      'roles': [
        {'roleId': 1, 'days': 1},
      ],
    });
  });

  for (final route in const [
    '/system-projects',
    '/system-projects/3?tab=termin',
    '/system-projects/3?tab=biaya',
    '/system-projects/3?tab=bagi-hasil',
    '/system-projects/quotes/11',
    '/system-projects/templates',
  ]) {
    testWidgets('muat di posisi tegak: $route', (tester) async {
      await openRoute(tester, _api(), route, size: const Size(800, 1280));
    });
  }
}
