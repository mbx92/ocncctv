import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/providers.dart';
import '../../widgets/schedule_board.dart';
import '../../widgets/common.dart' show Tone;
import '../projects/project_data.dart';
import '../projects/project_files_tab.dart' show ProjectFile;
import '../rab/rab_data.dart' show JobType;

int _int(Object? v) => (v is num) ? v.round() : (num.tryParse('${v ?? ''}')?.round() ?? 0);
String? _str(Object? v) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? null : s;
}

/// Status bayar upah — `utils/technicianPortal.js`.
enum PayStatus {
  none('Tidak ada upah', Tone.gray),
  paid('Sudah dibayar', Tone.green),
  partial('Sebagian dibayar', Tone.sky),
  unpaid('Belum dibayar', Tone.amber);

  const PayStatus(this.label, this.tone);

  final String label;
  final Tone tone;
}

/// Proyek milik teknisi yang login (`GET /api/me/work`).
class TechProject {
  const TechProject({
    required this.id,
    required this.name,
    required this.status,
    required this.wage,
    required this.paid,
    required this.unpaid,
    this.customerName,
    this.jobType,
    this.description,
    this.plannedStartDate,
    this.startedAt,
    this.completedAt,
  });

  factory TechProject.fromJson(Map<String, dynamic> j) => TechProject(
    id: _int(j['id']),
    name: '${j['name'] ?? ''}',
    status: ProjectStatus.parse(j['status']),
    wage: _int(j['wageAmount']),
    paid: _int(j['paidAmount']),
    unpaid: _int(j['unpaidAmount']),
    customerName: _str(j['customerName']),
    jobType: JobType.parse(j['jobType']),
    description: _str(j['description']),
    plannedStartDate: parseYmd(j['plannedStartDate']),
    startedAt: parseYmd(j['startedAt']),
    completedAt: parseYmd(j['completedAt']),
  );

  final int id;
  final String name;
  final ProjectStatus status;
  final int wage;
  final int paid;
  final int unpaid;
  final String? customerName;
  final JobType? jobType;
  final String? description;
  final DateTime? plannedStartDate;
  final DateTime? startedAt;
  final DateTime? completedAt;

  PayStatus get payStatus => wage <= 0
      ? PayStatus.none
      : unpaid <= 0
      ? PayStatus.paid
      : paid > 0
      ? PayStatus.partial
      : PayStatus.unpaid;

  /// Tanggal paling relevan untuk ditampilkan.
  String get when {
    if (completedAt != null) return 'Selesai ${formatDate(completedAt!)}';
    if (startedAt != null) return 'Mulai ${formatDate(startedAt!)}';
    if (plannedStartDate != null) return 'Rencana ${formatDate(plannedStartDate!)}';
    return 'Belum dijadwalkan';
  }
}

/// Barang atau jasa yang dikerjakan, tanpa harga.
class ScopeLine {
  ScopeLine.fromJson(Map<String, dynamic> j)
    : name = '${j['name'] ?? ''}',
      unit = '${j['unit'] ?? 'pcs'}',
      quantity = (j['quantity'] as num?) ?? 0;

  final String name;
  final String unit;
  final num quantity;

  String get amount => '${formatNumber(quantity)} $unit';
}

class TechProjectDetail {
  const TechProjectDetail({this.crew = const [], this.scope = const [], this.files = const []});

  factory TechProjectDetail.fromJson(int id, Map<String, dynamic> j) {
    final p = (j['project'] as Map?)?.cast<String, dynamic>() ?? const {};
    return TechProjectDetail(
      crew: [for (final c in (p['crew'] as List? ?? const [])) '$c'],
      scope: [
        for (final l in (p['scope'] as List? ?? const []).whereType<Map<String, dynamic>>()) ScopeLine.fromJson(l),
      ],
      files: [
        for (final f in (p['files'] as List? ?? const []).whereType<Map<String, dynamic>>())
          ProjectFile.fromJson(f, base: '/api/me/projects/$id/files'),
      ],
    );
  }

