import 'package:flutter/material.dart' show DateTimeRange;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../widgets/common.dart' show Tone;

/// Status RAB — sama dengan `utils/rab.js` (termasuk status lama yang dipetakan).
enum RabStatus {
  draft('Draft', Tone.gray),
  sent('Dikirim', Tone.amber),
  deal('Deal', Tone.green),
  lost('Tidak deal', Tone.red);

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

/// Penawaran terkirim yang belum dijawab selama ini perlu ditanyakan lagi (sama dengan `utils/rabView.js`).
const rabFollowUpDays = 5;

/// Angka di atas daftar RAB (sama dengan `rabSummary()` di web).
class RabSummary {
  RabSummary(List<RabOrder> rows, [DateTime? now]) {
    final today = now ?? DateTime.now();
    int total(Iterable<RabOrder> l) => l.fold(0, (s, r) => s + r.totalSale);
    final sent = rows.where((r) => r.status == RabStatus.sent);
    final deal = rows.where((r) => r.status == RabStatus.deal);
    final month = deal.where((r) {
      final d = r.dealDate ?? r.date;
      return d.year == today.year && d.month == today.month;
    });
    waiting = total(sent);
    waitingCount = sent.length;
    dealMonth = total(month);
    dealMonthCount = month.length;
    dealCount = deal.length;
    answered = deal.length + rows.where((r) => r.status == RabStatus.lost).length;
    stale = sent.where((r) => r.isStale(today)).length;
  }

  late final int waiting, waitingCount, dealMonth, dealMonthCount, dealCount, answered, stale;

  int? get dealPercent => answered == 0 ? null : (dealCount / answered * 100).round();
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
    this.dealDate,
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
      dealDate: parseYmd(j['dealDate']),
    );
  }

  final int id;
  final DateTime date;
  final String title;
  final String customerName;
  final RabStatus status;
  final JobType? jobType;
  final int totalSale;

  final DateTime? dealDate;

  /// Penawaran terkirim yang sudah lama belum dijawab.
  bool isStale([DateTime? now]) =>
      status == RabStatus.sent && (now ?? DateTime.now()).difference(date).inDays >= rabFollowUpDays;

  /// Ringkasan isi RAB, mis. "12 Kamera IP 4MP, 1 NVR 16ch, 3 item lain".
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
    return '$q ${l['name'] ?? 'item'}';
  }).toList();
  final rest = lines.length - pick.length;
  return [...pick, if (rest > 0) '$rest item lain'].join(', ');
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

class RabTypeFilter extends Notifier<JobType?> {
  @override
  JobType? build() => null;

  void set(JobType? t) => state = t;
}

final rabTypeFilterProvider = NotifierProvider<RabTypeFilter, JobType?>(RabTypeFilter.new);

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
