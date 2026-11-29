import 'dart:ui' show Color;

import 'package:flutter/material.dart' show DateTimeRange;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/providers.dart';
import '../sales/sales_data.dart' show monthRange;

int _int(Object? v) => (v is num) ? v.round() : (num.tryParse('${v ?? ''}')?.round() ?? 0);
double _num(Object? v) => (v is num) ? v.toDouble() : (num.tryParse('${v ?? ''}')?.toDouble() ?? 0);
String? _str(Object? v) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? null : s;
}

/// "#0f766e" → Color (null bila tidak valid).
Color? parseHexColor(String? hex) {
  final h = (hex ?? '').replaceAll('#', '').trim();
  if (h.length != 6) return null;
  final v = int.tryParse(h, radix: 16);
  return v == null ? null : Color(0xFF000000 | v);
}

class ExpenseCategory {
  const ExpenseCategory({required this.key, required this.name, this.color});

  factory ExpenseCategory.fromJson(Map<String, dynamic> j) =>
      ExpenseCategory(key: '${j['key']}', name: '${j['name'] ?? j['key']}', color: parseHexColor(_str(j['color'])));

  final String key;
  final String name;
  final Color? color;
}

/// `GET /api/reports/summary` — laba rugi periode.
class ProfitLoss {
  const ProfitLoss({
    required this.orderCount,
    required this.grossRevenue,
    required this.discounts,
    required this.netRevenue,
    required this.cogs,
    required this.grossProfit,
    required this.grossProfitPercent,
    required this.operatingExpenses,
    required this.netProfit,
    required this.netProfitPercent,
    required this.totalCashOut,
    required this.byCategory,
  });

  factory ProfitLoss.fromJson(Map<String, dynamic> j) => ProfitLoss(
    orderCount: _int(j['orderCount']),
    grossRevenue: _int(j['grossRevenue']),
    discounts: _int(j['discounts']),
    netRevenue: _int(j['netRevenue']),
    cogs: _int(j['cogs']),
    grossProfit: _int(j['grossProfit']),
    grossProfitPercent: _num(j['grossProfitPercent']),
    operatingExpenses: _int(j['operatingExpenses']),
    netProfit: _int(j['netProfit']),
    netProfitPercent: _num(j['netProfitPercent']),
    totalCashOut: _int(j['totalCashOut']),
    byCategory: {for (final e in ((j['expensesByCategory'] as Map?) ?? const {}).entries) '${e.key}': _int(e.value)},
  );

  final int orderCount;
  final int grossRevenue;
  final int discounts;
  final int netRevenue;
  final int cogs;
  final int grossProfit;
  final double grossProfitPercent;
  final int operatingExpenses;
  final int netProfit;
  final double netProfitPercent;
  final int totalCashOut;

  /// key kategori → jumlah.
  final Map<String, int> byCategory;
}

class Expense {
  const Expense({
    required this.id,
    required this.date,
    required this.category,
    required this.categoryName,
    required this.description,
    required this.amount,
    this.color,
    this.projectName,
    this.technicianName,
  });

  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
    id: _int(j['id']),
    date: parseYmd(j['date']) ?? DateTime.now(),
    category: '${j['category'] ?? 'other'}',
    categoryName: _str(j['categoryName']) ?? '${j['category'] ?? 'Lainnya'}',
    description: '${j['description'] ?? ''}',
    amount: _int(j['amount']),
    color: parseHexColor(_str(j['categoryColor'])),
    projectName: _str(j['productName']),
    technicianName: _str(j['technicianName']),
  );

  final int id;
  final DateTime date;
  final String category;
  final String categoryName;
  final String description;
  final int amount;
  final Color? color;
  final String? projectName;
  final String? technicianName;
}

class CapitalTx {
  const CapitalTx({required this.id, required this.date, required this.deposit, required this.amount, this.notes});

  factory CapitalTx.fromJson(Map<String, dynamic> j) => CapitalTx(
    id: _int(j['id']),
    date: parseYmd(j['date']) ?? DateTime.now(),
    deposit: j['type'] != 'withdrawal',
    amount: _int(j['amount']),
    notes: _str(j['notes']),
  );

  final int id;
  final DateTime date;
  final bool deposit;
  final int amount;
  final String? notes;
}

/// `GET /api/capital` — posisi modal & kas (sepanjang waktu).
class CapitalSummary {
  const CapitalSummary({
    required this.transactions,
    required this.totalDeposit,
    required this.totalWithdrawal,
    required this.netCapital,
    required this.salesRevenue,
    required this.salesReceivable,
    required this.totalExpenses,
    required this.equipmentAssets,
    required this.estimatedCash,
  });

