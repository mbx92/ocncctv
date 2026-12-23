import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart';
import '../../widgets/common.dart';
import 'finance_data.dart';
import 'finance_screen.dart' show PlStatement;

enum ReportView {
  pl('Laba rugi'),
  projects('Per proyek'),
  expenses('Pengeluaran'),
  monthly('12 bulan');

  const ReportView(this.label);

  final String label;
}

Color get _revenueColor => Accent.c500;
Color get _profitColor => Palette.green600;
Color get _lossColor => Palette.red600;

/// Laporan (sama dengan halaman Laporan di web): rentang tanggal bebas + laba rugi, per proyek,
/// pengeluaran per kategori, dan tren 12 bulan.
class ReportTab extends ConsumerStatefulWidget {
  const ReportTab({super.key});

  @override
  ConsumerState<ReportTab> createState() => _ReportTabState();
}

class _ReportTabState extends ConsumerState<ReportTab> {
  ReportView _view = ReportView.pl;

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: ref.read(reportRangeProvider),
      helpText: 'Rentang laporan',
      saveText: 'Terapkan',
    );
    if (picked != null) ref.read(reportRangeProvider.notifier).set(picked);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final range = ref.watch(reportRangeProvider);
    final preset = ReportPreset.values.where((p) {
      final r = p.range();
      return r.start == range.start && r.end == range.end;
    }).firstOrNull;

    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final p in ReportPreset.values)
              PillChip(
                key: Key('report-preset-${p.name}'),
                label: p.label,
                selected: preset == p,
                onTap: () => ref.read(reportRangeProvider.notifier).set(p.range()),
              ),
            OutlinedButton.icon(
              key: const Key('report-range'),
              onPressed: _pickRange,
              icon: const Icon(HeroiconsOutline.calendarDays, size: 18),
              label: Text(formatRange(range.start, range.end)),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SegmentedTabs<ReportView>(
          values: ReportView.values,
          value: _view,
          label: (v) => v.label,
          keyPrefix: 'report-view',
          onChanged: (v) => setState(() => _view = v),
        ),
        const SizedBox(height: 16),
        switch (_view) {
          ReportView.pl => const _PlView(),
          ReportView.projects => const _ProjectsView(),
          ReportView.expenses => const _ExpensesView(),
          ReportView.monthly => const _MonthlyView(),
        },
        const SizedBox(height: 8),
        if (_view == ReportView.monthly)
          Text(
            'Tren selalu 12 bulan terakhir, tidak mengikuti rentang di atas.',
            style: AppFonts.sans(size: 12, color: t.textMuted),
          ),
      ],
    );
  }
}

Widget _load<T>(WidgetRef ref, AsyncValue<T> v, VoidCallback retry, Widget Function(T) build) => switch (v) {
  AsyncValue(:final error?) when !v.hasValue => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40),
    child: ErrorView(error: error, onRetry: retry),
  ),
  AsyncValue(:final value?) => build(value),
  _ => const Padding(padding: EdgeInsets.symmetric(vertical: 60), child: LoadingView()),
};

class _PlView extends ConsumerWidget {
  const _PlView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _load(ref, ref.watch(reportSummaryProvider), () => ref.invalidate(reportSummaryProvider), (p) {
      return Column(
        key: const Key('report-pl'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatStrip([
            Stat('Penjualan bersih', formatIDR(p.netRevenue), note: '${p.orderCount} penjualan'),
            Stat('Laba kotor', formatIDR(p.grossProfit), note: 'margin ${formatPercent(p.grossProfitPercent)}'),
            Stat('Biaya operasional', formatIDR(p.operatingExpenses), note: 'tanpa beli stok dan aset'),
            Stat(
              'Laba bersih',
              formatIDR(p.netProfit),
              note: 'margin ${formatPercent(p.netProfitPercent)}',
              valueColor: p.netProfit < 0 ? Palette.red600 : null,
            ),
          ]),
          const SizedBox(height: 20),
          PlStatement(p: p, period: 'periode ini'),
        ],
      );
    });
  }
}

class _ProjectsView extends ConsumerWidget {
  const _ProjectsView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _load(ref, ref.watch(reportProjectsProvider), () => ref.invalidate(reportProjectsProvider), (rows) {
      if (rows.isEmpty) return const _Empty('Belum ada penjualan di rentang ini.');
      final top = rows.take(8).toList();
      final maxAbs = top.map((r) => r.netMargin.abs()).fold<int>(1, math.max);
      final compact = MediaQuery.sizeOf(context).width < 1000;
      return Column(
        key: const Key('report-projects'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Panel(
            title: 'Margin bersih teratas',
            child: Column(
              children: [
                for (final r in top) BarLine(r.name, formatIDR(r.netMargin), math.max(0, r.netMargin) / maxAbs),
              ],
            ),
          ),
          const SizedBox(height: 20),
          AppTable(
            title: 'Semua proyek',
            cols: [
              const Col('Proyek'),
              if (!compact) const Col('Penjualan', width: 90, right: true),
              const Col('Pendapatan', width: 140, right: true),
              if (!compact) const Col('Modal', width: 140, right: true),
              const Col('Margin', width: 140, right: true),
              const Col('Persen', width: 80, right: true),
            ],
            rows: [
              for (final r in rows)
                TableLine([
                  CellTitle(r.name),
                  if (!compact) '${r.orders}',
                  CellMoney(formatIDR(r.netRevenue), strong: false),
                  if (!compact) CellMoney(formatIDR(r.cost), strong: false),
                  CellMoney(formatIDR(r.netMargin), color: r.netMargin < 0 ? Palette.red600 : null),
                  formatPercent(r.netMarginPercent),
                ]),
            ],
          ),
        ],
      );
    });
  }
}

