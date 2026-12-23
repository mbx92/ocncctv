import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ocn_tablet/app.dart';
import 'package:ocn_tablet/core/api/api_client.dart';
import 'package:ocn_tablet/features/access/access_data.dart';
import 'package:ocn_tablet/features/access/handover_sign_screen.dart';
import 'package:ocn_tablet/features/auth/auth.dart';

import 'helpers.dart';

DeviceAccess _nvr({bool weak = false}) => DeviceAccess.fromJson({
  'id': 1,
  'name': 'NVR lobi',
  'kind': 'recorder',
  'address': '192.168.1.64',
  'port': '8000',
  'username': 'admin',
  'hasPassword': true,
  'passwordWeak': weak,
  'handover': true,
});

class FakeAccessRepository implements AccessRepository {
  ProjectAccess data = ProjectAccess(
    accesses: [
      _nvr(weak: true),
      DeviceAccess.fromJson({
        'id': 2,
        'name': 'Akun teknisi',
        'kind': 'technician',
        'hasPassword': true,
        'handover': false,
      }),
    ],
    status: HandoverStatus.pending,
    logs: const [AccessLog('Akses dicatat', 'admin', null)],
  );
  final calls = <String>[];
  Map<String, dynamic>? saved;
  HandoverInput? input;
  String? signature;
  bool expired = false;

  @override
  Future<List<AccessProject>> list() async => [
    AccessProject.fromJson({
      'id': 9,
      'name': 'Lobi',
      'customerName': 'Hotel Tunjungan',
      'projectStatus': 'done',
      'completedAt': '2026-11-20',
      'accessCount': 2,
      'weakCount': 1,
      'search': '192.168.1.64',
      'status': 'pending',
    }),
    AccessProject.fromJson({
      'id': 7,
      'name': 'Kantor',
      'customerName': 'Kantor Wulan',
      'projectStatus': 'done',
      'accessCount': 1,
      'status': 'accepted',
      'latest': {'id': 3, 'signerName': 'Wulan', 'signedAt': '2026-11-21T03:00:00Z', 'resendCount': 2},
    }),
  ];

  @override
  Future<ProjectAccess> project(int id) async => data;

  @override
  Future<void> save({int? id, required int projectId, required Map<String, dynamic> body}) async {
    calls.add('save $id $projectId');
    saved = body;
  }

  @override
  Future<DateTime> unlock(int projectId, String password, String reason) async {
    calls.add('unlock $projectId $reason');
    if (password != 'benar') throw ApiException('Password akun salah', statusCode: 401);
    return DateTime.now().add(const Duration(minutes: 10));
  }

  @override
  Future<String> password(int id) async {
    calls.add('password $id');
    if (expired) {
      expired = false;
      throw ApiException('Buka password dulu', statusCode: 423);
    }
    return 'Rahasia#1';
  }

  @override
  Future<void> lock() async => calls.add('lock');

  HandoverLink _link() => HandoverLink.fromJson({
    'handover': {
      'id': 5,
      'recipientName': 'Rina',
      'phone': '0812 3456 7890',
      'linkExpiresAt': DateTime.now().add(const Duration(days: 7)).toIso8601String(),
    },
    'token': 'tok',
    'code': '123456',
  });

  @override
  Future<HandoverLink> createLink(int projectId, HandoverInput i) async {
    input = i;
    return _link();
  }

  @override
  Future<HandoverLink> resend(int handoverId) async => _link();

  @override
  Future<Handover> signOnsite(int projectId, HandoverInput i, String signerName, String s) async {
    input = i;
    signature = s;
    return Handover.fromJson({'id': 5, 'signerName': signerName, 'signedAt': DateTime.now().toIso8601String()});
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  test('aturan akses sama dengan versi web', () {
    expect(_nvr().place, '192.168.1.64:8000, user admin');
    expect(_nvr().url.toString(), 'http://192.168.1.64:8000');
    expect(handoverStatements('').length, 4);
    expect(handoverStatements('', keepCopy: false)[2], startsWith('OCN tidak menyimpan password ini'));
    expect(handoverStatements('Satu\n\nDua', keepCopy: false).length, 3);
    expect(whatsappUri('0812-3456-7890', 'a b').toString(), 'https://wa.me/6281234567890?text=a%20b');
    for (var i = 0; i < 50; i++) {
      final p = randomPassword();
      expect(p.length, 12);
      for (final set in ['[A-Z]', '[a-z]', '[2-9]', '[#@!%]']) {
        expect(p, contains(RegExp(set)));
      }
    }
  });

  test('jalur tanda tangan diterima server', () {
    final c = SignatureController()..start(const Offset(10, 20));
    expect(c.valid, isFalse);
    for (var i = 0; i < 4000; i++) {
      c.move(Offset(i.isEven ? 310.5 : 120.25, 110));
    }
    expect(c.valid, isTrue);
    expect(c.path.length, lessThanOrEqualTo(20000));
    expect(c.path, matches(RegExp(r'^(?:[ML]\d{1,3}(?:\.\d)? \d{1,3}(?:\.\d)?)+$')));
  });

  testWidgets('daftar akses: ringkasan, saring, lalu serahkan', (tester) async {
    final repo = FakeAccessRepository();
    await pumpAccess(tester, repo, '/access');
    expect(find.text('3 akses di 2 pelanggan'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('access-late'))).data, '1 proyek');
    expect(find.text('Hotel Tunjungan belum punya bukti terima.'), findsOneWidget);
    expect(find.text('2 kali'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('access-search')), '192.168');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('access-row-7')), findsNothing);

