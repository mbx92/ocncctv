import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/providers.dart';
import '../rab/rab_detail_data.dart';

int _int(Object? v) => (v is num) ? v.round() : (num.tryParse('${v ?? ''}')?.round() ?? 0);
String? _str(Object? v) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? null : s;
}

/// "PKT-0007" — sama dengan `packageNumberFor()` di server.
String packageNumber(int id) => 'PKT-${id.toString().padLeft(4, '0')}';

/// Baris daftar `GET /api/packages`.
class PackageSummary {
  const PackageSummary({
    required this.id,
    required this.name,
    required this.lineCount,
    required this.totalSale,
    required this.totalCost,
    this.description,
  });

  factory PackageSummary.fromJson(Map<String, dynamic> j) => PackageSummary(
    id: _int(j['id']),
    name: '${j['name'] ?? ''}',
    description: _str(j['description']),
    lineCount: _int(j['lineCount']),
    totalSale: _int(j['totalSale']),
    totalCost: _int(j['totalCost']),
  );

  final int id;
  final String name;
  final String? description;
  final int lineCount;
  final int totalSale;
  final int totalCost;

  int get margin => totalSale - totalCost;

  bool matches(String q) {
    final s = q.trim().toLowerCase();
    return s.isEmpty || name.toLowerCase().contains(s) || (description?.toLowerCase().contains(s) ?? false);
  }
}

/// Detail `GET /api/packages/:id` — baris memakai format yang sama dengan RAB.
class PackageDetail {
  const PackageDetail({
    required this.id,
    required this.name,
    required this.description,
    required this.notes,
    required this.lines,
  });

  factory PackageDetail.fromJson(Map<String, dynamic> j) => PackageDetail(
    id: _int(j['id']),
    name: '${j['name'] ?? ''}',
    description: '${j['description'] ?? ''}',
    notes: '${j['notes'] ?? ''}',
    lines: [for (final l in (j['lines'] as List? ?? const []).whereType<Map<String, dynamic>>()) RabLine.fromJson(l)],
  );

  final int id;
  final String name;
  final String description;
  final String notes;
  final List<RabLine> lines;

  Map<String, dynamic> toSaveJson() => {
    'name': name.trim(),
    'description': description.trim(),
    'notes': notes.trim(),
    'lines': [for (final l in lines) l.toJson()],
  };

  PackageDetail copyWith({String? name, String? description, String? notes, List<RabLine>? lines}) => PackageDetail(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    notes: notes ?? this.notes,
    lines: lines ?? this.lines,
  );
}

/// Jual, modal, margin dari baris (barang + jasa; jasa tanpa modal).
class PackageTotals {
  const PackageTotals({required this.sale, required this.cost});

  factory PackageTotals.of(List<RabLine> lines) =>
      PackageTotals(sale: lines.fold(0, (s, l) => s + l.amount), cost: lines.fold(0, (s, l) => s + l.cost));

  final int sale;
  final int cost;
  int get margin => sale - cost;
  double get marginPercent => sale == 0 ? 0 : margin / sale * 100;
}

class PackageRepository {
  PackageRepository(this.api);

  final ApiClient api;

  Future<List<PackageSummary>> list() async {
    final j = await api.get<List<dynamic>>('/api/packages');
    return [for (final r in j.whereType<Map<String, dynamic>>()) PackageSummary.fromJson(r)];
  }

  Future<PackageDetail> fetch(int id) async =>
      PackageDetail.fromJson(await api.get<Map<String, dynamic>>('/api/packages/$id'));

  Future<int> create({required String name, String description = ''}) async {
    final j = await api.post<Map<String, dynamic>>(
      '/api/packages',
      body: {'name': name.trim(), 'description': description.trim(), 'lines': const <Object>[]},
    );
    return _int(j['id']);
  }

  Future<PackageDetail> save(PackageDetail p) async =>
      PackageDetail.fromJson(await api.put<Map<String, dynamic>>('/api/packages/${p.id}', body: p.toSaveJson()));

  /// Perbarui harga baris dari katalog / stok / jasa terbaru (margin & pembulatan dari Pengaturan).
  Future<PackageDetail> syncPrices(int id) async =>
      PackageDetail.fromJson(await api.post<Map<String, dynamic>>('/api/packages/$id/sync'));

  Future<void> delete(int id) => api.delete<Object?>('/api/packages/$id');

  Future<ShareLink> share(int id) async {
    final j = await api.post<Map<String, dynamic>>('/api/packages/$id/share', body: const {});
    return ShareLink(path: '${j['path']}', expiresAt: DateTime.tryParse('${j['expiresAt'] ?? ''}')?.toLocal());
  }
}

final packageRepositoryProvider = Provider<PackageRepository>((ref) => PackageRepository(ref.watch(apiClientProvider)));

final packageListProvider = FutureProvider.autoDispose<List<PackageSummary>>(
  (ref) => ref.watch(packageRepositoryProvider).list(),
);

final packageDetailProvider = FutureProvider.autoDispose.family<PackageDetail, int>(
  (ref, id) => ref.watch(packageRepositoryProvider).fetch(id),
);
