import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:ocn_tablet/app.dart';
import 'package:ocn_tablet/core/app_update.dart';
import 'package:ocn_tablet/core/api/api_client.dart';
import 'package:ocn_tablet/widgets/toast.dart';
import 'package:ocn_tablet/features/auth/auth.dart';
import 'package:ocn_tablet/features/dashboard/dashboard_data.dart';
import 'package:ocn_tablet/features/projects/project_data.dart';
import 'package:ocn_tablet/features/rab/rab_data.dart';
import 'package:ocn_tablet/features/sales/sales_data.dart';
import 'package:ocn_tablet/features/rab/rab_detail_data.dart';
import 'package:ocn_tablet/features/receipts/receipt_data.dart';

/// Gulir sampai [target] terlihat, lalu ketuk.
Future<void> tapVisible(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
}

/// Teks di dalam widget berkunci [key].
Finder inside(Key key, String text) => find.descendant(of: find.byKey(key), matching: find.text(text));

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.current});

  AppUser? current;
  int logouts = 0;

  @override
  Future<AppUser?> me() async => current;

  @override
  Future<AppUser> login(String username, String password) async {
    if (password != 'benar') throw ApiException('Username atau password salah', statusCode: 401);
    return current = AppUser(id: 1, username: username, role: username == 'pande' ? 'technician' : 'admin');
  }

  @override
  Future<void> logout() async {
    logouts++;
    current = null;
  }
}

final dashboardJson = <String, dynamic>{
  'range': {'from': '2026-11-01', 'to': '2026-11-28'},
  'pl': {'netRevenue': 84250000, 'netProfit': 21430000, 'netProfitPercent': 25.4, 'totalCashOut': 31780000},
  'vsPrev': {'netRevenue': 12, 'netProfit': 4, 'totalCashOut': -6},
  'capital': {'estimatedCash': 46900000},
  'inventory': {'productsActive': 6, 'productsWaiting': 3, 'productsDone': 14},
  'topProducts': [
    {'productName': 'Klinik Sehat Waru', 'netRevenue': 3250000, 'margin': 1430000},
    {'productName': 'Gudang Margomulyo', 'netRevenue': 21900000, 'margin': 2190000},
  ],
  'expensesByCategory': [
    {'name': 'Material', 'amount': 12400000, 'percent': 100, 'color': '#0f766e'},
    {'name': 'Upah teknisi', 'amount': 8450000, 'percent': 68, 'color': '#047857'},
  ],
  'lowMaterials': [
    {'name': 'Kabel UTP Cat6 outdoor', 'stockQuantity': 40, 'unit': 'm', 'stockStatus': 'low'},
    {'name': 'Konektor RJ45', 'stockQuantity': 0, 'unit': 'pcs', 'stockStatus': 'empty'},
  ],
  'lowPackaging': <Object>[],
};

List<RabOrder> rabOrders() => [
  for (final (id, title, customer, status, job, total) in [
    (1, 'Lobby & Parkir', 'Hotel Tunjungan', 'draft', 'install', 26420000),
    (2, 'Kantor lantai 2', 'Kantor Notaris Wulan', 'deal', 'install', 11480000),
    (3, 'Servis NVR & ganti HDD', 'Klinik Sehat Waru', 'sent', 'maintenance', 3250000),
    (4, 'Ruko 2 lantai', 'Ruko Darmo Permai', 'deal', 'install', 14800000),
    (5, 'Rumah tinggal', 'Bu Rina — Citraland', 'lost', 'install', 4150000),
  ])
    RabOrder.fromJson({
      'id': id,
      'date': '2026-11-${(25 - id).toString().padLeft(2, '0')}',
      'title': title,
      'customerName': customer,
      'status': status,
      'jobType': job,
      'totalSale': total,
      'lines': [
        {'lineType': 'catalog', 'name': 'Kamera IP', 'quantity': 4},
      ],
    }),
];

