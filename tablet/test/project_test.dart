import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocn_tablet/features/auth/auth.dart';
import 'package:ocn_tablet/features/projects/project_data.dart';

import 'helpers.dart';

const admin = AppUser(id: 1, username: 'wayan', role: 'admin');
const staff = AppUser(id: 2, username: 'dewi', role: 'staff');

Future<void> openProjects(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('nav-/projects')));
  await tester.pumpAndSettle();
}

Future<void> openProject9(WidgetTester tester) async {
  await openProjects(tester);
  await tester.tap(find.byKey(const ValueKey('project-row-9')));
  await tester.pumpAndSettle();
}

void main() {
  group('model proyek', () {
    test('status & filter', () {
      expect(ProjectStatus.parse('active'), ProjectStatus.inProgress);
      expect(ProjectStatus.parse('discontinued'), ProjectStatus.done);
      expect(ProjectStatus.parse('draft'), ProjectStatus.waiting);
      expect(ProjectFilter.waiting.accepts(ProjectStatus.pending), isTrue);
      expect(ProjectFilter.inProgress.accepts(ProjectStatus.waiting), isFalse);
    });

    test('urutan: berjalan, menunggu, selesai', () {
      final list = sortProjects([
        ProjectSummary.fromJson(const {'id': 1, 'name': 'a', 'status': 'done'}),
        ProjectSummary.fromJson(const {'id': 2, 'name': 'b', 'status': 'waiting'}),
        ProjectSummary.fromJson(const {'id': 3, 'name': 'c', 'status': 'in_progress'}),
        ProjectSummary.fromJson(const {'id': 4, 'name': 'd', 'status': 'in_progress'}),
      ]);
      expect(list.map((p) => p.id), [4, 3, 2, 1]);
    });

    test('detail dari JSON server & body simpan item', () {
      final p = ProjectDetail.fromJson(projectJson());
      expect(p.hasRab, isTrue);
      expect(p.rabLines[1].omitted, isTrue);
      expect(p.rabLines[2].reduced, isTrue);
      expect(p.rabLines[0].withQuantity(99).quantity, 12); // tidak boleh melebihi RAB
      expect(p.finance.marginPercent!.toStringAsFixed(1), '17.4');
      expect(p.subtitle, 'Hotel Tunjungan · Pasang baru · mulai 1 Des 2026');
      final body = itemsBody([p.rabLines[0].withQuantity(10), ...p.rabLines.skip(1)], p.extraLines);
      expect(body['adjustments'], [
        {'customOrderLineId': 11, 'quantity': 10},
        {'customOrderLineId': 12, 'quantity': 0},
        {'customOrderLineId': 13, 'quantity': 280},
      ]);
      expect((body['lines'] as List).single, containsPair('name', 'Bracket tiang besi'));
      expect(ProjectDetail.fromJson(const {'id': 1, 'name': 'x'}).finance.marginPercent, isNull);
    });
  });

  testWidgets('daftar: filter Berjalan bawaan, cari, lalu detail Info', (tester) async {
    await pumpApp(tester, user: admin);
    await openProjects(tester);

    expect(find.text('3 proyek · 1 berjalan'), findsOneWidget);
    expect(find.text('Pilih proyek di sebelah kiri'), findsOneWidget);
    expect(find.byKey(const ValueKey('project-row-9')), findsOneWidget);
    expect(find.byKey(const ValueKey('project-row-5')), findsNothing);
    expect(find.text('26,4 jt'), findsOneWidget);

    await tester.tap(find.byKey(const Key('project-filter-all')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('project-row-5')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('project-search')), 'pakuwon');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('project-row-3')), findsOneWidget);
    expect(find.byKey(const ValueKey('project-row-9')), findsNothing);
    await tester.enterText(find.byKey(const Key('project-search')), '');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('project-row-9')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('project-title')), findsOneWidget);
    expect(find.text('26.426.200'), findsOneWidget);
    expect(find.text('4.596.200'), findsOneWidget);
    expect(find.text('Dibatalkan'), findsOneWidget);
    expect(find.text('Dikurangi'), findsOneWidget);
    expect(find.text('305 → 280 meter'), findsOneWidget);
    expect(find.text('Tambahan'), findsOneWidget);
    expect(find.text('Pande Made, Komang Ari'), findsOneWidget);
    expect(find.text('Rp 10.000.000'), findsOneWidget);
    expect(find.byKey(const Key('project-complete')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Item: kurangi qty RAB, batas qty RAB, tambah item lalu simpan', (tester) async {
    final repo = FakeProjectRepository();
    await pumpApp(tester, user: admin, projects: repo);
    await openProject9(tester);
    await tester.tap(find.byKey(const Key('project-tab-items')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('plus-rab-0')));
    await tester.pump();
    expect(find.textContaining('tidak bisa melebihi RAB (12)'), findsOneWidget);
    expect(find.byKey(const Key('items-dirty')), findsNothing);

    await tester.tap(find.byKey(const Key('minus-rab-0')));
    await tester.pump();
    expect(find.byKey(const Key('items-dirty')), findsOneWidget);
    expect(find.text('11.550.000'), findsOneWidget); // 11 × 1.050.000

    await tester.tap(find.byKey(const Key('extras-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick-src-service')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-svc-7')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('extras-done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('extra-1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('items-save')));
    await tester.pumpAndSettle();
    expect(repo.savedItems, hasLength(1));
    expect(repo.savedItems.single['adjustments'], contains(equals({'customOrderLineId': 11, 'quantity': 11})));
    expect((repo.savedItems.single['lines'] as List).map((l) => (l as Map)['name']), [
      'Bracket tiang besi',
      'Jasa pasang kamera outdoor',
    ]);
    expect(find.byKey(const Key('items-dirty')), findsNothing);
    expect(find.text('Item proyek disimpan'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Revenue: ringkasan laba dan atur upah bagi rata', (tester) async {
    final repo = FakeProjectRepository();
    await pumpApp(tester, user: admin, projects: repo);
    await openProject9(tester);
    await tester.tap(find.byKey(const Key('project-tab-revenue')));
    await tester.pumpAndSettle();

    expect(find.text('Rp 26.426.200'), findsOneWidget);
    expect(find.text('Rp 4.596.200 · 17,4%'), findsOneWidget);
    expect(find.text('- 17.480.000'), findsOneWidget);

    await tester.tap(find.byKey(const Key('wages-edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wage-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wage-tech-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gede Putra').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wage-split')));
    await tester.pump();
    expect(find.text('Rp 4.200.000'), findsWidgets);
    await tester.tap(find.byKey(const Key('wage-save')));
    await tester.pumpAndSettle();

    expect(repo.savedWages.single.map((w) => (w.technicianId, w.amount)), [(3, 1400000), (4, 1400000), (5, 1400000)]);
    expect(find.textContaining('Gede Putra'), findsOneWidget);
  });

  testWidgets('staf bisa lihat tapi tidak bisa ubah item / upah / info', (tester) async {
    await pumpApp(tester, user: staff);
    await openProject9(tester);
    expect(find.byKey(const Key('project-edit')), findsNothing);
    expect(find.byKey(const Key('project-add')), findsNothing);
    await tester.tap(find.byKey(const Key('project-tab-items')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('minus-rab-0')), findsNothing);
    expect(find.byKey(const Key('extras-add')), findsNothing);
    expect(find.text('Hanya admin yang bisa mengubah item proyek.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('project-tab-revenue')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wages-edit')), findsNothing);
  });

  testWidgets('mulai proyek yang menunggu', (tester) async {
    final repo = FakeProjectRepository();
    await pumpApp(tester, user: admin, projects: repo);
    await openProjects(tester);
    await tester.tap(find.byKey(const Key('project-filter-waiting')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('project-row-5')));
    await tester.pumpAndSettle();

    expect(find.text('Rencana mulai 1 Des 2026'), findsOneWidget);
    await tester.tap(find.byKey(const Key('project-start')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-ok')));
    await tester.pumpAndSettle();
    expect(repo.actions, ['start']);
    expect(find.text('Proyek dimulai'), findsOneWidget);
    expect(find.byKey(const Key('project-complete')), findsOneWidget);
  });

  testWidgets('Tambah Proyek membuka detail proyek baru', (tester) async {
    final repo = FakeProjectRepository();
    await pumpApp(tester, user: admin, projects: repo);
    await openProjects(tester);
    await tester.tap(find.byKey(const Key('project-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('project-form-submit')));
    await tester.pump();
    expect(find.text('Nama proyek wajib diisi.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('project-form-name')), 'Servis CCTV Gudang');
    await tester.enterText(find.byKey(const Key('project-form-customer')), 'PT Sinar');
    await tester.tap(find.byKey(const Key('project-form-submit')));
    await tester.pumpAndSettle();
    expect(repo.actions, ['create']);
    expect(tester.widget<Text>(find.byKey(const Key('project-title'))).data, 'Servis CCTV Gudang');
    expect(find.textContaining('belum terkait RAB'), findsOneWidget);
  });

  testWidgets('potret 800×1280: daftar lalu detail penuh dengan tombol kembali', (tester) async {
    await pumpApp(tester, user: admin);
    tester.view.physicalSize = const Size(800, 1280);
    await tester.pumpAndSettle();
    await openProjects(tester);
    expect(find.text('Pilih proyek di sebelah kiri'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('project-row-9')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('project-search')), findsNothing);
    for (final tab in ['items', 'revenue', 'info']) {
      await tester.tap(find.byKey(Key('project-tab-$tab')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('project-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('project-search')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('RAB yang sudah Deal: "Buka proyek" membuka proyeknya', (tester) async {
    await pumpApp(
      tester,
      user: admin,
      rab: FakeRabRepository(detail: rabDetailJson(status: 'deal')),
    );
    await tester.tap(find.byKey(const Key('nav-/rab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rab-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buka proyek'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('project-title')), findsOneWidget);
    expect(find.text('305 → 280 meter'), findsOneWidget);
  });

  testWidgets('memutar tablet saat ada perubahan item tidak menghapus draf', (tester) async {
    await pumpApp(tester, user: admin);
    await openProject9(tester);
    await tester.tap(find.byKey(const Key('project-tab-items')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('minus-rab-0')));
    await tester.pump();
    tester.view.physicalSize = const Size(800, 1280);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('items-dirty')), findsOneWidget);
    expect(find.text('11.550.000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
