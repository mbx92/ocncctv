import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/providers.dart';
import '../../widgets/common.dart' show Tone;
import '../rab/rab_data.dart';
import '../rab/rab_detail_data.dart';
import '../receipts/receipt_data.dart';

int _int(Object? v) => (v is num) ? v.round() : (num.tryParse('${v ?? ''}')?.round() ?? 0);
int? _intOrNull(Object? v) {
  final n = v is num ? v.round() : num.tryParse('${v ?? ''}')?.round();
  return (n == null || n <= 0) ? null : n;
}

String? _str(Object? v) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? null : s;
}

/// Status proyek — `utils/productStatus.js` (termasuk nama lama yang dipetakan).
enum ProjectStatus {
  inProgress('Berjalan', Tone.sky),
  waiting('Menunggu', Tone.amber),
  pending('Pending', Tone.accent),
  done('Selesai', Tone.green);

  const ProjectStatus(this.label, this.tone);

  final String label;
  final Tone tone;

  static ProjectStatus parse(Object? raw) => switch ('$raw') {
    'pending' => ProjectStatus.pending,
    'in_progress' || 'active' => ProjectStatus.inProgress,
    'done' || 'discontinued' => ProjectStatus.done,
    _ => ProjectStatus.waiting,
  };

  /// Belum dimulai: masih bisa dijadwalkan & dimulai.
  bool get notStarted => this == ProjectStatus.waiting || this == ProjectStatus.pending;
}

/// Filter daftar: Berjalan, Menunggu (termasuk Pending), Selesai.
enum ProjectFilter {
  inProgress('Berjalan'),
  waiting('Menunggu'),
  done('Selesai');

  const ProjectFilter(this.label);

  final String label;

  bool accepts(ProjectStatus s) => switch (this) {
    ProjectFilter.inProgress => s == ProjectStatus.inProgress,
    ProjectFilter.waiting => s.notStarted,
    ProjectFilter.done => s == ProjectStatus.done,
  };
}

/// Baris daftar proyek (`GET /api/products`).
class ProjectSummary {
  const ProjectSummary({
    required this.id,
    required this.name,
    required this.customerName,
    required this.description,
    required this.status,
    required this.jobType,
    required this.plannedStartDate,
    required this.startedAt,
    required this.revenue,
    this.completedAt,
    this.grossRevenue = 0,
    this.downPaymentTotal = 0,
    this.hasSale = false,
    this.paymentStatus = '',
    this.paymentDue = 0,
  });

  factory ProjectSummary.fromJson(Map<String, dynamic> j) => ProjectSummary(
    id: _int(j['id']),
    name: '${j['name'] ?? ''}',
    customerName: _str(j['customerName']),
    description: _str(j['description']),
    status: ProjectStatus.parse(j['status']),
    jobType: JobType.parse(j['jobType']),
    plannedStartDate: parseYmd(j['plannedStartDate']),
    startedAt: parseYmd(j['startedAt']),
    revenue: _int(j['revenue']),
    completedAt: parseYmd(j['completedAt']),
    grossRevenue: _int(j['grossRevenue']),
    downPaymentTotal: _int(j['downPaymentTotal']),
    hasSale: j['hasSale'] == true,
    paymentStatus: '${(j['payment'] as Map?)?['status'] ?? ''}',
    paymentDue: _int((j['payment'] as Map?)?['due']),
  );

  final int id;
  final String name;
  final String? customerName;
  final String? description;
  final ProjectStatus status;
  final JobType? jobType;
  final DateTime? plannedStartDate;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final int revenue;

  /// Nilai sebelum diskon — harga bawaan saat mencatat penjualan.
  final int grossRevenue;
  final int downPaymentTotal;

  /// Sudah punya catatan penjualan (satu proyek = satu penjualan).
  final bool hasSale;

  /// paid, unpaid, overdue, dp, atau none (dari server).
  final String paymentStatus;
  final int paymentDue;

  /// Bagian yang sudah dibayar, 0 sampai 1.
  double get paidShare {
    if (paymentStatus == 'paid') return 1;
    final whole = paymentDue > 0 ? downPaymentTotal + paymentDue : revenue;
    return whole <= 0 ? 0 : (downPaymentTotal / whole).clamp(0, 1).toDouble();
  }

