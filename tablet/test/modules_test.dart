import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocn_tablet/core/api/api_client.dart';
import 'package:ocn_tablet/core/app_update.dart';
import 'package:ocn_tablet/core/format.dart';
import 'package:ocn_tablet/features/auth/auth.dart';
import 'package:ocn_tablet/features/calendar/calendar_data.dart';
import 'package:ocn_tablet/features/catalog/catalog_data.dart';
import 'package:ocn_tablet/features/finance/finance_data.dart';
import 'package:ocn_tablet/features/projects/project_data.dart';
import 'package:ocn_tablet/features/projects/project_files_tab.dart';
import 'package:ocn_tablet/features/rab/rab_detail_data.dart' show CatalogSheet;
import 'package:ocn_tablet/features/settings/settings_screen.dart';
import 'package:ocn_tablet/features/shell/app_shell.dart' show railMetrics;
import 'package:ocn_tablet/features/stock/stock_data.dart';
import 'package:ocn_tablet/features/technician/technician_data.dart';
import 'package:ocn_tablet/widgets/common.dart' show StatStrip;
import 'package:heroicons_flutter/heroicons_flutter.dart';

import 'helpers.dart';

const admin = AppUser(id: 1, username: 'wayan', role: 'admin');
const staff = AppUser(id: 2, username: 'dewi', role: 'staff');
const tech = AppUser(id: 3, username: 'pande', role: 'technician', technicianId: 3);

// ---------------------------------------------------------------------------
// Fakes

class FakeCatalogRepository implements CatalogRepository {
  final queries = <String>[];
  int syncs = 0;

  @override
  ApiClient get api => throw UnimplementedError();

  @override
  Future<CatalogMeta> meta() async => CatalogMeta(
    supplierName: 'PT Sumber Kamera',
    sheets: const [CatalogSheet('hik', 'Hikvision'), CatalogSheet('ezviz', 'Ezviz')],
    lastSyncedAt: DateTime(2026, 11, 28, 6),
  );

  @override
  Future<CatalogPage> items(String sheetKey, String q) async {
    queries.add('$sheetKey:$q');
    final all = sheetKey == 'hik'
        ? [
            CatalogEntry.fromJson({
              'ref': 'h1',
              'code': 'DS-2CD1047',
              'name': 'Kamera IP 4MP ColorVu',
              'category': 'IP Camera',
              'supplierPrice': 700000,
              'lastPrice': 650000,
            }),
            CatalogEntry.fromJson({
              'ref': 'h2',
              'code': 'UTP-C6',
              'name': 'Kabel UTP Cat6 305m',
              'category': 'Kabel',
              'supplierPrice': 1800000,
              'metersPerRoll': 305,
            }),
          ]
        : [
            CatalogEntry.fromJson({
              'ref': 'e1',
              'code': 'C6N',
              'name': 'Ezviz C6N',
              'category': 'Wifi Cam',
              'supplierPrice': 320000,
              'lastPrice': 350000,
            }),
          ];
    final term = q.toLowerCase();
    return CatalogPage(
      items: all.where((e) => term.isEmpty || '${e.code} ${e.name}'.toLowerCase().contains(term)).toList(),
      fromSheets: false,
    );
  }

  @override
  Future<String> sync() async {
    syncs++;
    return 'Sync selesai: 3 item diperbarui.';
  }
}

class FakeCalendarRepository implements CalendarRepository {
  FakeCalendarRepository() {
    final today = dayOnly(DateTime.now());
    items = [
      CalendarEvent(
        id: 1,
        date: today,
        kind: EventKind.survey,
        title: 'Survei Ruko Darmo',
        customerName: 'Pak Budi',
        notes: 'Jam 10 pagi',
      ),
      CalendarEvent(id: 2, date: today, kind: EventKind.meeting, title: 'Meeting vendor'),
    ];
  }

  late List<CalendarEvent> items;
  final created = <EventInput>[];
  final deleted = <int>[];

  @override
  ApiClient get api => throw UnimplementedError();

  @override
  Future<List<CalendarEvent>> events(DateTimeRange range) async => items;

  @override
  Future<void> create(EventInput input) async {
    created.add(input);
    items = [
      ...items,
      CalendarEvent(id: 9, date: input.date, kind: input.kind, title: input.title, customerName: input.customerName),
    ];
  }

  @override
  Future<void> update(int id, EventInput input) async {}

  @override
  Future<void> delete(int id) async {
    deleted.add(id);
    items = items.where((e) => e.id != id).toList();
  }
}

class FakeStockRepository implements StockRepository {
  final adjustments = <String>[];

  @override
  ApiClient get api => throw UnimplementedError();

