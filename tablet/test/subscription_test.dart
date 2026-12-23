import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocn_tablet/core/format.dart';
import 'package:ocn_tablet/core/json.dart';
import 'package:ocn_tablet/features/subscriptions/subscription_data.dart';

import 'fake_api.dart';
import 'helpers.dart';

String _day(int offset) => toYmd(addDays(today(), offset));

Json _service({String key = 'warning', String? suspended, bool enabled = false, int late = 5}) => {
  'key': key,
  'lateDays': late,
  'configured': true,
  'dryRun': false,
  'autoResume': true,
  'today': _day(0),
  'warnOn': _day(-2),
  'suspendOn': _day(2),
  'suspendedOn': suspended == null ? null : _day(-1),
  'suspendedBy': suspended == null ? null : 'auto',
  'invoice': {'id': 8, 'number': 'INVL-8', 'dueDate': _day(-late), 'issueDate': _day(-late - 7), 'total': 500000},
  'config': {
    'enabled': enabled,
    'warnDays': 3,
    'suspendDays': 7,
    'mode': 'traefik',
    'exemptUntil': null,
    'graceNotice': false,
  },
  'apps': [
    {
      'id': 5,
      'name': 'kasir',
      'domain': 'kasir.contoh.id',
      'suspendedMode': suspended,
      'server': {'id': 1, 'name': 'Server utama', 'status': 'ok', 'secondsAgo': 12},
    },
  ],
  'logs': [
    {'id': 1, 'action': 'warn', 'detail': 'INVL-8 telat 3 hari', 'createdAt': DateTime.now().toIso8601String()},
  ],
};

Json _sub({int billed = 1, List<Json> changes = const []}) => {
  'id': 2,
  'name': 'Pemeliharaan',
  'customerName': 'Toko Mentari',
  'customerContact': '0812 3456 7890',
  'cycle': 'monthly',
  'status': 'active',
  'anchorDate': _day(-5),
  'nextDueDate': _day(25),
  'periodsBilled': billed,
  'amount': 500000,
  'cost': 200000,
  'items': [
    {'id': 1, 'name': 'Hosting', 'amount': 500000, 'costAmount': 200000},
  ],
  'periods': [
    if (billed > 0)
      {
        'periodIndex': 0,
        'periodStart': _day(-5),
        'periodEnd': _day(24),
        'invoiceId': 8,
        'invoiceNumber': 'INVL-8',
        'invoiceStatus': 'unpaid',
        'invoiceTotal': 500000,
        'amount': 500000,
        'dueDate': _day(-5),
      },
  ],
  'rateChanges': changes,
  'rateChangeOptions': [_day(55), _day(85)],
};

Json _row(int id, String customer, String status, {int? due}) => {
  ..._sub(billed: due == null ? 0 : 1),
  'id': id,
  'customerName': customer,
  'status': status,
  'service': {'key': 'none'},
  if (due != null) 'openInvoice': {'id': id, 'number': 'INVL-$id', 'dueDate': _day(due), 'count': 2},
};

FakeApi _api({Json? sub, Json? service}) => FakeApi({
  '/api/subscriptions': [
    _row(2, 'Toko Mentari', 'active', due: -5),
    _row(3, 'Klinik Harapan', 'active'),
    _row(4, 'Sinar Abadi', 'paused'),
  ],
  '/api/subscription-invoices': [
    {
      'id': 9,
      'number': 'INVL-9',
      'customerName': 'Klinik Harapan',
      'status': 'paid',
      'total': 300000,
      'dueDate': _day(-1),
      'paidAt': _day(0),
      'receiptNumber': 'KWL-9',
      'subscriptions': const <Object>[],
    },
    {
      'id': 8,
      'number': 'INVL-8',
      'customerName': 'Toko Mentari',
      'status': 'unpaid',
      'overdue': true,
      'total': 500000,
      'dueDate': _day(-5),
      'subscriptions': [
        {'id': 2, 'name': 'Pemeliharaan'},
      ],
    },
  ],
  '/api/subscriptions/2': sub ?? _sub(),
  '/api/subscriptions/2/service': service ?? _service(),
  'POST /api/subscriptions/bill-now': <String, dynamic>{
    'invoices': 1,
    'created': ['INVL-10'],
    'lines': 1,
  },
  'POST /api/subscription-invoices/8/pay': <String, dynamic>{'receiptNumber': 'KWL-8'},
  'POST /api/subscriptions': <String, dynamic>{'id': 2},
});

