import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocn_tablet/core/api/api_client.dart';
import 'package:ocn_tablet/core/json.dart';
import 'package:ocn_tablet/features/server/server_data.dart';

import 'fake_api.dart';
import 'helpers.dart';

Json _app(
  String id,
  String key,
  String label, {
  String server = 's1',
  Json? sub,
  bool own = false,
  bool self = false,
}) => {
  'uuid': id,
  'name': 'app-$id',
  'domain': '$id.contoh.id',
  'url': 'https://$id.contoh.id',
  'status': 'running:healthy',
  'state': {'key': key, 'label': label},
  'serverUuid': server,
  'environmentId': 1,
  'subscription': sub,
  'own': own,
  'self': self,
};

Json _sub({int late = 0}) => {
  'id': 2,
  'name': 'Situs',
  'customerName': 'Sinar Abadi',
  'status': 'active',
  'invoice': late > 0 ? {'dueDate': '2026-12-01', 'lateDays': late} : null,
};

Json _overview({bool connected = true, bool? klien = true}) => {
  'configured': true,
  'connected': connected,
  'baseUrl': 'https://coolify.contoh.id',
  'version': connected ? '4.7' : null,
  'error': connected ? null : 'Coolify tidak bisa dihubungi',
  'checkedAt': DateTime.now().toIso8601String(),
  'warnings': const <Object>[],
  'block': {'dryRun': true, 'warnDays': 3, 'suspendDays': 14, 'suspended': 0, 'warning': 1},
  'apps': [
    _app('mati', 'down', 'Mati', sub: _sub(late: 4)),
    _app('demo', 'running', 'Berjalan'),
    _app('ocn', 'running', 'Berjalan', server: 's2', own: true, self: true),
    _app('arsip', 'down', 'Mati', server: 's2', own: true),
  ],
  'databases': connected
      ? [
          {
            'uuid': 'd1',
            'name': 'db-mati',
            'engine': 'postgresql',
            'serverUuid': 's1',
            'environmentId': 1,
            'backup': {'state': 'failed', 'lastSuccessAt': null, 'size': null},
          },
        ]
      : null,
  'servers': [
    {
      'uuid': 's1',
      'name': 'Server utama',
      'reachable': true,
      'apps': 2,
      'traefik': {'status': 'ok', 'secondsAgo': 12},
    },
    {'uuid': 's2', 'name': 'Kantor', 'reachable': klien, 'apps': 2, 'traefik': null},
  ],
};

Json _metrics() => {
  'state': 'ok',
  'current': {
    'cpuPercent': 20,
    'memoryPercent': 50,
    'memoryUsed': 4e9,
    'memoryTotal': 8e9,
    'diskPercent': 92,
    'diskUsed': 1e11,
    'diskTotal': 1.1e11,
  },
  'series': {
    for (final k in const ['cpu', 'memory', 'disk'])
      k: [
        for (var i = 0; i < 10; i++) [DateTime.now().millisecondsSinceEpoch - (10 - i) * 3600000, 20 + i],
      ],
  },
};

FakeApi _api({Json? overview}) => FakeApi({
  '/api/coolify/overview': overview ?? _overview(),
  '/api/coolify/metrics/s1': _metrics(),
  '/api/coolify/metrics/s2': <String, dynamic>{'state': 'off', 'reason': 'metrics'},
  for (final id in const ['mati', 'demo', 'ocn'])
    '/api/coolify/apps/$id': <String, dynamic>{
      'deployments': [
        {'uuid': 'x', 'status': 'finished', 'createdAt': DateTime.now().toIso8601String(), 'message': 'Rilis baru'},
      ],
      'logs': const <Object>[],
    },
  '/api/subscriptions': [
    {'id': 2, 'name': 'Situs', 'customerName': 'Sinar Abadi', 'status': 'active'},
    {'id': 5, 'name': 'Lama', 'customerName': 'Klien Lama', 'status': 'ended'},
  ],
});