  @override
  Future<List<WarehouseItem>> warehouse() async => [
    WarehouseItem.fromJson({
      'id': 1,
      'name': 'Kamera IP 4MP',
      'unit': 'unit',
      'pricePerUnit': 700000,
      'stockQuantity': 8,
    }),
    WarehouseItem.fromJson({'id': 2, 'name': 'HDD 2TB', 'unit': 'unit', 'pricePerUnit': 900000, 'stockQuantity': 1}),
    WarehouseItem.fromJson({
      'id': 3,
      'name': 'Kabel UTP Cat6',
      'unit': 'meter',
      'pricePerUnit': 5900,
      'stockQuantity': 0,
      'purchaseUnit': 'roll',
      'unitsPerPurchase': 305,
    }),
  ];

  @override
  Future<List<Supply>> materials() async => [
    Supply.fromJson({
      'id': 11,
      'name': 'Konektor RJ45',
      'type': 'part',
      'unit': 'pcs',
      'pricePerUnit': 1500,
      'stockQuantity': 40,
      'lowStockQuantity': 20,
      'stockStatus': 'ok',
    }),
    Supply.fromJson({
      'id': 12,
      'name': 'Isolasi listrik',
      'type': 'consumable',
      'unit': 'pcs',
      'pricePerUnit': 8000,
      'stockQuantity': 2,
      'lowStockQuantity': 3,
      'stockStatus': 'low',
    }),
  ];

  @override
  Future<void> adjustMaterial(int id, int delta) async => adjustments.add('$id:$delta');
}

class FakeFinanceRepository implements FinanceRepository {
  final added = <String>[];

  @override
  ApiClient get api => throw UnimplementedError();

  @override
  Future<ProfitLoss> summary(DateTimeRange r) async => ProfitLoss.fromJson({
    'orderCount': 4,
    'grossRevenue': 86000000,
    'discounts': 1750000,
    'netRevenue': 84250000,
    'cogs': 52000000,
    'grossProfit': 32250000,
    'grossProfitPercent': 38.3,
    'operatingExpenses': 10820000,
    'netProfit': 21430000,
    'netProfitPercent': 25.4,
    'totalCashOut': 31780000,
    'expensesByCategory': {'material': 12400000, 'technician': 8450000, 'transport': 2370000},
  });

  @override
  Future<List<Expense>> expenses(DateTimeRange r) async => [
    Expense.fromJson({
      'id': 1,
      'date': '2026-11-20',
      'category': 'transport',
      'categoryName': 'Transport',
      'categoryColor': '#0284c7',
      'description': 'Bensin ke Waru',
      'amount': 150000,
      'productName': 'Klinik Sehat Waru',
    }),
    Expense.fromJson({
      'id': 2,
      'date': '2026-11-18',
      'category': 'technician',
      'categoryName': 'Upah teknisi',
      'description': 'Upah Pande',
      'amount': 750000,
      'technicianName': 'Pande',
    }),
  ];

  @override
  Future<List<ExpenseCategory>> categories() async => const [
    ExpenseCategory(key: 'material', name: 'Material'),
    ExpenseCategory(key: 'technician', name: 'Upah teknisi'),
    ExpenseCategory(key: 'transport', name: 'Transport'),
  ];

  @override
  Future<void> addExpense({
    required DateTime date,
    required String category,
    required String description,
    required int amount,
    int? projectId,
    int? technicianId,
  }) async => added.add('$category:$description:$amount');

  @override
  Future<void> deleteExpense(int id) async {}

  final reportRanges = <DateTimeRange>[];

  @override
  Future<List<ProjectReport>> projectReport(DateTimeRange r) async {
    reportRanges.add(r);
    return [
      ProjectReport.fromJson({
        'productName': 'Hotel Tunjungan — Lobby & Parkir',
        'orders': 1,
        'grossRevenue': 26426200,
        'netRevenue': 26426200,
        'totalHpp': 17480000,
        'netMargin': 8946200,
        'netMarginPercent': 33.9,
      }),
      ProjectReport.fromJson({
        'productName': 'Servis NVR Klinik',
        'orders': 1,
        'grossRevenue': 900000,
        'netRevenue': 900000,
        'totalHpp': 1100000,
        'netMargin': -200000,
        'netMarginPercent': -22.2,
      }),
    ];
  }

  @override
  Future<ExpenseReport> expenseReport(DateTimeRange r) async => ExpenseReport.fromJson({
    'total': 900000,
    'entryCount': 2,
    'categories': [
      {'category': 'technician', 'name': 'Upah teknisi', 'count': 1, 'amount': 750000, 'percent': 83},
      {'category': 'transport', 'name': 'Transport', 'color': '#0284c7', 'count': 1, 'amount': 150000, 'percent': 17},
    ],
  });

  @override
  Future<List<MonthReport>> monthly({int months = 12}) async => [
    for (var i = 0; i < 12; i++)
      MonthReport.fromJson({
        'month': '${i < 1 ? 2025 : 2026}-${(i < 1 ? 12 : i).toString().padLeft(2, '0')}',
        'orders': i,
        'netRevenue': 10000000 + i * 1000000,
        'cogs': 6000000,
        'grossProfit': 4000000 + i * 1000000,
        'operatingExpenses': 5000000,
        'netProfit': i == 3 ? -2500000 : 1000000 * i,
        'netProfitPercent': 10,
      }),
  ];