/// RAB #1 seperti desain T1 (tanpa kabel & jasa, supaya bisa ditambah di test).
Map<String, dynamic> rabDetailJson({String status = 'draft', List<Map<String, dynamic>>? lines}) => {
  'id': 1,
  'date': '2026-11-24',
  'title': 'Lobby & Parkir',
  'customerName': 'Hotel Tunjungan',
  'notes': '',
  'status': status,
  'jobType': 'install',
  'consumableLotSale': 50000,
  'projectId': status == 'deal' ? 9 : null,
  'project': status == 'deal' ? {'id': 9, 'name': 'Lobby & Parkir', 'status': 'waiting'} : null,
  'lines':
      lines ??
      [
        {
          'lineType': 'catalog',
          'catalogItemId': 101,
          'name': 'Kamera IP 4MP ColorVu',
          'code': 'DS-2CD1047',
          'unit': 'unit',
          'quantity': 12,
          'costPrice': 700000,
          'salePrice': 1050000,
        },
        {
          'lineType': 'catalog',
          'catalogItemId': 102,
          'name': 'NVR 16 Channel PoE',
          'unit': 'unit',
          'quantity': 1,
          'costPrice': 2600000,
          'salePrice': 3900000,
        },
      ],
};

class FakeRabRepository implements RabRepository {
  JobType? createdJobType;

  FakeRabRepository({Map<String, dynamic>? detail}) : detail = RabDetail.fromJson(detail ?? rabDetailJson());

  RabDetail detail;
  final saved = <RabDetail>[];
  final actions = <String>[];
  Object? failSave;
  int created = 0;

  @override
  ApiClient get api => throw UnimplementedError();

  @override
  Future<RabDetail> fetch(int id) async => detail;

  @override
  Future<void> save(RabDetail d) async {
    await Future<void>.delayed(const Duration(milliseconds: 10));
    if (failSave != null) throw failSave!;
    saved.add(d);
    detail = d;
  }

  RabDetail _status(String s) => detail = RabDetail.fromJson({...rabDetailJson(status: s), 'lines': const []});

  @override
  Future<RabDetail> markSent(int id) async => _status((actions..add('sent')).last);

  @override
  Future<RabDetail> markDeal(int id) async => _status((actions..add('deal')).last);

  @override
  Future<RabDetail> markLost(int id) async => _status((actions..add('lost')).last);

  @override
  Future<ShareLink> share(int id) async {
    actions.add('share');
    return ShareLink(path: '/q/tok123', expiresAt: DateTime(2026, 12, 8));
  }

  @override
  Future<int> create({
    required DateTime date,
    required String customerName,
    required String title,
    required JobType jobType,
    String notes = '',
  }) async {
    created++;
    createdJobType = jobType;
    detail = RabDetail.fromJson({
      ...rabDetailJson(lines: const []),
      'id': 1,
      'customerName': customerName,
      'title': title,
      'jobType': jobType.name,
    });
    return 1;
  }

  @override
  Future<RabQuote> quote(int id) async => RabQuote.fromJson({
    'quoteNumber': 'RAB-0001',
    'date': '2026-11-24',
    'customerName': detail.customerName,
    'title': detail.title,
    'notes': '12 kamera IP 4MP ColorVu — gambar berwarna di malam hari.',
    'jobTypeLabel': 'Pasang baru',
    'total': detail.totals.sale,
    'business': {'name': 'OCN Networks'},
    'items': [
      for (final l in detail.lines)
        {'name': l.name, 'lineType': l.lineType.name, 'quantity': l.quantity, 'unit': l.unit, 'amount': l.amount},
      {
        'name': lotName,
        'lineType': 'catalog',
        'section': 'lot',
        'quantity': 1,
        'unit': 'Lot',
        'amount': detail.lotSale,
      },
    ],
  });