void main() {
  test('alur tagihan sama dengan versi web', () {
    final late = billingSteps(ServiceInfo(_service(enabled: true)));
    expect(late.map((s) => s.tone), [StepTone.done, StepTone.done, StepTone.done, StepTone.todo, StepTone.todo]);
    expect(late.last.label, 'Aktif lagi otomatis');
    final off = billingSteps(ServiceInfo(_service()));
    expect(off[2].note, 'blokir otomatis mati');
    final down = billingSteps(ServiceInfo(_service(suspended: 'traefik', enabled: true)));
    expect(down[3].label, 'Ditangguhkan');
    expect(down[3].tone, StepTone.bad);
    expect(billingSteps(ServiceInfo({'config': <String, dynamic>{}, 'apps': const <Object>[]})), isEmpty);
  });

  test('riwayat tarif: yang berlaku, berakhir, dan terjadwal', () {
    Json change(int id, String status, int offset, int from, int to) => {
      'id': id,
      'status': status,
      'effectiveFrom': _day(offset),
      'oldAmount': from,
      'newAmount': to,
    };
    final rows = rateHistory(
      Subscription(
        _sub(changes: [change(3, 'scheduled', 60, 500000, 600000), change(2, 'applied', -1, 400000, 500000)]),
      ),
    );
    expect(rows.map((r) => r.status), ['scheduled', 'applied', 'ended']);
    expect(rows.last.amount, 400000);
    expect(rows.first.range, startsWith('Mulai '));
    expect(rows.last.range, endsWith(formatDate(addDays(today(), -2))));
  });

  testWidgets('daftar: yang terlambat di atas, saring status, buat tagihan', (tester) async {
    final api = _api();
    await openRoute(tester, api, '/subscriptions');
    expect(find.text('telat 5 hari, 2 invoice'), findsOneWidget);
    expect(find.text('2 langganan'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sub-bill-now')));
    await tester.pumpAndSettle();
    expect(find.text('1 invoice disiapkan: INVL-10'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sub-3')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sub-title')), findsNothing);
  });

  testWidgets('tagihan: yang belum dibayar di atas, lalu catat lunas', (tester) async {
    final api = _api();
    await openRoute(tester, api, '/subscriptions?tab=tagihan');
    expect(
      tester.getTopLeft(find.byKey(const Key('bill-8'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('bill-9'))).dy),
    );
    await tester.tap(find.byKey(const Key('bill-pay-8')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    expect(api.body('POST /api/subscription-invoices/8/pay'), {'date': _day(0), 'method': 'transfer'});
    expect(find.text('Lunas, kwitansi KWL-8'), findsOneWidget);
  });

  testWidgets('langganan manual: item wajib bernama, total ikut dihitung', (tester) async {
    final api = _api();
    await openRoute(tester, api, '/subscriptions');
    await tester.tap(find.byKey(const Key('sub-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('f-name')), 'Hosting situs');
    await tester.enterText(find.byKey(const Key('f-customerName')), 'Kafe Senja');
    await tester.enterText(find.byKey(const Key('item-amount-0')), '250000');
    await tester.pumpAndSettle();
    expect(find.text('Rp 250.000'), findsOneWidget);
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    expect(find.text('Nama item belum diisi.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('item-name-0')), 'Hosting');
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    final body = api.body('POST /api/subscriptions')! as Json;
    expect(body['anchorDate'], _day(0));
    expect((body['items'] as List).single['amount'], 250000);
    expect(find.byKey(const Key('sub-title')), findsOneWidget);
  });

  testWidgets('detail: pengingat WhatsApp dan ubah tarif', (tester) async {
    final api = _api();
    final opened = <Uri>[];
    await openRoute(tester, api, '/subscriptions/2', opened: opened);
    expect(find.text('Terlambat 5 hari'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sub-remind')));
    await tester.pumpAndSettle();
    expect(opened.single.path, '/6281234567890');
    expect(opened.single.queryParameters['text'], contains('ditangguhkan sementara pada'));

    await tester.tap(find.byTooltip('Aksi langganan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ubah tarif'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('item-amount-0')), '600000');
    await tester.pumpAndSettle();
    expect(find.text('Kenaikan'), findsOneWidget);
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    final body = api.body('POST /api/subscriptions/2/rate-changes')! as Json;
    expect(body['effectiveFrom'], _day(55));
    expect((body['items'] as List).single['amount'], 600000);
  });

  testWidgets('blokir: menyalakan saat sudah telat ditanya dulu', (tester) async {
    final api = _api();
    await openRoute(tester, api, '/subscriptions/2?tab=server');
    expect(find.text('hari telat'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('block-enabled')));
    await tester.pumpAndSettle();
    expect(find.textContaining('sudah telat 5 hari'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-ok')));
    await tester.pumpAndSettle();
    final body = api.body('PUT /api/subscriptions/2/service')! as Json;
    expect(body['enabled'], true);
    expect(body['suspendDays'], 7);
  });

  testWidgets('ditangguhkan: aktifkan sementara karena invoice masih telat', (tester) async {
    final api = _api(
      service: _service(key: 'suspended', suspended: 'traefik', enabled: true, late: 9),
    );
    await openRoute(tester, api, '/subscriptions/2?tab=server');
    expect(find.text('Aplikasi ditangguhkan'), findsOneWidget);
    expect(find.byKey(const Key('service-suspend')), findsNothing);
    await tapVisible(tester, find.byKey(const Key('service-resume')));
    await tester.pumpAndSettle();
    expect(find.textContaining('3 hari ke depan saja'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-ok')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('POST /api/subscriptions/2/service/resume'));
  });

  testWidgets('staf hanya melihat pengaturan blokir', (tester) async {
    await openRoute(tester, _api(), '/subscriptions/2?tab=server', admin: false);
    expect(find.byKey(const Key('app-link')), findsNothing);
    expect(find.byKey(const Key('service-suspend')), findsNothing);
    expect(tester.widget<Switch>(find.byKey(const Key('block-enabled'))).onChanged, isNull);
  });

  for (final route in const [
    '/subscriptions',
    '/subscriptions?tab=tagihan',
    '/subscriptions/2',
    '/subscriptions/2?tab=invoice',
    '/subscriptions/2?tab=server',
  ]) {
    testWidgets('muat di posisi tegak: $route', (tester) async {
      await openRoute(tester, _api(), route, size: const Size(800, 1280));
    });
  }
}
