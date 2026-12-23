import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocn_tablet/core/api/api_client.dart';
import 'package:ocn_tablet/features/auth/auth.dart';
import 'package:ocn_tablet/features/packages/package_data.dart';
import 'package:ocn_tablet/features/rab/rab_detail_data.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import 'helpers.dart';
import 'modules_test.dart' show FakeFinanceRepository, moduleOverrides;

const admin = AppUser(id: 1, username: 'wayan', role: 'admin');

Map<String, dynamic> _line(String type, String name, int qty, int cost, int sale, {String unit = 'unit'}) => {
  'lineType': type,
  'name': name,
  'unit': unit,
  'quantity': qty,
  'costPrice': cost,
  'salePrice': sale,
};

class FakePackageRepository implements PackageRepository {
  FakePackageRepository() {
    _items[7] = PackageDetail.fromJson({
      'id': 7,
      'name': 'Paket Rumah 4 Kamera',
      'description': '4 kamera 2MP + DVR',
      'notes': 'Garansi 1 tahun',
      'lines': [
        _line('catalog', 'Kamera 2MP', 4, 300000, 450000),
        _line('catalog', 'DVR 4 Channel', 1, 700000, 1050000),
        _line('service', 'Jasa pasang', 4, 0, 150000, unit: 'titik'),
      ],
    });
    _items[8] = PackageDetail.fromJson({'id': 8, 'name': 'Paket Kantor', 'lines': const <Object>[]});
  }

  final _items = <int, PackageDetail>{};
  final actions = <String>[];
  PackageDetail? lastSaved;

  @override
  ApiClient get api => throw UnimplementedError();

  @override
  Future<List<PackageSummary>> list() async => [
    for (final p in _items.values)
      PackageSummary(
        id: p.id,
        name: p.name,
        description: p.description.isEmpty ? null : p.description,
        lineCount: p.lines.length,
        totalSale: PackageTotals.of(p.lines).sale,
        totalCost: PackageTotals.of(p.lines).cost,
      ),
  ];

  @override
  Future<PackageDetail> fetch(int id) async => _items[id]!;

  @override
  Future<int> create({required String name, String description = ''}) async {
    actions.add('create:$name');
    _items[9] = PackageDetail(id: 9, name: name, description: description, notes: '', lines: const []);
    return 9;
  }

  @override
  Future<PackageDetail> save(PackageDetail p) async {
    actions.add('save:${p.id}');
    lastSaved = p;
    return _items[p.id] = p;
  }

  @override
  Future<PackageDetail> syncPrices(int id) async {
    actions.add('sync:$id');
    final p = _items[id]!;
    return _items[id] = p.copyWith(lines: [for (final l in p.lines) l.copyWith(salePrice: l.salePrice + 10000)]);
  }

  @override
  Future<void> delete(int id) async {
    actions.add('delete:$id');
    _items.remove(id);
  }

  @override
  Future<ShareLink> share(int id) async {
    actions.add('share:$id');
    return ShareLink(path: '/p/pkt$id', expiresAt: DateTime(2026, 12, 7));
  }
}