  @override
  Future<List<CatalogItem>> searchCatalog(String q, {String sheetKey = ''}) async => [
    CatalogItem.fromJson(const {
      'id': 201,
      'code': 'UTP-C6-OUT',
      'name': 'Kabel UTP Cat6 outdoor',
      'unit': 'roll',
      'supplierPrice': 2745000,
      'sheetLabel': 'VENTION',
      'metersPerRoll': 305,
      'pricePerMeter': 9000,
    }),
    CatalogItem.fromJson(const {
      'id': 101,
      'code': 'DS-2CD1047',
      'name': 'Kamera IP 4MP ColorVu',
      'unit': 'unit',
      'supplierPrice': 700000,
      'sheetLabel': 'HIKVISION IP CAMERA PART 1',
    }),
  ].where((i) => i.name.toLowerCase().contains(q.toLowerCase()) || sheetKey.isNotEmpty).toList();

  @override
  Future<List<CatalogSheet>> catalogSheets() async => const [CatalogSheet('vention', 'VENTION')];

  @override
  Future<List<StockItem>> stockItems() async => [
    StockItem.fromJson(const {
      'id': 5,
      'name': 'Adaptor 12V 2A',
      'unit': 'pcs',
      'pricePerUnit': 35000,
      'stockQuantity': 3,
    }),
  ];

  @override
  Future<List<ServiceItem>> services() async => [
    ServiceItem.fromJson(const {'id': 7, 'name': 'Jasa pasang kamera outdoor', 'unit': 'titik', 'salePrice': 350000}),
  ];

  @override
  Future<PricingSettings> pricing() async => const PricingSettings(marginPercent: 40, rounding: 500);
}

/// Proyek #9 dari RAB #1 (seperti desain K5–K7).
Map<String, dynamic> projectJson({int id = 9, String status = 'in_progress'}) => {
  'id': id,
  'name': 'Hotel Tunjungan — Lobby & Parkir',
  'customerName': 'Hotel Tunjungan',
  'description': null,
  'status': status,
  'jobType': 'install',
  'plannedStartDate': '2026-12-01',
  'startedAt': status == 'in_progress' || status == 'done' ? '2026-12-01' : null,
  'completedAt': status == 'done' ? '2026-12-05' : null,
  'rab': {
    'id': 1,
    'customerName': 'Hotel Tunjungan',
    'notes': null,
    'lines': [
      {
        'id': 11,
        'lineType': 'catalog',
        'name': 'Kamera IP 4MP ColorVu',
        'unit': 'unit',
        'quantity': 12,
        'originalQuantity': 12,
        'costPrice': 780000,
        'salePrice': 1050000,
      },
      {
        'id': 12,
        'lineType': 'catalog',
        'name': 'Kamera PTZ 4MP',
        'unit': 'unit',
        'quantity': 0,
        'originalQuantity': 1,
        'costPrice': 4000000,
        'salePrice': 6900000,
      },
      {
        'id': 13,
        'lineType': 'catalog',
        'name': 'Kabel UTP Cat6 outdoor',
        'unit': 'meter',
        'quantity': 280,
        'originalQuantity': 305,
        'costPrice': 6200,
        'salePrice': 9000,
      },
      {
        'id': 14,
        'lineType': 'service',
        'name': 'Jasa pasang kamera outdoor',
        'unit': 'titik',
        'quantity': 12,
        'originalQuantity': 12,
        'costPrice': 0,
        'salePrice': 350000,
      },
    ],
  },
  'extraLines': [
    {
      'lineType': 'catalog',
      'name': 'Bracket tiang besi',
      'unit': 'pcs',
      'quantity': 4,
      'costPrice': 50000,
      'salePrice': 85000,
      'source': 'extra',
    },
  ],
  'wages': [
    {'technicianId': 3, 'name': 'Pande Made', 'amount': 2100000},
    {'technicianId': 4, 'name': 'Komang Ari', 'amount': 2100000},
  ],
  'projectExpenses': [
    {'description': 'Bensin & makan lapangan', 'amount': 150000, 'allocatedAmount': 150000},
  ],
  'downPaymentTotal': 10000000,
  'downPayments': [
    {
      'id': 41,
      'date': '2026-11-20',
      'amount': 6000000,
      'method': 'transfer',
      'notes': 'BCA',
      'receipt': {'id': 51, 'number': 'KWT/2611/0001'},
    },
    // DP lama (sebelum fitur kwitansi): belum punya kwitansi.
    {'id': 42, 'date': '2026-11-25', 'amount': 4000000, 'method': 'cash', 'notes': null, 'receipt': null},
  ],
  'finance': {
    'goodsSale': 22226200,
    'goodsCost': 17480000,
    'serviceSale': 4200000,
    'materialCost': 0,
    'lotSale': 50000,
    'netService': 4200000,
    'grossRevenue': 26426200,
    'discountAmount': 0,
    'revenue': 26426200,
    'wageTotal': 4200000,
    'expenseTotal': 150000,
    'profit': 4596200,
  },
};

String ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class FakeProjectRepository implements ProjectRepository {
  FakeProjectRepository() {
    _projects[9] = {...projectJson(), 'hasSale': true};
    _projects[5] = {
      ...projectJson(id: 5, status: 'waiting'),
      'name': 'Kantor Notaris Wulan',
      'customerName': 'Notaris Wulan',
      'rab': null,
      'extraLines': const <Object>[],
      'wages': const <Object>[],
      'downPayments': const <Object>[],
      'downPaymentTotal': 0,
      'finance': {'revenue': 11480000},
    };
    _projects[3] = {
      ...projectJson(id: 3, status: 'done'),
      'name': 'Villa Pakuwon',
      'customerName': 'Bu Sinta',
      'rab': null,
      'extraLines': const <Object>[],
    };
  }

  final _projects = <int, Map<String, dynamic>>{};
  final actions = <String>[];
  final savedItems = <Map<String, dynamic>>[];
  final savedWages = <List<Wage>>[];

  @override
  ApiClient get api => throw UnimplementedError();

  @override
  Future<List<ProjectSummary>> list() async => sortProjects([
    for (final j in _projects.values)
      ProjectSummary.fromJson({...j, 'revenue': (j['finance'] as Map?)?['revenue'] ?? 0}),
  ]);

  @override
  Future<ProjectDetail> fetch(int id) async {
    final j = _projects[id];
    if (j == null) throw ApiException('Proyek tidak ditemukan', statusCode: 404);
    return ProjectDetail.fromJson(j);
  }

  @override
  Future<int> create({
    required String name,
    required String customerName,
    required JobType jobType,
    String description = '',
  }) async {
    actions.add('create');
    _projects[20] = {
      ...projectJson(id: 20, status: 'waiting'),
      'name': name,
      'customerName': customerName,
      'rab': null,
      'extraLines': const <Object>[],
      'wages': const <Object>[],
      'plannedStartDate': null,
      'finance': null,
    };
    return 20;
  }

  @override
  Future<void> updateInfo(
    int id, {
    required String name,
    required String customerName,
    required JobType? jobType,
    required String description,
  }) async {
    actions.add('info');
    _projects[id] = {..._projects[id]!, 'name': name, 'customerName': customerName, 'description': description};
  }

  @override
  Future<void> schedule(int id, DateTime? date) async {
    actions.add('schedule');
    _projects[id] = {..._projects[id]!, 'plannedStartDate': date == null ? null : ymd(date)};
  }

  @override
  Future<void> start(int id, DateTime date) async {
    actions.add('start');
    _projects[id] = {..._projects[id]!, 'status': 'in_progress', 'startedAt': ymd(date)};
  }

  @override
  Future<void> complete(int id, DateTime date) async {
    actions.add('complete');
    _projects[id] = {..._projects[id]!, 'status': 'done', 'completedAt': ymd(date)};
  }

  @override
  Future<void> saveItems(int id, List<ProjectRabLine> rab, List<RabLine> extras) async {
    final body = itemsBody(rab, extras);
    savedItems.add(body);
    final j = _projects[id]!;
    final rabJson = j['rab'] as Map<String, dynamic>?;
    _projects[id] = {
      ...j,
      if (rabJson != null)
        'rab': {
          ...rabJson,
          'lines': [
            for (final l in rab)
              {...l.line.toJson(), 'id': l.id, 'quantity': l.quantity, 'originalQuantity': l.originalQuantity},
          ],
        },
      'extraLines': body['lines'],
    };
  }

  @override
  Future<void> saveWages(int id, List<Wage> wages) async {
    savedWages.add(wages);
    _projects[id] = {
      ..._projects[id]!,
      'wages': [
        for (final w in wages) {'technicianId': w.technicianId, 'name': w.name, 'amount': w.amount},
      ],
    };
  }

  @override
  Future<List<Technician>> technicians() async => const [
    Technician(3, 'Pande Made'),
    Technician(4, 'Komang Ari'),
    Technician(5, 'Gede Putra'),
  ];
}