  /// Tanggal yang paling relevan untuk status proyek.
  DateTime? get keyDate => switch (status) {
    ProjectStatus.done => completedAt ?? startedAt,
    ProjectStatus.inProgress => startedAt ?? plannedStartDate,
    _ => plannedStartDate,
  };

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        (customerName?.toLowerCase().contains(q) ?? false) ||
        (description?.toLowerCase().contains(q) ?? false);
  }
}

/// Urutan daftar: berjalan dulu, lalu menunggu/pending, lalu selesai; terbaru di atas.
List<ProjectSummary> sortProjects(List<ProjectSummary> list) {
  int rank(ProjectStatus s) => switch (s) {
    ProjectStatus.inProgress => 0,
    ProjectStatus.waiting || ProjectStatus.pending => 1,
    ProjectStatus.done => 2,
  };
  return [...list]..sort((a, b) {
    final r = rank(a.status).compareTo(rank(b.status));
    return r != 0 ? r : b.id.compareTo(a.id);
  });
}

/// Baris RAB di proyek. Qty aktual hanya boleh dikurangi (≤ qty RAB); kelebihan = item tambahan.
class ProjectRabLine {
  const ProjectRabLine({required this.id, required this.line, required this.originalQuantity});

  factory ProjectRabLine.fromJson(Map<String, dynamic> j) => ProjectRabLine(
    id: _int(j['id']),
    line: RabLine.fromJson(j),
    originalQuantity: _int(j['originalQuantity'] ?? j['quantity']),
  );

  final int id;
  final RabLine line;
  final int originalQuantity;

  int get quantity => line.quantity;
  bool get omitted => quantity <= 0;
  bool get reduced => quantity < originalQuantity;

  ProjectRabLine withQuantity(int q) => ProjectRabLine(
    id: id,
    line: line.copyWith(quantity: q.clamp(0, originalQuantity)),
    originalQuantity: originalQuantity,
  );
}

class Wage {
  const Wage({required this.technicianId, required this.name, required this.amount, this.paid = 0});

  factory Wage.fromJson(Map<String, dynamic> j, {int paid = 0}) =>
      Wage(technicianId: _int(j['technicianId']), name: '${j['name'] ?? ''}', amount: _int(j['amount']), paid: paid);

  final int technicianId;
  final String name;
  final int amount;

  /// Sudah dibayar lewat Pengeluaran.
  final int paid;

  String get paidLabel => amount <= 0
      ? 'Belum diisi'
      : paid >= amount
      ? 'Sudah dibayar'
      : paid > 0
      ? 'Kurang ${formatIDR(amount - paid)}'
      : 'Belum dibayar';

  Map<String, dynamic> toJson() => {'technicianId': technicianId, 'amount': amount};
}

class Technician {
  const Technician(this.id, this.name);

  final int id;
  final String name;
}

class ProjectExpense {
  const ProjectExpense({required this.description, required this.amount});

  final String description;
  final int amount;
}

/// `finance` dari server (`summarizeProjectRevenue`).
class ProjectFinance {
  const ProjectFinance({
    this.goodsSale = 0,
    this.goodsCost = 0,
    this.serviceSale = 0,
    this.materialCost = 0,
    this.lotSale = 0,
    this.netService = 0,
    this.grossRevenue = 0,
    this.discountAmount = 0,
    this.revenue = 0,
    this.wageTotal = 0,
    this.expenseTotal = 0,
    this.profit = 0,
  });