  factory CapitalSummary.fromJson(Map<String, dynamic> j) {
    final s = (j['summary'] as Map?)?.cast<String, dynamic>() ?? const {};
    return CapitalSummary(
      transactions: [
        for (final r in (j['transactions'] as List? ?? const []).whereType<Map<String, dynamic>>())
          CapitalTx.fromJson(r),
      ],
      totalDeposit: _int(s['totalDeposit']),
      totalWithdrawal: _int(s['totalWithdrawal']),
      netCapital: _int(s['netCapital']),
      salesRevenue: _int(s['salesRevenue']),
      salesReceivable: _int(s['salesReceivable']),
      totalExpenses: _int(s['totalExpenses']),
      equipmentAssets: _int(s['equipmentAssets']),
      estimatedCash: _int(s['estimatedCash']),
    );
  }

  final List<CapitalTx> transactions;
  final int totalDeposit;
  final int totalWithdrawal;
  final int netCapital;
  final int salesRevenue;
  final int salesReceivable;
  final int totalExpenses;
  final int equipmentAssets;
  final int estimatedCash;
}

/// Satu baris `GET /api/reports/products` (per proyek / RAB).
class ProjectReport {
  const ProjectReport({
    required this.name,
    required this.orders,
    required this.grossRevenue,
    required this.netRevenue,
    required this.cost,
    required this.netMargin,
    required this.netMarginPercent,
  });

  factory ProjectReport.fromJson(Map<String, dynamic> j) => ProjectReport(
    name: '${j['productName'] ?? '-'}',
    orders: _int(j['orders']),
    grossRevenue: _int(j['grossRevenue']),
    netRevenue: _int(j['netRevenue']),
    cost: _int(j['totalHpp']),
    netMargin: _int(j['netMargin']),
    netMarginPercent: _num(j['netMarginPercent']),
  );

  final String name;
  final int orders;
  final int grossRevenue;
  final int netRevenue;
  final int cost;
  final int netMargin;
  final double netMarginPercent;
}

class ExpenseCategoryTotal {
  const ExpenseCategoryTotal({
    required this.key,
    required this.name,
    required this.count,
    required this.amount,
    required this.percent,
    this.color,
  });

  factory ExpenseCategoryTotal.fromJson(Map<String, dynamic> j) => ExpenseCategoryTotal(
    key: '${j['category'] ?? 'other'}',
    name: '${j['name'] ?? j['category'] ?? 'Lainnya'}',
    count: _int(j['count']),
    amount: _int(j['amount']),
    percent: _int(j['percent']),
    color: parseHexColor(_str(j['color'])),
  );

  final String key;
  final String name;
  final int count;
  final int amount;
  final int percent;
  final Color? color;
}

/// `GET /api/reports/expenses` — rekap per kategori pada rentang tanggal.
class ExpenseReport {
  const ExpenseReport({required this.total, required this.entryCount, required this.categories});

  factory ExpenseReport.fromJson(Map<String, dynamic> j) => ExpenseReport(
    total: _int(j['total']),
    entryCount: _int(j['entryCount']),
    categories: [
      for (final c in (j['categories'] as List? ?? const []).whereType<Map<String, dynamic>>())
        ExpenseCategoryTotal.fromJson(c),
    ],
  );

  final int total;
  final int entryCount;
  final List<ExpenseCategoryTotal> categories;
}

/// Satu bulan `GET /api/reports/monthly`.
class MonthReport {
  const MonthReport({
    required this.month,
    required this.orders,
    required this.netRevenue,
    required this.cogs,
    required this.grossProfit,
    required this.operatingExpenses,
    required this.netProfit,
    required this.netProfitPercent,
  });

  factory MonthReport.fromJson(Map<String, dynamic> j) {
    final key = '${j['month'] ?? ''}';
    final parts = key.split('-');
    return MonthReport(
      month: parts.length == 2 ? DateTime(int.parse(parts[0]), int.parse(parts[1])) : DateTime.now(),
      orders: _int(j['orders']),
      netRevenue: _int(j['netRevenue']),
      cogs: _int(j['cogs']),
      grossProfit: _int(j['grossProfit']),
      operatingExpenses: _int(j['operatingExpenses']),
      netProfit: _int(j['netProfit']),
      netProfitPercent: _num(j['netProfitPercent']),
    );
  }

  final DateTime month;
  final int orders;
  final int netRevenue;
  final int cogs;
  final int grossProfit;
  final int operatingExpenses;
  final int netProfit;
  final double netProfitPercent;
}

/// Rentang cepat laporan (sama dengan tombol di web).
enum ReportPreset {
  thisMonth('Bulan ini'),
  last30('30 hari'),
  thisYear('Tahun ini');

  const ReportPreset(this.label);

  final String label;

  DateTimeRange range([DateTime? now]) {
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    return switch (this) {
      ReportPreset.thisMonth => DateTimeRange(start: DateTime(n.year, n.month), end: today),
      ReportPreset.last30 => DateTimeRange(start: today.subtract(const Duration(days: 29)), end: today),
      ReportPreset.thisYear => DateTimeRange(start: DateTime(n.year), end: today),
    };
  }
}

class FinanceRepository {
  FinanceRepository(this.api);