/// Simpan DP ke [projects] seperti server: DP baru mendapat kwitansi, DP yang hilang dibuang.
class FakeReceiptRepository implements ReceiptRepository {
  FakeReceiptRepository(this.projects);

  final FakeProjectRepository projects;
  final saved = <Map<String, dynamic>>[];
  final actions = <String>[];
  int _nextId = 60;

  @override
  ApiClient get api => throw UnimplementedError();

  @override
  Future<List<DownPayment>> saveDownPayments(int productId, List<DownPayment> list) async {
    final body = downPaymentsBody(list);
    saved.add(body);
    final j = projects._projects[productId]!;
    final old = {
      for (final d in (j['downPayments'] as List? ?? const []).cast<Map<String, dynamic>>()) d['id'] as int: d,
    };
    final rows = <Map<String, dynamic>>[];
    for (final d in (body['downPayments'] as List).cast<Map<String, dynamic>>()) {
      final id = d['id'] as int?;
      if (id != null) {
        rows.add({...old[id]!, ...d});
      } else {
        final newId = _nextId++;
        rows.add({
          ...d,
          'id': newId,
          'receipt': {'id': newId + 100, 'number': 'KWT/2612/${(newId - 59).toString().padLeft(4, '0')}'},
        });
      }
    }
    projects._projects[productId] = {
      ...j,
      'downPayments': rows,
      'downPaymentTotal': rows.fold<int>(0, (s, r) => s + (r['amount'] as int)),
    };
    return [for (final r in rows) DownPayment.fromJson(r)];
  }

  @override
  Future<ReceiptRef?> issueForDownPayment(int productId, int downPaymentId) async {
    actions.add('issue:$downPaymentId');
    final r = {'id': 99, 'number': 'KWT/2612/0099'};
    final j = projects._projects[productId]!;
    projects._projects[productId] = {
      ...j,
      'downPayments': [
        for (final d in (j['downPayments'] as List).cast<Map<String, dynamic>>())
          d['id'] == downPaymentId ? {...d, 'receipt': r} : d,
      ],
    };
    return ReceiptRef.fromJson(r);
  }

  @override
  Future<ShareLink> share(int receiptId) async {
    actions.add('share:$receiptId');
    return ShareLink(path: '/k/kw$receiptId', expiresAt: DateTime(2026, 12, 30));
  }
}

Map<String, dynamic> saleJson({
  required int id,
  required String date,
  required int productId,
  required String name,
  required String customer,
  required int gross,
  int discount = 0,
  int dp = 0,
  bool paid = false,
  String? paidAt,
  String? method,
  String? dueDate,
  int hpp = 0,
  String? notes,
}) {
  final net = gross - discount;
  return {
    'id': id,
    'date': date,
    'productId': productId,
    'productName': name,
    'customerName': customer,
    'invoiceNumber': 'INV-2611-${id.toString().padLeft(3, '0')}',
    'paymentStatus': paid ? 'paid' : 'unpaid',
    'paymentMethod': method,
    'paidAt': paidAt,
    'grossRevenue': gross,
    'discountAmount': discount,
    'netRevenue': net,
    'downPaymentAmount': dp,
    'dueAmount': net - dp,
    'dueDate': dueDate,
    'totalHpp': hpp,
    'paymentNotes': notes,
  };
}