  final List<String> crew;
  final List<ScopeLine> scope;
  final List<ProjectFile> files;
}

class TechWork {
  const TechWork({
    required this.name,
    required this.projects,
    required this.wageTotal,
    required this.paidTotal,
    required this.unpaidTotal,
    this.monthPaid = 0,
    this.today,
    this.schedule = const [],
    this.carryId,
    this.carryLabel = '',
    this.carry = const [],
  });

  factory TechWork.fromJson(Map<String, dynamic> j) {
    final carry = (j['carry'] as Map?)?.cast<String, dynamic>();
    final s = (j['summary'] as Map?)?.cast<String, dynamic>() ?? const {};
    return TechWork(
      name: '${(j['technician'] as Map?)?['name'] ?? ''}',
      projects: [
        for (final p in (j['projects'] as List? ?? const []).whereType<Map<String, dynamic>>()) TechProject.fromJson(p),
      ],
      wageTotal: _int(s['wageTotal']),
      paidTotal: _int(s['paidTotal']),
      unpaidTotal: _int(s['unpaidTotal']),
      monthPaid: _int(s['monthPaid']),
      today: parseYmd(j['today']),
      schedule: [
        for (final e in (j['schedule'] as List? ?? const []).whereType<Map<String, dynamic>>())
          ScheduleItem.fromJson(e),
      ],
      carryId: (carry?['id'] as num?)?.toInt(),
      carryLabel: '${carry?['label'] ?? ''}',
      carry: [
        for (final l in (carry?['items'] as List? ?? const []).whereType<Map<String, dynamic>>()) ScopeLine.fromJson(l),
      ],
    );
  }

  final String name;
  final List<TechProject> projects;
  final int wageTotal;
  final int paidTotal;
  final int unpaidTotal;
  final int monthPaid;
  final DateTime? today;
  final List<ScheduleItem> schedule;

  /// Barang yang perlu dibawa ke pekerjaan terdekat.
  final int? carryId;
  final String carryLabel;
  final List<ScopeLine> carry;

  /// Berjalan dulu, lalu yang menunggu (jadwal terdekat), lalu selesai.
  List<TechProject> get sorted {
    int rank(ProjectStatus s) => switch (s) {
      ProjectStatus.inProgress => 0,
      ProjectStatus.waiting || ProjectStatus.pending => 1,
      ProjectStatus.done => 2,
    };
    return [...projects]..sort((a, b) {
      final r = rank(a.status).compareTo(rank(b.status));
      if (r != 0) return r;
      final da = a.plannedStartDate ?? a.startedAt ?? a.completedAt ?? DateTime(2000);
      final db = b.plannedStartDate ?? b.startedAt ?? b.completedAt ?? DateTime(2000);
      return a.status == ProjectStatus.done ? db.compareTo(da) : da.compareTo(db);
    });
  }
}

class TechnicianRepository {
  TechnicianRepository(this.api);

  final ApiClient api;

  Future<TechWork> work() async => TechWork.fromJson(await api.get<Map<String, dynamic>>('/api/me/home'));

  /// Lingkup pekerjaan dan file satu proyek (`GET /api/me/projects/:id`).
  Future<TechProjectDetail> project(int id) async =>
      TechProjectDetail.fromJson(id, await api.get<Map<String, dynamic>>('/api/me/projects/$id'));
}

final technicianRepositoryProvider = Provider<TechnicianRepository>(
  (ref) => TechnicianRepository(ref.watch(apiClientProvider)),
);

final techProjectProvider = FutureProvider.autoDispose.family<TechProjectDetail, int>(
  (ref, id) => ref.watch(technicianRepositoryProvider).project(id),
);

final techWorkProvider = FutureProvider.autoDispose<TechWork>((ref) => ref.watch(technicianRepositoryProvider).work());
