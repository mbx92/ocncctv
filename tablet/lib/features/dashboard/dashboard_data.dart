import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../widgets/schedule_board.dart';

num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;
int _i(Object? v) => _n(v).round();
Map<String, dynamic> _m(Object? v) => v is Map<String, dynamic> ? v : const {};
List<Map<String, dynamic>> _l(Object? v) => v is List ? v.whereType<Map<String, dynamic>>().toList() : const [];

/// "#0f766e" → Color; null bila tidak valid.
Color? parseHexColor(Object? v) {
  final s = '${v ?? ''}'.replaceFirst('#', '');
  if (s.length != 6) return null;
  final n = int.tryParse(s, radix: 16);
  return n == null ? null : Color(0xFF000000 | n);
}

class TopProject {
  const TopProject({required this.name, required this.netRevenue, required this.margin});

  final String name;
  final int netRevenue;
  final int margin;

  double get marginPercent => netRevenue == 0 ? 0 : margin / netRevenue * 100;
}

class ExpenseCategory {
  const ExpenseCategory({required this.name, required this.amount, required this.percent, this.color});

  final String name;
  final int amount;

  /// 0–100, relatif terhadap kategori terbesar (dari server).
  final int percent;
  final Color? color;
}

class RestockItem {
  const RestockItem({required this.name, required this.detail, required this.empty});

  final String name;
  final String detail;
  final bool empty;
}

/// Respons `GET /api/dashboard`, hanya bagian yang dipakai layar U2.
class DashboardData {
  const DashboardData({
    required this.from,
    required this.to,
    required this.netRevenue,
    required this.netProfit,
    required this.netProfitPercent,
    required this.totalCashOut,
    required this.estimatedCash,
    required this.vsNetRevenue,
    required this.vsNetProfit,
    required this.vsCashOut,
    required this.projectsActive,
    required this.projectsWaiting,
    required this.projectsDone,
    required this.topProjects,
    required this.expenseCategories,
    required this.restock,
    this.schedule = const [],
    this.running = const [],
    this.actions = const [],
    this.receivable = 0,
    this.overdueCount = 0,
  });

  /// Batas stok produk "menipis" — sama dengan PACKAGING_LOW_STOCK di server.
  static const productLowStock = 10;

  factory DashboardData.fromJson(Map<String, dynamic> j) {
    final range = _m(j['range']);
    final pl = _m(j['pl']);
    final vs = _m(j['vsPrev']);
    final inv = _m(j['inventory']);
    final cap = _m(j['capital']);
    final now = DateTime.now();

    final restock = <RestockItem>[
      for (final m in _l(j['lowMaterials']))
        RestockItem(
          name: '${m['name']}',
          detail: 'sisa ${formatNumber(_n(m['stockQuantity']))} ${m['unit'] ?? ''}'.trim(),
          empty: m['stockStatus'] == 'empty',
        ),
      for (final p in _l(j['lowPackaging']))
        RestockItem(
          name: '${p['name']}',
          detail: 'sisa ${formatNumber(_n(p['stockQuantity']))} ${p['unit'] ?? 'pcs'}',
          empty: _n(p['stockQuantity']) <= 0,
        ),
    ]..sort((a, b) => a.empty == b.empty ? a.name.compareTo(b.name) : (a.empty ? -1 : 1));

    return DashboardData(
      from: parseYmd(range['from']) ?? DateTime(now.year, now.month),
      to: parseYmd(range['to']) ?? now,
      netRevenue: _i(pl['netRevenue']),
      netProfit: _i(pl['netProfit']),
      netProfitPercent: _n(pl['netProfitPercent']).toDouble(),
      totalCashOut: _i(pl['totalCashOut']),
      estimatedCash: _i(cap['estimatedCash']),
      vsNetRevenue: vs['netRevenue'] == null ? null : _i(vs['netRevenue']),
      vsNetProfit: vs['netProfit'] == null ? null : _i(vs['netProfit']),
      vsCashOut: vs['totalCashOut'] == null ? null : _i(vs['totalCashOut']),
      projectsActive: _i(inv['productsActive']),
      projectsWaiting: _i(inv['productsWaiting']),
      projectsDone: _i(inv['productsDone']),
      topProjects: [
        for (final p in _l(j['topProducts']))
          TopProject(name: '${p['productName'] ?? '-'}', netRevenue: _i(p['netRevenue']), margin: _i(p['margin'])),
      ],
      expenseCategories: [
        for (final c in _l(j['expensesByCategory']))
          ExpenseCategory(
            name: '${c['name'] ?? c['category']}',
            amount: _i(c['amount']),
            percent: _i(c['percent']).clamp(0, 100),
            color: parseHexColor(c['color']),
          ),
      ],
      restock: restock,
      schedule: [for (final s in _l(j['schedule'])) ScheduleItem.fromJson(s)],
      running: [for (final r in _l(j['running'])) RunningProject.fromJson(r)],
      actions: [for (final a in _l(j['actions'])) DashboardAction.fromJson(a)],
      receivable: _i(_m(j['receivables'])['total']),
      overdueCount: _i(_m(j['receivables'])['overdueCount']),
    );
  }