    await tester.tap(find.byKey(const Key('access-action-9')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('handover-name')), findsOneWidget);
    expect(find.byKey(const Key('handover-access-2')), findsNothing, reason: 'khusus OCN tidak diserahkan');
    expect(tester.takeException(), isNull);
  });

  testWidgets('password baru tampil setelah password akun benar, lalu tertutup sendiri', (tester) async {
    final repo = FakeAccessRepository();
    await pumpAccess(tester, repo, '/projects/9?tab=access');
    expect(find.text('Password bawaan'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('access-show-1')));
    await tester.pumpAndSettle();
    expect(repo.calls, isEmpty);
    await tester.enterText(find.byKey(const Key('unlock-password')), 'salah');
    await tester.tap(find.byKey(const Key('unlock-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Password akun salah'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('unlock-password')), 'benar');
    repo.expired = true; // izin habis di server: diminta sekali lagi
    await tester.tap(find.byKey(const Key('unlock-submit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('unlock-password')), 'benar');
    await tester.tap(find.byKey(const Key('unlock-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Rahasia#1'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('access-lock')));
    await tester.pumpAndSettle();
    expect(find.text('Rahasia#1'), findsNothing);
    expect(repo.calls.last, 'lock');
  });

  testWidgets('tambah akses; akun teknisi otomatis tidak diserahkan', (tester) async {
    final repo = FakeAccessRepository();
    await pumpAccess(tester, repo, '/projects/9?tab=access');
    await tapVisible(tester, find.byKey(const Key('access-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('access-form-save')));
    await tester.pumpAndSettle();
    expect(repo.saved, isNull);
    await tester.tap(find.byKey(const Key('access-form-kind')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Akun teknisi').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('access-form-name')), 'Akun servis');
    await tester.tap(find.byKey(const Key('access-form-random')));
    await tester.tap(find.byKey(const Key('access-form-save')));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('save null 9'));
    expect(repo.saved!['kind'], 'technician');
    expect(repo.saved!['handover'], isFalse);
    expect('${repo.saved!['password']}'.length, 12);
  });

  testWidgets('buat tautan: tautan dan kode tampil sekali', (tester) async {
    final repo = FakeAccessRepository();
    await pumpAccess(tester, repo, '/projects/9?tab=access&aksi=serahkan');
    await tester.tap(find.byKey(const Key('handover-link')));
    await tester.pumpAndSettle();
    expect(find.text('Isi nama penerima.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('handover-name')), 'Rina');
    await tester.tap(find.byKey(const Key('handover-link')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('unlock-password')), 'benar');
    await tester.tap(find.byKey(const Key('unlock-submit')));
    await tester.pumpAndSettle();
    expect(repo.input!.accessIds, [1]);
    expect(tester.widget<SelectableText>(find.byKey(const Key('handover-url'))).data, endsWith('/a/tok'));
    expect(tester.widget<SelectableText>(find.byKey(const Key('handover-code'))).data, '123 456');
    expect(find.text('Berlaku 7 hari'), findsOneWidget);
    await tester.tap(find.byKey(const Key('handover-link-done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('handover-name')), findsNothing);
  });

  for (final size in const [Size(1280, 800), Size(800, 1280)]) {
    testWidgets('tanda tangan di tempat ${size.width.round()}×${size.height.round()}', (tester) async {
      final repo = FakeAccessRepository();
      await pumpAccess(tester, repo, '/projects/9?tab=access&aksi=serahkan', size: size);
      await tester.enterText(find.byKey(const Key('handover-name')), 'Rina');
      await tester.tap(find.byKey(const Key('handover-onsite')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sign-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Centang semua pernyataan dulu.'), findsOneWidget);
      expect(repo.signature, isNull);
      for (var i = 0; i < 4; i++) {
        await tapVisible(tester, find.byKey(Key('sign-statement-$i')));
      }
      final pad = find.byKey(const Key('signature-pad'));
      await tester.ensureVisible(pad);
      await tester.pumpAndSettle();
      final g = await tester.startGesture(tester.getCenter(pad));
      for (var i = 0; i < 12; i++) {
        await g.moveBy(Offset(10, i.isEven ? 20 : -20));
      }
      await g.up();
      await tester.tap(find.byKey(const Key('sign-submit')));
      await tester.pumpAndSettle();
      expect(repo.signature, startsWith('M'));
      expect(find.text('Akses sudah diterima'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

Future<void> pumpAccess(WidgetTester tester, FakeAccessRepository repo, String route, {Size? size}) async {
  await pumpApp(
    tester,
    user: const AppUser(id: 1, username: 'wayan', role: 'admin'),
    overrides: [accessRepositoryProvider.overrideWithValue(repo)],
  );
  if (size != null) tester.view.physicalSize = size;
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(OcnApp))).read(routerProvider).go(route);
  await tester.pumpAndSettle();
}