  @override
  Future<CapitalSummary> capital() async => CapitalSummary.fromJson({
    'transactions': [
      {'id': 1, 'date': '2026-01-02', 'type': 'deposit', 'amount': 50000000, 'notes': 'Modal awal'},
      {'id': 2, 'date': '2026-06-01', 'type': 'withdrawal', 'amount': 5000000, 'notes': 'Prive'},
    ],
    'summary': {
      'totalDeposit': 50000000,
      'totalWithdrawal': 5000000,
      'netCapital': 45000000,
      'salesRevenue': 120000000,
      'salesReceivable': 16426200,
      'totalExpenses': 118100000,
      'equipmentAssets': 7500000,
      'estimatedCash': 46900000,
    },
  });

  @override
  Future<void> addCapital({
    required DateTime date,
    required bool deposit,
    required int amount,
    String notes = '',
  }) async => added.add('capital:$deposit:$amount');
}

class FakeTechnicianRepository implements TechnicianRepository {
  @override
  ApiClient get api => throw UnimplementedError();

  @override
  Future<TechWork> work() async => TechWork.fromJson({
    'technician': {'id': 3, 'name': 'Pande'},
    'summary': {'projectCount': 3, 'wageTotal': 2250000, 'paidTotal': 750000, 'unpaidTotal': 1500000},
    'projects': [
      {
        'id': 9,
        'name': 'Hotel Tunjungan — Lobby & Parkir',
        'status': 'in_progress',
        'customerName': 'Hotel Tunjungan',
        'jobType': 'install',
        'description': 'Pasang 12 kamera, tarik kabel dari lobby.',
        'plannedStartDate': '2026-12-01',
        'startedAt': '2026-12-01',
        'wageAmount': 1500000,
        'paidAmount': 0,
        'unpaidAmount': 1500000,
      },
      {
        'id': 5,
        'name': 'Kantor Notaris Wulan',
        'status': 'waiting',
        'plannedStartDate': '2026-12-08',
        'wageAmount': 0,
        'paidAmount': 0,
        'unpaidAmount': 0,
      },
      {
        'id': 3,
        'name': 'Villa Pakuwon',
        'status': 'done',
        'completedAt': '2026-11-05',
        'wageAmount': 750000,
        'paidAmount': 750000,
        'unpaidAmount': 0,
      },
    ],
  });

  @override
  Future<TechProjectDetail> project(int id) async => TechProjectDetail.fromJson(id, {
    'project': {
      'crew': ['Pande', 'Komang'],
      'scope': [
        {'name': 'Kamera IP 4MP', 'quantity': 12, 'unit': 'unit'},
      ],
      'files': [],
    },
  });
}

class FakeProjectFileRepository implements ProjectFileRepository {
  @override
  ApiClient get api => throw UnimplementedError();

  @override
  Future<List<ProjectFile>> list(int projectId) async => [
    ProjectFile.fromJson({
      'id': 1,
      'filename': 'denah-lobby.pdf',
      'sizeBytes': 524288,
      'contentType': 'application/pdf',
      'createdAt': '2026-11-20T03:00:00Z',
    }),
    ProjectFile.fromJson({'id': 2, 'filename': 'foto-lokasi.jpg', 'sizeBytes': 100, 'contentType': 'image/jpeg'}),
  ];

  @override
  Future<Uint8List> bytes(String url) async => Uint8List(0);

  @override
  Future<String> download(ProjectFile f) async => '/cache/${f.filename}';
}

List<Object> moduleOverrides({
  FakeCatalogRepository? catalog,
  FakeCalendarRepository? calendar,
  FakeStockRepository? stock,
  FakeFinanceRepository? finance,
}) => [
  catalogRepositoryProvider.overrideWithValue(catalog ?? FakeCatalogRepository()),
  calendarRepositoryProvider.overrideWithValue(calendar ?? FakeCalendarRepository()),
  stockRepositoryProvider.overrideWithValue(stock ?? FakeStockRepository()),
  financeRepositoryProvider.overrideWithValue(finance ?? FakeFinanceRepository()),
  technicianRepositoryProvider.overrideWithValue(FakeTechnicianRepository()),
  projectFileRepositoryProvider.overrideWithValue(FakeProjectFileRepository()),
  businessSettingsProvider.overrideWith(
    (ref) async => {
      'invoiceBusinessName': 'OCN CCTV & Networking',
      'invoiceAddress': 'Surabaya',
      'invoicePhone': '0812',
      'defaultMarginPercent': 40,
      'salePriceRounding': 500,
      'invoiceShareTtlDays': 7,
    },
  ),
];

Future<void> go(WidgetTester tester, String path) => tapNav(tester, path);

