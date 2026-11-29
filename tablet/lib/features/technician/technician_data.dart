import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/providers.dart';
import '../../widgets/common.dart' show Tone;
import '../projects/project_data.dart';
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
  partial('Sebagian dibayar', Tone.amber),
  unpaid('Belum dibayar', Tone.red);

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

class TechWork {
  const TechWork({
    required this.name,
    required this.projects,
    required this.wageTotal,
    required this.paidTotal,
    required this.unpaidTotal,
  });

  factory TechWork.fromJson(Map<String, dynamic> j) {
    final s = (j['summary'] as Map?)?.cast<String, dynamic>() ?? const {};
    return TechWork(
      name: '${(j['technician'] as Map?)?['name'] ?? ''}',
      projects: [
        for (final p in (j['projects'] as List? ?? const []).whereType<Map<String, dynamic>>()) TechProject.fromJson(p),
      ],
      wageTotal: _int(s['wageTotal']),
      paidTotal: _int(s['paidTotal']),
      unpaidTotal: _int(s['unpaidTotal']),
    );
  }

  final String name;
  final List<TechProject> projects;
  final int wageTotal;
  final int paidTotal;
  final int unpaidTotal;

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

  Future<TechWork> work() async => TechWork.fromJson(await api.get<Map<String, dynamic>>('/api/me/work'));
}

final technicianRepositoryProvider = Provider<TechnicianRepository>(
  (ref) => TechnicianRepository(ref.watch(apiClientProvider)),
);

final techWorkProvider = FutureProvider.autoDispose<TechWork>((ref) => ref.watch(technicianRepositoryProvider).work());