Future<FakePackageRepository> openPackages(WidgetTester tester) async {
  final repo = FakePackageRepository();
  await pumpApp(
    tester,
    user: admin,
    overrides: [...moduleOverrides(), packageRepositoryProvider.overrideWithValue(repo)],
  );
  await tester.tap(find.byKey(const Key('nav-/packages')));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  test('total paket: jasa tanpa modal', () {
    final t = PackageTotals.of([
      RabLine.fromJson(_line('catalog', 'A', 2, 100, 150)),
      RabLine.fromJson(_line('service', 'B', 1, 999, 50)),
    ]);
    expect(t.sale, 350);
    expect(t.cost, 200);
    expect(t.margin, 150);
    expect(packageNumber(7), 'PKT-0007');
  });

  testWidgets('daftar paket → editor: qty, simpan, sync harga, bagikan', (tester) async {
    final repo = await openPackages(tester);
    const row = ValueKey('package-row-7');
    expect(inside(row, 'Paket Rumah 4 Kamera'), findsOneWidget);
    expect(inside(row, 'Rp 3.450.000'), findsOneWidget); // 4×450rb + 1.050rb + 4×150rb

    await tester.tap(find.byKey(const ValueKey('package-row-7')));
    await tester.pumpAndSettle();
    expect(find.textContaining('PKT-0007'), findsWidgets);
    expect(tester.widget<Text>(find.byKey(const Key('package-total'))).data, 'Rp 3.450.000');
    expect(inside(const Key('package-summary'), 'Rp 1.550.000'), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('package-summary')), matching: find.textContaining('44,9%')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('package-plus-0')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('package-total'))).data, 'Rp 3.900.000');
    expect(find.byKey(const Key('package-save')), findsOneWidget);
    // Bagikan dikunci sampai disimpan.
    expect(tester.widget<OutlinedButton>(find.byKey(const Key('package-share'))).onPressed, isNull);

    await tester.enterText(find.byKey(const Key('package-name')), 'Paket Rumah 5 Kamera');
    await tester.tap(find.byKey(const Key('package-save')));
    await tester.pumpAndSettle();
    expect(repo.lastSaved!.name, 'Paket Rumah 5 Kamera');
    expect(repo.lastSaved!.lines.first.quantity, 5);
    expect(find.byKey(const Key('package-save')), findsNothing);

    await tester.tap(find.byKey(const Key('package-sync')));
    await tester.pumpAndSettle();
    expect(repo.actions, ['save:7', 'sync:7']);
    expect(tester.widget<Text>(find.byKey(const Key('package-total'))).data, 'Rp 4.000.000');

    await tester.tap(find.byKey(const Key('package-share')));
    await tester.pumpAndSettle();
    expect(find.text('Bagikan paket'), findsOneWidget);
    expect(find.text('http://10.0.2.2:3000/p/pkt7'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('paket baru langsung membuka editor kosong; hapus paket', (tester) async {
    final repo = await openPackages(tester);
    await tester.tap(find.byKey(const Key('package-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-package-save')));
    await tester.pump();
    expect(find.text('Nama paket wajib diisi.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('new-package-name')), 'Paket Gudang');
    await tester.tap(find.byKey(const Key('new-package-save')));
    await tester.pumpAndSettle();
    expect(repo.actions, ['create:Paket Gudang']);
    expect(find.textContaining('Belum ada item'), findsOneWidget);

    await tester.tap(find.byKey(const Key('package-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-ok')));
    await tester.pumpAndSettle();
    expect(repo.actions.last, 'delete:9');
    expect(find.byKey(const ValueKey('package-row-9')), findsNothing);
    expect(find.byKey(const ValueKey('package-row-7')), findsOneWidget);
  });

  testWidgets('potret 800×1280: daftar lalu editor tanpa overflow', (tester) async {
    await openPackages(tester);
    tester.view.physicalSize = const Size(800, 1280);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('package-row-7')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('package-total')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dropdown bergaya: pilihan aktif ditandai centang', (tester) async {
    final finance = FakeFinanceRepository();
    await pumpApp(
      tester,
      user: admin,
      overrides: moduleOverrides(finance: finance),
    );
    await tester.tap(find.byKey(const Key('nav-/finance')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expense-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expense-category')));
    await tester.pumpAndSettle();
    expect(find.byIcon(HeroiconsOutline.check), findsNothing);
    await tester.tap(find.text('Transport').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expense-category')));
    await tester.pumpAndSettle();
    expect(find.byIcon(HeroiconsOutline.check), findsOneWidget);
    expect(find.byIcon(HeroiconsOutline.chevronDown), findsWidgets);
    expect(finance.added, isEmpty);
  });
}