  factory ProjectFinance.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const ProjectFinance();
    return ProjectFinance(
      goodsSale: _int(j['goodsSale']),
      goodsCost: _int(j['goodsCost']),
      serviceSale: _int(j['serviceSale']),
      materialCost: _int(j['materialCost']),
      lotSale: _int(j['lotSale']),
      netService: _int(j['netService']),
      grossRevenue: _int(j['grossRevenue']),
      discountAmount: _int(j['discountAmount']),
      revenue: _int(j['revenue']),
      wageTotal: _int(j['wageTotal']),
      expenseTotal: _int(j['expenseTotal']),
      profit: _int(j['profit']),
    );
  }

  final int goodsSale;
  final int goodsCost;
  final int serviceSale;
  final int materialCost;
  final int lotSale;
  final int netService;
  final int grossRevenue;
  final int discountAmount;
  final int revenue;
  final int wageTotal;
  final int expenseTotal;
  final int profit;

  double? get marginPercent => revenue == 0 ? null : profit / revenue * 100;
}

class ProjectDetail {
  const ProjectDetail({
    required this.id,
    required this.name,
    required this.customerName,
    required this.description,
    required this.status,
    required this.jobType,
    required this.plannedStartDate,
    required this.startedAt,
    required this.completedAt,
    required this.rabId,
    required this.rabNotes,
    required this.rabLines,
    required this.extraLines,
    required this.wages,
    required this.expenses,
    required this.downPaymentTotal,
    required this.finance,
    this.downPayments = const [],
    this.settlementReceipt,
  });

  factory ProjectDetail.fromJson(Map<String, dynamic> j) {
    final rab = j['rab'] is Map<String, dynamic> ? j['rab'] as Map<String, dynamic> : null;
    List<Map<String, dynamic>> maps(Object? v) => (v as List? ?? const []).whereType<Map<String, dynamic>>().toList();
    return ProjectDetail(
      id: _int(j['id']),
      name: '${j['name'] ?? ''}',
      customerName: _str(j['customerName']) ?? _str(rab?['customerName']),
      description: _str(j['description']),
      status: ProjectStatus.parse(j['status']),
      jobType: JobType.parse(j['jobType']),
      plannedStartDate: parseYmd(j['plannedStartDate']),
      startedAt: parseYmd(j['startedAt']),
      completedAt: parseYmd(j['completedAt']),
      rabId: _intOrNull(rab?['id']),
      rabNotes: _str(rab?['notes']),
      rabLines: [for (final l in maps(rab?['lines'])) ProjectRabLine.fromJson(l)],
      extraLines: [for (final l in maps(j['extraLines'])) RabLine.fromJson(l)],
      wages: [
        for (final w in maps(j['wages']))
          Wage.fromJson(w, paid: _int((j['paidWages'] as Map?)?['${w['technicianId']}'])),
      ],
      expenses: [
        for (final e in maps(j['projectExpenses']))
          ProjectExpense(
            description: _str(e['description']) ?? _str(e['categoryName']) ?? 'Pengeluaran',
            amount: _int(e['allocatedAmount'] ?? e['amount']),
          ),
      ],
      downPaymentTotal: _int(j['downPaymentTotal']),
      finance: ProjectFinance.fromJson(j['finance'] as Map<String, dynamic>?),
      downPayments: [for (final d in maps(j['downPayments'])) DownPayment.fromJson(d)],
      settlementReceipt: ReceiptRef.fromJson(j['settlementReceipt']),
    );
  }

  final int id;
  final String name;
  final String? customerName;
  final String? description;
  final ProjectStatus status;
  final JobType? jobType;
  final DateTime? plannedStartDate;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final int? rabId;
  final String? rabNotes;
  final List<ProjectRabLine> rabLines;
  final List<RabLine> extraLines;
  final List<Wage> wages;
  final List<ProjectExpense> expenses;
  final int downPaymentTotal;
  final ProjectFinance finance;

  /// Catatan DP (urut tanggal) beserta kwitansinya.
  final List<DownPayment> downPayments;

  /// Kwitansi pelunasan aktif (invoice proyek sudah lunas).
  final ReceiptRef? settlementReceipt;

  bool get hasRab => rabId != null;

  /// Item proyek selesai tidak bisa diubah (server menolak).
  bool get itemsLocked => status == ProjectStatus.done;

  int get itemCount => rabLines.length + extraLines.length;