class FakeSaleRepository implements SaleRepository {
  FakeSaleRepository() {
    for (final j in [
      saleJson(
        id: 14,
        date: '2026-11-28',
        productId: 9,
        name: 'Hotel Tunjungan — Lobby & Parkir',
        customer: 'Hotel Tunjungan',
        gross: 26426200,
        dp: 10000000,
        dueDate: '2026-12-12',
        hpp: 17480000,
      ),
      saleJson(
        id: 13,
        date: '2026-11-26',
        productId: 4,
        name: 'Ruko Darmo Permai',
        customer: 'Bu Sinta',
        gross: 14800000,
        paid: true,
        paidAt: '2026-11-27',
        method: 'transfer',
      ),
      saleJson(
        id: 9,
        date: '2026-11-15',
        productId: 6,
        name: 'Gudang Margomulyo',
        customer: 'CV Margomulyo',
        gross: 21900000,
        dp: 17000000,
        dueDate: '2026-11-30',
      ),
    ]) {
      _sales[j['id'] as int] = j;
    }
  }

  final _sales = <int, Map<String, dynamic>>{};
  final actions = <String>[];
  final ranges = <DateTimeRange>[];
  final payments = <Map<String, Object?>>[];

  @override
  ApiClient get api => throw UnimplementedError();

  @override
  Future<List<Sale>> list(DateTimeRange range) async {
    ranges.add(range);
    final rows = _sales.values.map(Sale.fromJson).toList()..sort((a, b) => b.date.compareTo(a.date));
    return rows;
  }

  @override
  Future<Sale?> forProject(int productId) async =>
      _sales.values.where((j) => j['productId'] == productId).map(Sale.fromJson).firstOrNull;

  @override
  Future<Invoice> invoice(int id) async {
    final j = _sales[id];
    if (j == null) throw ApiException('Penjualan tidak ditemukan', statusCode: 404);
    final hotel = id == 14;
    final items = hotel
        ? [
            {
              'name': 'Kamera IP 4MP ColorVu',
              'lineType': 'catalog',
              'section': 'rab',
              'quantity': 12,
              'unit': 'unit',
              'unitPrice': 1050000,
              'amount': 12600000,
            },
            {
              'name': 'NVR 16 Channel PoE',
              'lineType': 'catalog',
              'section': 'rab',
              'quantity': 1,
              'unit': 'unit',
              'unitPrice': 3900000,
              'amount': 3900000,
            },
            {
              'name': 'HDD Surveillance 4TB',
              'lineType': 'catalog',
              'section': 'rab',
              'quantity': 2,
              'unit': 'unit',
              'unitPrice': 1600000,
              'amount': 3200000,
            },
            {
              'name': 'Kabel UTP Cat6 outdoor',
              'lineType': 'catalog',
              'section': 'rab',
              'quantity': 280,
              'unit': 'meter',
              'unitPrice': 9000,
              'amount': 2520000,
            },
            {
              'name': 'Jasa pasang kamera outdoor',
              'lineType': 'service',
              'section': 'rab',
              'quantity': 12,
              'unit': 'titik',
              'unitPrice': 350000,
              'amount': 4200000,
            },
            {
              'name': 'Consumable & Material',
              'lineType': 'catalog',
              'section': 'lot',
              'quantity': 1,
              'unit': 'Lot',
              'unitPrice': 6200,
              'amount': 6200,
            },
          ]
        : [
            {
              'name': j['productName'],
              'lineType': 'catalog',
              'section': 'rab',
              'quantity': 1,
              'unit': '',
              'unitPrice': j['grossRevenue'],
              'amount': j['grossRevenue'],
            },
          ];
    final subtotal = items.fold<int>(0, (s, i) => s + (i['amount'] as int));
    return Invoice.fromJson({
      'id': id,
      'invoiceNumber': j['invoiceNumber'],
      'date': j['date'],
      'title': j['productName'],
      'customerName': j['customerName'],
      'paymentStatus': j['paymentStatus'],
      'paymentMethodLabel': PayMethod.parse(j['paymentMethod'])?.label,
      'paidAt': j['paidAt'],
      'sections': [
        {'key': 'rab', 'title': 'Item RAB', 'items': items.where((i) => i['section'] == 'rab').toList()},
        if (hotel) {'key': 'lot', 'title': null, 'items': items.where((i) => i['section'] == 'lot').toList()},
      ],
      'subtotal': subtotal,
      'discount': j['discountAmount'],
      'downPayment': j['downPaymentAmount'],
      'dueDate': j['dueDate'],
      'total': subtotal - (j['discountAmount'] as int) - (j['downPaymentAmount'] as int),
      'saleRecorded': id == 9 ? 20000000 : subtotal,
      'saleOutOfSync': id == 9,
      'paymentStatusLabel': j['paymentStatus'] == 'paid' ? 'Lunas' : 'Belum dibayar',
      'settlementReceipt': j['paymentStatus'] == 'paid' ? {'id': 70 + id, 'number': 'KWT/2611/00$id'} : null,
      'official': {
        'title': 'Invoice',
        'greeting': 'Dengan hormat,',
        'intro': 'Bersama ini kami sampaikan tagihan untuk ${j['productName']} sebagai berikut:',
        'terms': ['Transfer ke BCA 123-456-789 a.n. OCN'],
        'closing': 'Demikian invoice ini kami sampaikan.',
        'signOff': 'Hormat kami,',
        'signer': 'Wayan Sudarma',
        'signHint': '(tanda tangan / stempel)',
      },
      'business': {
        'name': 'OCN CCTV & Networking',
        'address': 'Jl. Raya Darmo Permai III No. 18, Surabaya',
        'phone': '0812-3456-7890',
        'footer': 'Terima kasih.',
      },
    });
  }