  final DateTime from;
  final DateTime to;
  final int netRevenue;
  final int netProfit;
  final double netProfitPercent;
  final int totalCashOut;
  final int estimatedCash;
  final int? vsNetRevenue;
  final int? vsNetProfit;
  final int? vsCashOut;
  final int projectsActive;
  final int projectsWaiting;
  final int projectsDone;
  final List<TopProject> topProjects;
  final List<ExpenseCategory> expenseCategories;
  final List<RestockItem> restock;
  final List<ScheduleItem> schedule;
  final List<RunningProject> running;
  final List<DashboardAction> actions;
  final int receivable;
  final int overdueCount;
}

/// Proyek CCTV atau sistem yang sedang dikerjakan.
class RunningProject {
  RunningProject.fromJson(Map<String, dynamic> j)
    : name = '${j['name'] ?? ''}',
      customer = '${j['customer'] ?? j['type'] ?? ''}',
      since = parseYmd(j['since']),
      value = _i(j['value']),
      paid = _i(j['paid']),
      to = '${j['to'] ?? '/projects'}';

  final String name;
  final String customer;
  final DateTime? since;
  final int value;
  final int paid;
  final String to;

  double get paidShare => value <= 0 ? 0 : paid / value;
}

/// Baris "Perlu tindakan": tagihan terlambat, penawaran belum dibalas, stok habis.
class DashboardAction {
  DashboardAction.fromJson(Map<String, dynamic> j)
    : group = '${j['group'] ?? ''}',
      title = '${j['title'] ?? ''}',
      body = '${j['body'] ?? ''}'.replaceAll(' · ', ', '),
      amount = j['amount'] == null ? null : _i(j['amount']),
      cta = '${j['cta'] ?? 'Buka'}',
      tone = '${j['tone'] ?? 'ink'}',
      to = '${j['to'] ?? '/'}';

  final String group;
  final String title;
  final String body;
  final int? amount;
  final String cta;
  final String tone;
  final String to;
}

/// Item `GET /api/reminders` (jadwal hari ini/besok, rencana proyek, tagihan jatuh tempo).
class Reminder {
  const Reminder({required this.kind, required this.title, required this.body, required this.urgent});

  factory Reminder.fromJson(Map<String, dynamic> j) => Reminder(
    kind: '${j['kind']}',
    title: '${j['title'] ?? ''}',
    body: '${j['body'] ?? ''}',
    urgent: j['urgent'] == true,
  );

  final String kind;
  final String title;
  final String body;

  /// true = hari ini (atau tagihan yang sudah jatuh tempo).
  final bool urgent;

  bool get isSchedule => kind == 'calendar' || kind == 'project';
}

final dashboardProvider = FutureProvider.autoDispose<DashboardData>((ref) async {
  final json = await ref.watch(apiClientProvider).get<Map<String, dynamic>>('/api/dashboard');
  return DashboardData.fromJson(json);
});

final remindersProvider = FutureProvider.autoDispose<List<Reminder>>((ref) async {
  final json = await ref.watch(apiClientProvider).get<List<dynamic>>('/api/reminders');
  return [for (final r in json.whereType<Map<String, dynamic>>()) Reminder.fromJson(r)];
});