  final ApiClient api;

  Map<String, dynamic> _range(DateTimeRange r) => {'dateFrom': toYmd(r.start), 'dateTo': toYmd(r.end)};

  Future<ProfitLoss> summary(DateTimeRange r) async =>
      ProfitLoss.fromJson(await api.get<Map<String, dynamic>>('/api/reports/summary', query: _range(r)));

  Future<List<Expense>> expenses(DateTimeRange r) async {
    final j = await api.get<List<dynamic>>('/api/expenses', query: _range(r));
    return [for (final e in j.whereType<Map<String, dynamic>>()) Expense.fromJson(e)];
  }

  Future<List<ExpenseCategory>> categories() async {
    final j = await api.get<List<dynamic>>('/api/expense-categories');
    return [for (final e in j.whereType<Map<String, dynamic>>()) ExpenseCategory.fromJson(e)];
  }

  Future<void> addExpense({
    required DateTime date,
    required String category,
    required String description,
    required int amount,
    int? projectId,
    int? technicianId,
  }) => api.post<Object?>(
    '/api/expenses',
    body: {
      'date': toYmd(date),
      'category': category,
      'description': description.trim(),
      'amount': amount,
      'relatedProductId': ?projectId,
      'technicianId': ?technicianId,
    },
  );

  Future<void> deleteExpense(int id) => api.delete<Object?>('/api/expenses/$id');

  Future<List<ProjectReport>> projectReport(DateTimeRange r) async {
    final j = await api.get<List<dynamic>>('/api/reports/products', query: _range(r));
    return [for (final e in j.whereType<Map<String, dynamic>>()) ProjectReport.fromJson(e)];
  }

  Future<ExpenseReport> expenseReport(DateTimeRange r) async =>
      ExpenseReport.fromJson(await api.get<Map<String, dynamic>>('/api/reports/expenses', query: _range(r)));

  Future<List<MonthReport>> monthly({int months = 12}) async {
    final j = await api.get<List<dynamic>>('/api/reports/monthly', query: {'months': months});
    return [for (final e in j.whereType<Map<String, dynamic>>()) MonthReport.fromJson(e)];
  }

  Future<CapitalSummary> capital() async =>
      CapitalSummary.fromJson(await api.get<Map<String, dynamic>>('/api/capital'));

  Future<void> addCapital({required DateTime date, required bool deposit, required int amount, String notes = ''}) =>
      api.post<Object?>(
        '/api/capital',
        body: {
          'date': toYmd(date),
          'type': deposit ? 'deposit' : 'withdrawal',
          'amount': amount,
          'notes': notes.trim(),
        },
      );
}

final financeRepositoryProvider = Provider<FinanceRepository>((ref) => FinanceRepository(ref.watch(apiClientProvider)));

class FinanceMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  void shift(int months) => state = DateTime(state.year, state.month + months);
}

final financeMonthProvider = NotifierProvider<FinanceMonthNotifier, DateTime>(FinanceMonthNotifier.new);

final profitLossProvider = FutureProvider.autoDispose<ProfitLoss>(
  (ref) => ref.watch(financeRepositoryProvider).summary(monthRange(ref.watch(financeMonthProvider))),
);

final expensesProvider = FutureProvider.autoDispose<List<Expense>>(
  (ref) => ref.watch(financeRepositoryProvider).expenses(monthRange(ref.watch(financeMonthProvider))),
);

final expenseCategoriesProvider = FutureProvider.autoDispose<List<ExpenseCategory>>(
  (ref) => ref.watch(financeRepositoryProvider).categories(),
);

final capitalProvider = FutureProvider.autoDispose<CapitalSummary>(
  (ref) => ref.watch(financeRepositoryProvider).capital(),
);

/// Rentang laporan (tab Laporan), bawaan: bulan ini.
class ReportRangeNotifier extends Notifier<DateTimeRange> {
  @override
  DateTimeRange build() => ReportPreset.thisMonth.range();

  void set(DateTimeRange r) => state = r;
}

final reportRangeProvider = NotifierProvider<ReportRangeNotifier, DateTimeRange>(ReportRangeNotifier.new);

final reportSummaryProvider = FutureProvider.autoDispose<ProfitLoss>(
  (ref) => ref.watch(financeRepositoryProvider).summary(ref.watch(reportRangeProvider)),
);

final reportProjectsProvider = FutureProvider.autoDispose<List<ProjectReport>>(
  (ref) => ref.watch(financeRepositoryProvider).projectReport(ref.watch(reportRangeProvider)),
);

final reportExpensesProvider = FutureProvider.autoDispose<ExpenseReport>(
  (ref) => ref.watch(financeRepositoryProvider).expenseReport(ref.watch(reportRangeProvider)),
);

final reportMonthlyProvider = FutureProvider.autoDispose<List<MonthReport>>(
  (ref) => ref.watch(financeRepositoryProvider).monthly(),
);