class _ExpensesView extends ConsumerWidget {
  const _ExpensesView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _load(ref, ref.watch(reportExpensesProvider), () => ref.invalidate(reportExpensesProvider), (r) {
      if (r.categories.isEmpty) return const _Empty('Belum ada pengeluaran di rentang ini.');
      final max = math.max(1, r.categories.first.amount);
      return Column(
        key: const Key('report-expenses'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatStrip([
            Stat('Total pengeluaran', formatIDR(r.total), note: '${r.entryCount} catatan'),
            Stat(
              'Kategori terbesar',
              formatIDR(r.categories.first.amount),
              note: '${r.categories.first.name}, ${r.categories.first.percent}%',
            ),
          ]),
          const SizedBox(height: 20),
          Panel(
            title: 'Per kategori',
            child: Column(
              children: [
                for (final c in r.categories)
                  BarLine('${c.name}, ${c.count} catatan', '${formatIDR(c.amount)}, ${c.percent}%', c.amount / max),
              ],
            ),
          ),
        ],
      );
    });
  }
}

class _MonthlyView extends ConsumerWidget {
  const _MonthlyView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _load(ref, ref.watch(reportMonthlyProvider), () => ref.invalidate(reportMonthlyProvider), (rows) {
      final compact = MediaQuery.sizeOf(context).width < 1000;
      return Column(
        key: const Key('report-monthly'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Panel(
            title: 'Pendapatan dan laba bersih 12 bulan',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Legend(color: _revenueColor, label: 'Pendapatan bersih'),
                const SizedBox(width: 12),
                _Legend(color: _profitColor, label: 'Laba bersih'),
              ],
            ),
            child: SizedBox(height: 260, child: _MonthlyChart(rows: rows)),
          ),
          const SizedBox(height: 20),
          AppTable(
            cols: [
              const Col('Bulan'),
              const Col('Pendapatan', width: 140, right: true),
              if (!compact) const Col('Laba kotor', width: 140, right: true),
              if (!compact) const Col('Biaya operasional', width: 150, right: true),
              const Col('Laba bersih', width: 140, right: true),
            ],
            rows: [
              for (final m in rows.reversed)
                TableLine([
                  formatMonth(m.month),
                  CellMoney(formatIDR(m.netRevenue), strong: false),
                  if (!compact) CellMoney(formatIDR(m.grossProfit), strong: false),
                  if (!compact) CellMoney(formatIDR(m.operatingExpenses), strong: false),
                  CellMoney(formatIDR(m.netProfit), color: m.netProfit < 0 ? Palette.red600 : null),
                ]),
            ],
          ),
        ],
      );
    });
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
      ),
      const SizedBox(width: 6),
      Text(label, style: AppFonts.sans(size: 12, color: context.tokens.textMuted)),
    ],
  );
}

/// Batang per bulan: revenue bersih (biru) dan laba bersih (hijau/merah, bisa negatif di bawah garis nol).
class _MonthlyChart extends StatelessWidget {
  const _MonthlyChart({required this.rows});

  final List<MonthReport> rows;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final maxUp = rows.fold<int>(1, (m, r) => math.max(m, math.max(r.netRevenue, r.netProfit)));
    final maxDown = rows.fold<int>(0, (m, r) => math.max(m, -math.min(0, r.netProfit)));
    return LayoutBuilder(
      builder: (context, c) {
        const labelH = 24.0;
        final plot = c.maxHeight - labelH;
        final zeroY = plot * maxUp / (maxUp + maxDown);
        double h(int v) => v.abs() / (maxUp + maxDown) * plot;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final r in rows)
              Expanded(
                child: Tooltip(
                  message:
                      '${monthNamesLong[r.month.month - 1]} ${r.month.year}\nPendapatan ${formatIDR(r.netRevenue)}\nLaba ${formatIDR(r.netProfit)}',
                  child: Column(
                    children: [
                      SizedBox(
                        height: plot,
                        child: Stack(
                          children: [
                            Positioned(
                              left: 0,
                              right: 0,
                              top: zeroY,
                              child: Container(height: 1, color: t.border),
                            ),
                            Positioned(
                              left: 0,
                              right: 0,
                              top: 0,
                              height: plot,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _bar(top: zeroY - h(r.netRevenue), height: h(r.netRevenue), color: _revenueColor),
                                  const SizedBox(width: 3),
                                  _bar(
                                    top: r.netProfit >= 0 ? zeroY - h(r.netProfit) : zeroY,
                                    height: h(r.netProfit),
                                    color: r.netProfit >= 0 ? _profitColor : _lossColor,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        height: labelH,
                        child: Center(
                          child: Text(
                            '${monthNamesLong[r.month.month - 1].substring(0, 3)}',
                            style: AppFonts.sans(size: 12, color: t.textMuted),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _bar({required double top, required double height, required Color color}) => Padding(
    padding: EdgeInsets.only(top: math.max(0, top)),
    child: Container(
      width: 12,
      height: math.max(height, 1),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Panel(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Text(text, style: AppFonts.sans(size: 14, color: context.tokens.textMuted)),
      ),
    ),
  );
}