void main() {
  group('unit', () {
    test('UpdateState: tawarkan hanya versi lebih baru & belum ditunda', () {
      const current = AppVersion(name: '0.2.0', code: 2);
      final s = UpdateState(phase: UpdatePhase.available, current: current, release: release(code: 3));
      expect(s.hasUpdate, isTrue);
      expect(s.shouldPrompt, isTrue);
      expect(s.copyWith(dismissedCode: 3).shouldPrompt, isFalse);
      expect(s.copyWith(dismissedCode: 3, mandatory: true).shouldPrompt, isTrue);
      expect(UpdateState(current: current, release: release(code: 2)).hasUpdate, isFalse);
      // Versi tidak diketahui (channel tidak ada) → tidak pernah menawarkan.
      expect(UpdateState(current: PlatformBridge.fallback, release: release(code: 9)).hasUpdate, isFalse);
    });

    test('formatBytes', () {
      expect(formatBytes(24 * 1024 * 1024), '24,0 MB');
      expect(formatBytes(2048), '2 KB');
    });

    test('kalender: tanggal proyek & agenda per hari', () {
      ProjectSummary p(String status, {String? planned, String? started, String? done}) => ProjectSummary.fromJson({
        'id': 1,
        'name': 'Proyek',
        'status': status,
        'plannedStartDate': planned,
        'startedAt': started,
        'completedAt': done,
      });
      expect(projectDate(p('waiting', planned: '2026-12-01'))?.label, 'Rencana');
      expect(projectDate(p('in_progress', planned: '2026-12-01', started: '2026-12-02'))?.label, 'Mulai');
      expect(projectDate(p('done', planned: '2026-12-01', done: '2026-12-05'))?.date, DateTime(2026, 12, 5));
      expect(projectDate(p('waiting')), isNull);

      final agenda = buildAgenda(
        [CalendarEvent(id: 1, date: DateTime(2026, 12, 1), kind: EventKind.meeting, title: 'Zeta')],
        [p('waiting', planned: '2026-12-01')],
      );
      expect(agenda[DateTime(2026, 12, 1)]!.map((a) => a.isEvent), [true, false]);
      expect(buildAgenda([], [p('waiting', planned: '2026-12-01')], filter: AgendaFilter.events), isEmpty);
    });

    test('status stok & bayar upah', () {
      expect(StockLevel.of(0, 2), StockLevel.empty);
      expect(StockLevel.of(2, 2), StockLevel.low);
      expect(StockLevel.of(3, 2), StockLevel.ok);
      TechProject tp(int wage, int paid) => TechProject.fromJson({
        'id': 1,
        'name': 'x',
        'wageAmount': wage,
        'paidAmount': paid,
        'unpaidAmount': wage - paid,
      });
      expect(tp(0, 0).payStatus, PayStatus.none);
      expect(tp(100, 100).payStatus, PayStatus.paid);
      expect(tp(100, 40).payStatus, PayStatus.partial);
      expect(tp(100, 0).payStatus, PayStatus.unpaid);
    });

    test('parseHexColor', () {
      expect(parseHexColor('#0f766e'), const Color(0xFF0F766E));
      expect(parseHexColor('salah'), isNull);
    });
  });

  group('pembaruan aplikasi', () {
    testWidgets('versi baru terdeteksi saat dibuka: dialog, tunda, titik di avatar, lalu perbarui', (tester) async {
      final updates = FakeUpdateRepository(latest: release());
      final bridge = FakeBridge();
      await pumpApp(tester, user: admin, updates: updates, bridge: bridge);

      expect(updates.checks, 1);
      expect(find.byKey(const Key('update-dialog')), findsOneWidget);
      expect(find.text('Versi baru tersedia'), findsOneWidget);
      expect(find.textContaining(RegExp(r'OCN Tablet 0\.3\.0.*terpasang 0\.2\.0')), findsOneWidget);
      expect(find.text('- Menu Katalog supplier'), findsOneWidget);

      await tester.tap(find.byKey(const Key('update-later')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('update-dialog')), findsNothing);
      expect(find.byKey(const Key('nav-update-dot')), findsOneWidget);

      // Profil menampilkan status & tombol Perbarui.
      await tester.tap(find.byKey(const Key('nav-avatar')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('profile-panel')), findsOneWidget);
      expect(find.text('OCN Tablet 0.2.0'), findsOneWidget);
      expect(find.text('Versi 0.3.0 tersedia'), findsOneWidget);
      await tester.tap(find.byKey(const Key('profile-update')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('update-dialog')), findsOneWidget);

      await tester.tap(find.byKey(const Key('update-now')));
      await tester.pumpAndSettle();
      expect(bridge.installed, ['/cache/ocn-tablet-3.apk']);
      expect(find.textContaining('layar penginstal Android'), findsOneWidget);
      expect(find.text('Pasang lagi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('belum login: tidak cek pembaruan; setelah login baru dicek', (tester) async {
      final updates = FakeUpdateRepository(latest: release());
      await pumpApp(tester, updates: updates);
      expect(updates.checks, 0);
      expect(find.byKey(const Key('update-dialog')), findsNothing);

      await tester.enterText(find.byKey(const Key('login-username')), 'wayan');
      await tester.enterText(find.byKey(const Key('login-password')), 'benar');
      await tester.tap(find.byKey(const Key('login-submit')));
      await tester.pumpAndSettle();
      expect(updates.checks, 1);
      expect(find.byKey(const Key('update-dialog')), findsOneWidget);
    });

    testWidgets('pembaruan wajib tidak bisa ditunda; izin pasang belum ada → arahkan ke pengaturan', (tester) async {
      final bridge = FakeBridge(installAllowed: false);
      await pumpApp(
        tester,
        user: staff,
        updates: FakeUpdateRepository(latest: release(), mandatory: true),
        bridge: bridge,
      );
      expect(find.text('Pembaruan wajib'), findsOneWidget);
      expect(find.byKey(const Key('update-later')), findsNothing);

      await tester.tap(find.byKey(const Key('update-now')));
      await tester.pumpAndSettle();
      expect(bridge.installed, isEmpty);
      expect(find.byKey(const Key('update-permission')), findsOneWidget);
      expect(find.textContaining('Izinkan aplikasi OCN memasang pembaruan'), findsOneWidget);
    });

    testWidgets('tidak ada versi baru: tanpa dialog; cek manual dari Pengaturan', (tester) async {
      final updates = FakeUpdateRepository();
      await pumpApp(tester, user: admin, updates: updates, overrides: moduleOverrides());
      expect(find.byKey(const Key('update-dialog')), findsNothing);
      expect(find.byKey(const Key('nav-update-dot')), findsNothing);

      await go(tester, '/settings');
      expect(tester.widget<Text>(find.byKey(const Key('settings-version'))).data, contains('0.2.0'));
      expect(find.text('Sudah versi terbaru'), findsOneWidget);

      updates.latest = release(code: 4, name: '0.4.0');
      await tester.tap(find.byKey(const Key('settings-check-update')));
      await tester.pumpAndSettle();
      expect(updates.checks, 2);
      expect(find.byKey(const Key('update-dialog')), findsOneWidget);
      expect(find.textContaining(RegExp(r'OCN Tablet 0\.4\.0.*terpasang 0\.2\.0')), findsOneWidget);
    });
  });

  testWidgets('status bar: pita gelap di atas, konten mulai di bawahnya', (tester) async {
    tester.view.padding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.resetPadding);
    await pumpApp(tester, user: admin);
    final strip = tester.getSize(find.byKey(const Key('status-bar-strip')));
    expect(strip.height, 24);
    // Logo rail & judul halaman berada di bawah pita status bar.
    expect(tester.getTopLeft(find.text('Buat RAB')).dy, greaterThan(24));
    expect(tester.getTopLeft(find.byKey(const Key('nav-/'))).dy, greaterThan(24));
  });

  testWidgets('profil: tema, pengaturan, keluar', (tester) async {
    final auth = await pumpApp(tester, user: admin, overrides: moduleOverrides());
    await tester.tap(find.byKey(const Key('nav-avatar')));
    await tester.pumpAndSettle();
    expect(find.text('wayan'), findsOneWidget);
    expect(find.text('Admin, terhubung ke 10.0.2.2'), findsOneWidget);
    final light = Theme.of(tester.element(find.byKey(const Key('profile-panel')))).brightness;
    expect(light, Brightness.light);
    await tester.tap(find.text('Gelap'));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.byKey(const Key('profile-panel')))).brightness, Brightness.dark);
    await tester.tap(find.byKey(const Key('profile-settings')));
    await tester.pumpAndSettle();
    expect(find.text('Akun, tampilan, aplikasi, dan data usaha'), findsOneWidget);
    await tester.tap(find.byKey(const Key('nav-avatar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('menu-logout')));
    await tester.pumpAndSettle();
    expect(auth.logouts, 1);
  });

  testWidgets('katalog supplier: brand, cari, salin nama, sync admin', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add('${(call.arguments as Map)['text']}');
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final catalog = FakeCatalogRepository();
    await pumpApp(
      tester,
      user: admin,
      overrides: moduleOverrides(catalog: catalog),
    );
    await go(tester, '/catalog');

    expect(find.textContaining('PT Sumber Kamera'), findsOneWidget);
    expect(find.textContaining('sinkron 28 Nov 2026'), findsOneWidget);
    expect(find.text('Kamera IP 4MP ColorVu'), findsOneWidget);
    expect(find.text('Rp 700.000'), findsOneWidget);
    expect(find.text('Naik 7,7%'), findsOneWidget); // dari 650.000
    expect(find.textContaining('1 roll berisi 305 meter'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('catalog-search')), 'kabel');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Kamera IP 4MP ColorVu'), findsNothing);
    expect(find.text('Kabel UTP Cat6 305m'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('catalog-search')), '');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const Key('catalog-sheet-ezviz')));
    await tester.pumpAndSettle();
    expect(find.text('Ezviz C6N'), findsOneWidget);
    expect(find.textContaining('Turun'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('catalog-e1')));
    await tester.pumpAndSettle();
    expect(find.text('Nama item disalin'), findsOneWidget);
    expect(copied, ['Ezviz C6N']);

    // Toast mengambang di atas app bar; tunggu hilang sebelum menekan Sync.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('Nama item disalin'), findsNothing);
    await tester.tap(find.byKey(const Key('catalog-sync')));
    await tester.pumpAndSettle();
    expect(catalog.syncs, 1);
    expect(find.text('Sync selesai: 3 item diperbarui.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('katalog: staf tidak melihat tombol Sync', (tester) async {
    await pumpApp(tester, user: staff, overrides: moduleOverrides());
    await go(tester, '/catalog');
    expect(find.byKey(const Key('catalog-sync')), findsNothing);
    expect(find.text('Kamera IP 4MP ColorVu'), findsOneWidget);
  });

  testWidgets('kalender: agenda hari ini, tambah jadwal, hapus', (tester) async {
    final cal = FakeCalendarRepository();
    await pumpApp(
      tester,
      user: admin,
      overrides: moduleOverrides(calendar: cal),
    );
    await go(tester, '/calendar');

    final now = DateTime.now();
    expect(find.text('${monthNamesLong[now.month - 1]} ${now.year}'), findsOneWidget);
    expect(find.text('2 agenda hari ini'), findsOneWidget);
    expect(find.text('2 agenda'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('calendar-selected'))).data, formatDayLong(now));
    expect(find.text('Pak Budi, Jam 10 pagi'), findsOneWidget);

    await tester.tap(find.byKey(const Key('calendar-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('event-save')));
    await tester.pumpAndSettle();
    expect(find.text('Judul wajib diisi.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('event-kind-followup')));
    await tester.enterText(find.byKey(const Key('event-title')), 'Follow-up penawaran hotel');
    await tester.enterText(find.byKey(const Key('event-customer')), 'Hotel Tunjungan');
    await tester.tap(find.byKey(const Key('event-save')));
    await tester.pumpAndSettle();
    expect(cal.created.single.kind, EventKind.followup);
    expect(cal.created.single.title, 'Follow-up penawaran hotel');
    expect(find.text('3 agenda'), findsOneWidget);

    // Filter Proyek menyembunyikan jadwal.
    await tester.tap(find.byKey(const Key('calendar-filter-projects')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pak Budi'), findsNothing);

    await tester.tap(find.byKey(const Key('calendar-next')));
    await tester.pumpAndSettle();
    final next = DateTime(now.year, now.month + 1);
    expect(find.text('${monthNamesLong[next.month - 1]} ${next.year}'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stok: gudang & perlengkapan, filter, pakai stok', (tester) async {
    final stock = FakeStockRepository();
    await pumpApp(
      tester,
      user: staff,
      overrides: moduleOverrides(stock: stock),
    );
    await go(tester, '/stock');

    expect(find.text('Kamera IP 4MP'), findsOneWidget);
    expect(find.text('1 roll berisi 305 meter'), findsOneWidget);
    expect(find.text('Rp 6.500.000'), findsOneWidget); // nilai stok 8×700rb + 1×900rb
    await tester.tap(find.byKey(const Key('stock-level-empty')));
    await tester.pumpAndSettle();
    expect(find.text('Kamera IP 4MP'), findsNothing);
    expect(find.text('Kabel UTP Cat6'), findsOneWidget);

    await tester.tap(find.byKey(const Key('stock-tab-supplies')));
    await tester.tap(find.byKey(const Key('stock-level-all')));
    await tester.pumpAndSettle();
    expect(find.text('Isolasi listrik'), findsOneWidget);
    expect(find.text('Konektor / suku cadang'), findsOneWidget);

    await tester.tap(find.byKey(const Key('supply-adjust-11')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('adjust-qty')), '5');
    await tester.pumpAndSettle();
    expect(find.textContaining('Setelah disimpan: 35 pcs'), findsOneWidget);
    await tester.tap(find.byKey(const Key('adjust-save')));
    await tester.pumpAndSettle();
    expect(stock.adjustments, ['11:-5']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keuangan: laba rugi, pengeluaran, catat pengeluaran, modal', (tester) async {
    final finance = FakeFinanceRepository();
    await pumpApp(
      tester,
      user: admin,
      overrides: moduleOverrides(finance: finance),
    );
    await go(tester, '/finance');

    expect(find.text('Rp 84.250.000'), findsWidgets);
    expect(find.text('25,4%'), findsOneWidget);
    expect(find.text('Upah teknisi'), findsOneWidget); // batang kategori
    expect(find.text('Rp 46.900.000'), findsOneWidget); // estimasi kas

    await tester.tap(find.byKey(const Key('finance-tab-expenses')));
    await tester.pumpAndSettle();
    expect(find.text('Bensin ke Waru'), findsOneWidget);
    expect(find.text('Klinik Sehat Waru'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('expense-total'))).data, 'Rp 900.000');

    await tester.tap(find.byKey(const Key('expense-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expense-category')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transport').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('expense-desc')), 'Parkir');
    await tester.enterText(find.byKey(const Key('expense-amount')), '15000');
    await tester.tap(find.byKey(const Key('expense-save')));
    await tester.pumpAndSettle();
    expect(finance.added, ['transport:Parkir:15000']);

    await tester.tap(find.byKey(const Key('finance-tab-capital')));
    await tester.pumpAndSettle();
    expect(find.text('Modal awal'), findsOneWidget);
    expect(find.text('Rp 50.000.000'), findsWidgets);
    expect(find.byKey(const Key('capital-add')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('teknisi: beranda, proyek saya, upah', (tester) async {
    await pumpApp(tester, user: tech, overrides: moduleOverrides());
    expect(find.text('Halo, Pande'), findsOneWidget);
    expect(find.text('Rp 1.500.000'), findsWidgets);
    expect(find.text('Hotel Tunjungan — Lobby & Parkir'), findsOneWidget);
    expect(find.text('Villa Pakuwon'), findsNothing); // selesai tidak di beranda

    await tester.tap(find.byKey(const ValueKey('tech-project-9')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tech-detail-9')), findsOneWidget);
    expect(find.text('Pasang 12 kamera, tarik kabel dari lobby.'), findsOneWidget);
    expect(find.text('Belum dibayar'), findsWidgets);

    await go(tester, '/wages');
    expect(find.text('Villa Pakuwon'), findsOneWidget);
    expect(find.text('Sudah dibayar'), findsWidgets);
    expect(find.text('Kantor Notaris Wulan'), findsNothing); // tanpa upah
    expect(tester.takeException(), isNull);
  });

  testWidgets('pengaturan: usaha (admin bisa ubah), staf hanya lihat', (tester) async {
    await pumpApp(tester, user: staff, overrides: moduleOverrides());
    await go(tester, '/settings');
    expect(find.text('dewi'), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings-business')));
    await tester.pumpAndSettle();
    expect(find.text('OCN CCTV & Networking'), findsOneWidget);
    expect(find.text('Hanya admin yang bisa mengubah pengaturan usaha.'), findsOneWidget);
    expect(find.byKey(const Key('biz-save')), findsNothing);
  });

  testWidgets('proyek: tab File menampilkan foto & dokumen, buka PDF', (tester) async {
    final bridge = FakeBridge();
    await pumpApp(tester, user: admin, bridge: bridge, overrides: moduleOverrides());
    await go(tester, '/projects');
    await tester.tap(find.byKey(const ValueKey('project-row-9')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('project-tab-files')));
    await tester.pumpAndSettle();
    expect(find.text('1 foto'), findsOneWidget);
    expect(find.text('denah-lobby.pdf'), findsOneWidget);
    await tapVisible(tester, find.text('Buka'));
    await tester.pumpAndSettle();
    expect(bridge.opened, ['/cache/denah-lobby.pdf']);
  });

  testWidgets('potret 800×1280: semua layar baru tanpa overflow', (tester) async {
    await pumpApp(tester, user: admin, overrides: moduleOverrides());
    tester.view.physicalSize = const Size(800, 1280);
    await tester.pumpAndSettle();
    for (final path in ['/catalog', '/calendar', '/stock', '/finance', '/settings']) {
      await go(tester, path);
      expect(tester.takeException(), isNull, reason: path);
    }
    await go(tester, '/finance');
    await tester.tap(find.byKey(const Key('finance-tab-expenses')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('finance-tab-capital')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'keuangan');
    await go(tester, '/stock');
    await tester.tap(find.byKey(const Key('stock-tab-supplies')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'perlengkapan');
    await go(tester, '/settings');
    await tester.tap(find.byKey(const Key('settings-business')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('potret 800×1280: layar teknisi tanpa overflow', (tester) async {
    await pumpApp(tester, user: tech, overrides: moduleOverrides());
    tester.view.physicalSize = const Size(800, 1280);
    await tester.pumpAndSettle();
    await go(tester, '/projects');
    await tester.tap(find.byKey(const ValueKey('tech-project-9')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('header-back')), findsOneWidget);
    await go(tester, '/wages');
    expect(tester.takeException(), isNull);
  });

  testWidgets('angka statistik satu baris sejajar dan sama tinggi', (tester) async {
    /// Posisi atas dan tinggi tiap angka di kartu ringkasan pertama, dikelompokkan per baris.
    void sejajar(int perRow) {
      final strip = find.byType(StatStrip).first;
      final items = tester.widget<StatStrip>(strip).items;
      expect(items.length, greaterThan(1));
      for (var i = 0; i < items.length; i += perRow) {
        final rects = [
          for (final s in items.skip(i).take(perRow))
            tester.getRect(find.descendant(of: strip, matching: find.text(s.label)).first),
        ];
        expect({for (final r in rects) r.top}, hasLength(1));
        expect({for (final r in rects) r.height}, hasLength(1));
      }
    }

    await pumpApp(tester, user: admin, overrides: moduleOverrides());
    await go(tester, '/sales');
    sejajar(4);
    await go(tester, '/stock');
    sejajar(tester.widget<StatStrip>(find.byType(StatStrip).first).items.length);

    tester.view.physicalSize = const Size(800, 1280);
    await go(tester, '/sales');
    sejajar(2);
    expect(tester.takeException(), isNull);
  });

  test('rail: ukuran menyesuaikan tinggi layar', () {
    // Landscape 1280×800 − status bar 24 − tombol navigasi 48 → 728 px, 7 menu + Lainnya.
    final m = railMetrics(728, 8);
    expect(m.fits, isTrue);
    expect(m.tight, isFalse);
    expect(m.itemHeight, closeTo(72, 0.1));
    final small = railMetrics(600, 10);
    expect(small.fits, isTrue);
    expect(small.tight, isTrue);
    expect(railMetrics(400, 10).fits, isFalse); // layar sangat pendek: baru boleh scroll
  });

  testWidgets('rail kiri muat tanpa scroll di landscape dengan status & navigation bar', (tester) async {
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
    addTearDown(tester.view.resetPadding);
    await pumpApp(tester, user: admin, overrides: moduleOverrides());
    expect(find.byKey(const Key('nav-scroll')), findsNothing);
    final avatar = tester.getRect(find.byKey(const Key('nav-avatar')));
    expect(avatar.bottom, lessThanOrEqualTo(800 - 48));
    for (final path in ['/', '/projects', '/finance', 'more']) {
      expect(tester.getRect(find.byKey(Key('nav-$path'))).bottom, lessThanOrEqualTo(800 - 48), reason: path);
    }
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(1280, 800), Size(800, 1280), Size(960, 480)]) {
    testWidgets('panel Lainnya ${size.width.toInt()}×${size.height.toInt()}: di dalam layar, pindah halaman, tombol menyala', (
      tester,
    ) async {
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
      addTearDown(tester.view.resetPadding);
      await pumpApp(tester, user: admin, overrides: moduleOverrides());
      final more = find.byKey(const Key('nav-more'));
      expect(find.descendant(of: more, matching: find.text('Lainnya')), findsOneWidget);
      expect(find.byKey(const Key('nav-/catalog')), findsNothing);
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      await tester.ensureVisible(more);
      await tester.pumpAndSettle();

      await tester.tap(more);
      await tester.pumpAndSettle();
      final panel = tester.getRect(find.byKey(const Key('more-panel')));
      expect(panel.left, greaterThanOrEqualTo(96));
      expect(panel.top, greaterThanOrEqualTo(24));
      expect(panel.right, lessThanOrEqualTo(size.width));
      expect(panel.bottom, lessThanOrEqualTo(size.height - 48));
      for (final path in ['/packages', '/catalog', '/access', '/system-projects', '/server', '/settings']) {
        expect(find.byKey(Key('nav-$path')), findsOneWidget, reason: path);
      }
      expect(tester.takeException(), isNull);

      // Ketuk di luar panel menutupnya tanpa pindah halaman.
      await tester.tapAt(Offset(size.width - 8, 60));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('more-panel')), findsNothing);
      expect(find.descendant(of: more, matching: find.text('Lainnya')), findsOneWidget);
      if (size.height < 800) return; // halaman isi tidak dirancang untuk layar sependek ini

      await go(tester, '/catalog');
      expect(find.byKey(const Key('more-panel')), findsNothing);
      expect(find.descendant(of: more, matching: find.text('Katalog')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('keuangan → laporan: rentang, laba rugi, per proyek, pengeluaran, tren', (tester) async {
    final finance = FakeFinanceRepository();
    await pumpApp(
      tester,
      user: admin,
      overrides: moduleOverrides(finance: finance),
    );
    await go(tester, '/finance');
    await tester.tap(find.byKey(const Key('finance-tab-report')));
    await tester.pumpAndSettle();
    expect(find.text('Laporan per rentang tanggal'), findsOneWidget);
    expect(find.byKey(const Key('finance-prev')), findsNothing);
    expect(find.byKey(const Key('report-pl')), findsOneWidget);
    expect(find.text('Rp 21.430.000'), findsWidgets);

    await tester.tap(find.byKey(const Key('report-view-projects')));
    await tester.pumpAndSettle();
    expect(find.text('Hotel Tunjungan — Lobby & Parkir'), findsWidgets);
    expect(find.text('-Rp 200.000'), findsWidgets);

    await tester.tap(find.byKey(const Key('report-preset-thisYear')));
    await tester.pumpAndSettle();
    expect(finance.reportRanges.last.start, DateTime(DateTime.now().year));

    await tester.tap(find.byKey(const Key('report-view-expenses')));
    await tester.pumpAndSettle();
    expect(find.text('Upah teknisi, 1 catatan'), findsOneWidget);
    expect(find.textContaining('83%'), findsWidgets);

    await tester.tap(find.byKey(const Key('report-view-monthly')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('report-monthly')), findsOneWidget);
    expect(find.text('-Rp 2.500.000'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(800, 1280);
    await tester.pumpAndSettle();
    for (final v in ['pl', 'projects', 'expenses', 'monthly']) {
      await tester.tap(find.byKey(Key('report-view-$v')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: v);
    }
  });
}