  @override
  Future<void> recordPayment(
    int id, {
    required bool paid,
    DateTime? paidAt,
    PayMethod? method,
    String? notes,
    int? discount,
    DateTime? dueDate,
  }) async {
    payments.add({'id': id, 'paid': paid, 'method': method, 'notes': notes, 'discount': discount});
    final j = _sales[id]!;
    final d = discount ?? (j['discountAmount'] as int);
    final net = (j['grossRevenue'] as int) - d;
    _sales[id] = {
      ...j,
      'paymentStatus': paid ? 'paid' : 'unpaid',
      'paymentMethod': paid ? (method ?? PayMethod.transfer).name : null,
      'paidAt': paid && paidAt != null ? ymd(paidAt) : null,
      'paymentNotes': notes,
      'discountAmount': d,
      'netRevenue': net,
      'dueAmount': net - (j['downPaymentAmount'] as int),
    };
  }

  @override
  Future<int> create({
    required int productId,
    required DateTime date,
    required int price,
    required String customerName,
    required bool paid,
    PayMethod? method,
    DateTime? dueDate,
    String notes = '',
  }) async {
    actions.add('create:$productId:$price');
    _sales[30] = saleJson(
      id: 30,
      date: ymd(date),
      productId: productId,
      name: 'Kantor Notaris Wulan',
      customer: customerName,
      gross: price,
      paid: paid,
      paidAt: paid ? ymd(date) : null,
      method: paid ? (method ?? PayMethod.transfer).name : null,
    );
    return 30;
  }

  @override
  Future<void> delete(int id) async {
    actions.add('delete:$id');
    _sales.remove(id);
  }

  @override
  Future<void> resync(int id) async => actions.add('resync:$id');

  @override
  Future<void> keepInvoice(int id) async => actions.add('keep:$id');

  @override
  Future<ShareLink> share(int id) async {
    actions.add('share:$id');
    return ShareLink(path: '/i/inv$id', expiresAt: DateTime(2026, 12, 12));
  }
}

/// Versi terpasang palsu + catat pemanggilan penginstal.
class FakeBridge extends PlatformBridge {
  FakeBridge({this.version = const AppVersion(name: '0.2.0', code: 2), this.installAllowed = true});