  /// "Hotel Tunjungan, pasang baru, mulai 1 Des 2026"
  String get subtitle => [
    ?customerName,
    if (jobType != null) jobType!.label.toLowerCase(),
    if (completedAt != null)
      'selesai ${formatDate(completedAt!)}'
    else if (startedAt != null)
      'mulai ${formatDate(startedAt!)}'
    else if (plannedStartDate != null)
      'rencana mulai ${formatDate(plannedStartDate!)}',
  ].join(', ');
}

/// Body `PUT /api/products/:id/extra-lines`: pengurangan baris RAB + item tambahan.
Map<String, dynamic> itemsBody(List<ProjectRabLine> rab, List<RabLine> extras) => {
  'adjustments': [
    for (final l in rab)
      if (l.reduced) {'customOrderLineId': l.id, 'quantity': l.quantity},
  ],
  'lines': [for (final l in extras) l.toJson()],
};

class ProjectRepository {
  ProjectRepository(this.api);

  final ApiClient api;

  Future<List<ProjectSummary>> list() async {
    final j = await api.get<List<dynamic>>('/api/products');
    return sortProjects([for (final r in j.whereType<Map<String, dynamic>>()) ProjectSummary.fromJson(r)]);
  }

  Future<ProjectDetail> fetch(int id) async =>
      ProjectDetail.fromJson(await api.get<Map<String, dynamic>>('/api/products/$id'));

  Future<int> create({
    required String name,
    required String customerName,
    required JobType jobType,
    String description = '',
  }) async {
    final j = await api.post<Map<String, dynamic>>(
      '/api/products',
      body: {'name': name, 'customerName': customerName, 'jobType': jobType.name, 'description': description},
    );
    return _int(j['id']);
  }

  Future<void> updateInfo(
    int id, {
    required String name,
    required String customerName,
    required JobType? jobType,
    required String description,
  }) => api.put<Object?>(
    '/api/products/$id',
    body: {'name': name, 'customerName': customerName, 'jobType': jobType?.name, 'description': description},
  );

  Future<void> schedule(int id, DateTime? date) =>
      api.put<Object?>('/api/products/$id/schedule', body: {'plannedStartDate': date == null ? null : toYmd(date)});

  Future<void> start(int id, DateTime date) =>
      api.post<Object?>('/api/products/$id/start', body: {'date': toYmd(date)});

  Future<void> complete(int id, DateTime date) =>
      api.post<Object?>('/api/products/$id/complete', body: {'date': toYmd(date)});

  Future<void> saveItems(int id, List<ProjectRabLine> rab, List<RabLine> extras) =>
      api.put<Object?>('/api/products/$id/extra-lines', body: itemsBody(rab, extras));

  Future<void> saveWages(int id, List<Wage> wages) => api.put<Object?>(
    '/api/products/$id/wages',
    body: {
      'wages': [for (final w in wages) w.toJson()],
    },
  );

  Future<List<Technician>> technicians() async {
    final j = await api.get<List<dynamic>>('/api/technicians');
    return [for (final t in j.whereType<Map<String, dynamic>>()) Technician(_int(t['id']), '${t['name'] ?? ''}')];
  }
}

final projectRepositoryProvider = Provider<ProjectRepository>((ref) => ProjectRepository(ref.watch(apiClientProvider)));

final projectListProvider = FutureProvider.autoDispose<List<ProjectSummary>>(
  (ref) => ref.watch(projectRepositoryProvider).list(),
);

final projectDetailProvider = FutureProvider.autoDispose.family<ProjectDetail, int>(
  (ref, id) => ref.watch(projectRepositoryProvider).fetch(id),
);

final techniciansProvider = FutureProvider.autoDispose<List<Technician>>(
  (ref) => ref.watch(projectRepositoryProvider).technicians(),
);

class ProjectFilterNotifier extends Notifier<ProjectFilter> {
  @override
  ProjectFilter build() => ProjectFilter.inProgress;

  void set(ProjectFilter f) => state = f;
}

final projectFilterProvider = NotifierProvider<ProjectFilterNotifier, ProjectFilter>(ProjectFilterNotifier.new);

class ProjectQuery extends Notifier<String> {
  @override
  String build() => '';

  void set(String q) => state = q;
}

final projectQueryProvider = NotifierProvider<ProjectQuery, String>(ProjectQuery.new);