void main() {
  test('daftar perhatian: yang mendesak dulu, sama dengan versi web', () {
    final items = attentionItems(Overview(_overview(klien: false)), {'s1': ServerMetrics(_metrics())});
    expect(items.map((i) => i.title), [
      'Server Kantor tidak terjangkau',
      'app-mati mati, langganannya aktif',
      'Backup db-mati gagal',
      'Disk Server utama sudah 92%',
      '1 aplikasi jalan tanpa langganan',
    ]);
  });

  test('warna server: putus dan mati merah, sengaja mati tidak dihitung', () {
    final o = Overview(_overview());
    List<CoolApp> of(String s) => o.apps.where((a) => a.serverUuid == s).toList();
    expect(serverTone(o.servers[0], of('s1')), (dot: Dot.bad, count: 1));
    expect(serverTone(o.servers[1], of('s2')), (dot: Dot.ok, count: 0));
    expect(serverTone(CoolServer({'reachable': false}), of('s2')), (dot: Dot.bad, count: 1));
  });

  test('ukuran dan waktu', () {
    expect(bytesText(1288490188), '1,2 GB');
    expect(bytesText(432013312), '412 MB');
    expect(whenText(today().add(const Duration(hours: 2))), 'Hari ini 02.00');
    expect(agoText(7200), '2 jam');
  });

  testWidgets('belum dihubungkan mengarahkan ke pengaturan di web', (tester) async {
    final opened = <Uri>[];
    await openRoute(tester, _api(overview: {'configured': false}), '/server', opened: opened);
    await tester.tap(find.byKey(const Key('server-setup')));
    await tester.pumpAndSettle();
    expect(opened.single.path, '/settings');
    expect(opened.single.queryParameters['tab'], 'integrasi');
  });

  testWidgets('staf tidak membaca data server', (tester) async {
    await openRoute(tester, FakeApi({}), '/server', admin: false);
    expect(find.text('Halaman ini khusus admin.'), findsOneWidget);
  });

  testWidgets('daftar: saring yang belum ditagih lalu hubungkan', (tester) async {
    final api = _api();
    await openRoute(tester, api, '/server');
    expect(find.text('2/4'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('app-filter-unbilled')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app-mati')), findsNothing);
    await tapVisible(tester, find.byKey(const Key('app-link-demo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('f-subscription')));
    await tester.pumpAndSettle();
    expect(find.text('Klien Lama'), findsNothing);
    await tester.tap(find.text('Sinar Abadi').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('form-save')));
    await tester.pumpAndSettle();
    expect(api.body('POST /api/subscriptions/2/service/apps'), {'uuid': 'demo'});
  });

  testWidgets('topologi: aplikasi baru tampil setelah server diketuk, lalu nyalakan', (tester) async {
    final api = _api();
    await openRoute(tester, api, '/server');
    await tester.tap(find.byKey(const Key('server-view-topology')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('topo-app-mati')), findsNothing);
    await tapVisible(tester, find.byKey(const Key('topo-server-s1')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('topo-app-mati')));
    await tester.pumpAndSettle();
    expect(find.text('Telat 4 hari'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('topo-start')));
    await tester.pumpAndSettle();
    expect(api.calls, isEmpty);
    await tester.tap(find.byKey(const Key('confirm-ok')));
    await tester.pumpAndSettle();
    expect(api.calls, ['POST /api/coolify/apps/mati/start']);
    await tester.pump(const Duration(seconds: 20));
  });

  testWidgets('panel aplikasi: tindakan dan milik sendiri; aplikasi OCN terkunci', (tester) async {
    final api = _api();
    await openRoute(tester, api, '/server');
    await tapVisible(tester, find.byKey(const Key('app-detail-demo')));
    await tester.pumpAndSettle();
    expect(find.text('Rilis baru'), findsOneWidget);
    await tester.tap(find.byKey(const Key('app-own')));
    await tester.pumpAndSettle();
    expect(api.body('PUT /api/coolify/apps/demo/own'), {'own': true});
    await tester.tap(find.byKey(const Key('app-stop')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-ok')));
    await tester.pumpAndSettle();
    expect(api.calls.last, 'POST /api/coolify/apps/demo/stop');
    await tester.pump(const Duration(seconds: 20));
    await tester.tap(find.byKey(const Key('side-close')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('app-detail-ocn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app-stop')), findsNothing);
    expect(find.byKey(const Key('app-own')), findsNothing);
  });

  testWidgets('tindakan ditolak server: pesannya tampil', (tester) async {
    final api = _api()..routes['POST /api/coolify/apps/demo/restart'] = ApiException('Token Coolify tidak punya izin');
    await openRoute(tester, api, '/server');
    await tapVisible(tester, find.byKey(const Key('app-detail-demo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('app-restart')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-ok')));
    await tester.pumpAndSettle();
    expect(find.text('Token Coolify tidak punya izin'), findsOneWidget);
  });

  testWidgets('grafik server dan penanda disk hampir penuh', (tester) async {
    await openRoute(tester, _api(), '/server');
    await tester.tap(find.byKey(const Key('server-metrics-s1')));
    await tester.pumpAndSettle();
    expect(find.text('Hampir penuh'), findsOneWidget);
    await tester.tap(find.byKey(const Key('metrics-7d')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Coolify terputus: penjelasan dan tanpa tindakan', (tester) async {
    await openRoute(tester, _api(overview: _overview(connected: false)), '/server');
    expect(find.textContaining('Coolify tidak bisa dihubungi'), findsOneWidget);
    expect(find.byKey(const Key('server-view-topology')), findsNothing);
    await tapVisible(tester, find.byKey(const Key('app-detail-demo')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app-restart')), findsNothing);
  });

  testWidgets('muat di posisi tegak', (tester) async {
    await openRoute(tester, _api(), '/server', size: const Size(800, 1280));
    await tester.tap(find.byKey(const Key('server-view-topology')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('topo-server-s1')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('topo-app-mati')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('topo-start')), findsOneWidget);
  });

  testWidgets('alamat yang tidak ada menawarkan kembali ke Beranda', (tester) async {
    await openRoute(tester, _api(), '/tidak-ada');
    expect(find.text('Halaman tidak ditemukan'), findsOneWidget);
    expect(find.text('Ke Beranda'), findsOneWidget);
  });
}