  final AppVersion version;
  bool installAllowed;
  final installed = <String>[];
  final opened = <String>[];

  @override
  Future<AppVersion> currentVersion() async => version;

  @override
  Future<bool> canInstall() async => installAllowed;

  @override
  Future<void> openInstallSettings() async {}

  @override
  Future<void> install(String path) async => installed.add(path);

  @override
  Future<void> openFile(String path, String? mime) async => opened.add(path);

  @override
  void onInstallFailed(void Function(String message) handler) {}
}

/// Server tanpa rilis baru (bawaan), atau dengan [latest].
class FakeUpdateRepository implements UpdateRepository {
  FakeUpdateRepository({this.latest, this.mandatory = false});

  AppRelease? latest;
  bool mandatory;
  int checks = 0;

  @override
  ApiClient get api => throw UnimplementedError();

  @override
  Future<UpdateCheck> check(int currentCode) async {
    checks++;
    final l = latest;
    return UpdateCheck(
      latest: l,
      updateAvailable: l != null && l.versionCode > currentCode,
      mandatory: mandatory && l != null && l.versionCode > currentCode,
    );
  }

  @override
  Future<String> download(AppRelease r, void Function(double progress) onProgress, CancelToken cancel) async {
    onProgress(0.5);
    onProgress(1);
    return '/cache/ocn-tablet-${r.versionCode}.apk';
  }
}

AppRelease release({int code = 3, String name = '0.3.0', String notes = '- Menu Katalog supplier'}) => AppRelease(
  id: 7,
  versionName: name,
  versionCode: code,
  notes: notes,
  mandatory: false,
  sizeBytes: 24 * 1024 * 1024,
  sha256: '',
  downloadPath: '/api/app-releases/7/download',
  createdAt: DateTime(2026, 11, 28),
);

/// Ketuk menu di rel; menu di panel "Lainnya" dibuka lewat panelnya.
Future<void> tapNav(WidgetTester tester, String path) async {
  final item = find.byKey(Key('nav-$path'));
  if (item.evaluate().isEmpty) {
    await tester.tap(find.byKey(const Key('nav-more')));
    await tester.pumpAndSettle();
  }
  await tester.tap(item);
  await tester.pumpAndSettle();
}

Future<FakeAuthRepository> pumpApp(
  WidgetTester tester, {
  AppUser? user,
  FakeRabRepository? rab,
  FakeProjectRepository? projects,
  FakeSaleRepository? sales,
  FakeReceiptRepository? receipts,
  List<Uri>? opened,
  FakeUpdateRepository? updates,
  FakeBridge? bridge,
  List<Object> overrides = const [],
}) async {
  ToastHost.animateProgress = false;
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final auth = FakeAuthRepository(current: user);
  final projectRepo = projects ?? receipts?.projects ?? FakeProjectRepository();
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        dashboardProvider.overrideWith((ref) async => DashboardData.fromJson(dashboardJson)),
        remindersProvider.overrideWith(
          (ref) async => const [
            Reminder(kind: 'calendar', title: 'Hari ini: Pasang', body: 'Pasang · Ruko Darmo', urgent: true),
            Reminder(kind: 'calendar', title: 'Besok: Survei', body: 'Survei · Hotel', urgent: false),
          ],
        ),
        rabListProvider.overrideWith((ref) async => rabOrders()),
        rabRepositoryProvider.overrideWithValue(rab ?? FakeRabRepository()),
        projectRepositoryProvider.overrideWithValue(projectRepo),
        receiptRepositoryProvider.overrideWithValue(receipts ?? FakeReceiptRepository(projectRepo)),
        saleRepositoryProvider.overrideWithValue(sales ?? FakeSaleRepository()),
        urlOpenerProvider.overrideWithValue((uri) async {
          opened?.add(uri);
          return true;
        }),
        updateRepositoryProvider.overrideWithValue(updates ?? FakeUpdateRepository()),
        platformBridgeProvider.overrideWithValue(bridge ?? FakeBridge()),
        ...overrides.cast(),
      ],
      child: const OcnApp(),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}
