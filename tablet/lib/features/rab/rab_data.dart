import 'package:flutter/material.dart' show DateTimeRange;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../widgets/common.dart' show Tone;

/// Status RAB — sama dengan `utils/rab.js` (termasuk status lama yang dipetakan).
enum RabStatus {
  draft('Draft', Tone.amber),
  sent('Dikirim', Tone.sky),
  deal('Deal', Tone.green),
  lost('Tidak deal', Tone.gray);

  const RabStatus(this.label, this.tone);

  final String label;
  final Tone tone;

  static RabStatus parse(Object? raw) => switch ('$raw') {
    'sent' || 'ready' => RabStatus.sent,
    'deal' || 'delivered' => RabStatus.deal,
    'lost' || 'cancelled' => RabStatus.lost,
    _ => RabStatus.draft,
  };
}

enum JobType {
  install('Pasang baru', Tone.sky),
  maintenance('Maintenance', Tone.amber);

  const JobType(this.label, this.tone);

  final String label;
  final Tone tone;

  static JobType? parse(Object? raw) => switch ('$raw') {
    'install' => JobType.install,
    'maintenance' => JobType.maintenance,
    _ => null,
  };
}

class RabOrder {
  const RabOrder({
    required this.id,
    required this.date,
    required this.title,
    required this.customerName,
    required this.status,
    required this.jobType,
    required this.totalSale,
    required this.summary,
  });

  factory RabOrder.fromJson(Map<String, dynamic> j) {
    final lines = (j['lines'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? const [];
    return RabOrder(
      id: (j['id'] as num).toInt(),
      date: parseYmd(j['date']) ?? DateTime.now(),
      title: '${j['title'] ?? ''}',
      customerName: '${j['customerName'] ?? ''}',
      status: RabStatus.parse(j['status']),
      jobType: JobType.parse(j['jobType']),
      totalSale: (j['totalSale'] as num?)?.round() ?? 0,
      summary: summarizeLines(lines),
    );
  }

  final int id;
  final DateTime date;
  final String title;
  final String customerName;
  final RabStatus status;
  final JobType? jobType;
  final int totalSale;

  /// Ringkasan isi RAB untuk baris kedua, mis. "12× Kamera IP 4MP · 1× NVR 16ch +3".
  final String summary;

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return title.toLowerCase().contains(q) || customerName.toLowerCase().contains(q);
  }
}

String summarizeLines(List<Map<String, dynamic>> lines) {
  if (lines.isEmpty) return 'Belum ada item';
  final goods = lines.where((l) => l['lineType'] != 'service').toList();
  final pick = (goods.isEmpty ? lines : goods).take(2).map((l) {
    final qty = (l['quantity'] as num?) ?? 1;
    final q = qty == qty.roundToDouble() ? qty.round().toString() : qty.toString().replaceAll('.', ',');
    return '$q× ${l['name'] ?? 'item'}';
  }).toList();
  final rest = lines.length - pick.length;
  return rest > 0 ? '${pick.join(' · ')} +$rest' : pick.join(' · ');
}

/// Rentang tanggal daftar RAB. Bawaan: awal bulan ini s.d. hari ini (sama dengan desain K1).
/// Filter tanggal daftar RAB. null = semua tanggal (sama seperti web: Dari/Sampai kosong).
class RabRangeNotifier extends Notifier<DateTimeRange?> {
  @override
  DateTimeRange? build() => null;

  void set(DateTimeRange? range) => state = range;
}

final rabRangeProvider = NotifierProvider<RabRangeNotifier, DateTimeRange?>(RabRangeNotifier.new);

Map<String, String> rabListQuery(DateTimeRange? range) =>
    range == null ? const {} : {'dateFrom': toYmd(range.start), 'dateTo': toYmd(range.end)};

class RabStatusFilter extends Notifier<RabStatus?> {
  @override
  RabStatus? build() => null;

  void set(RabStatus? s) => state = s;
}

final rabStatusFilterProvider = NotifierProvider<RabStatusFilter, RabStatus?>(RabStatusFilter.new);

class RabQuery extends Notifier<String> {
  @override
  String build() => '';

  void set(String q) => state = q;
}

final rabQueryProvider = NotifierProvider<RabQuery, String>(RabQuery.new);

/// Semua RAB (dalam rentang tanggal bila diisi) (filter status & cari dilakukan di klien agar hitungan chip tetap akurat).
final rabListProvider = FutureProvider.autoDispose<List<RabOrder>>((ref) async {
  final range = ref.watch(rabRangeProvider);
  final json = await ref.watch(apiClientProvider).get<List<dynamic>>('/api/custom-orders', query: rabListQuery(range));
  return [for (final r in json.whereType<Map<String, dynamic>>()) RabOrder.fromJson(r)];
});
