import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import 'dashboard_data.dart';

/// U2 · Dashboard.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(dashboardProvider);
    final reminders = ref.watch(remindersProvider).value ?? const <Reminder>[];
    final d = data.value;

    Future<void> refresh() async {
      ref.invalidate(remindersProvider);
      ref.invalidate(dashboardProvider);
      try {
        await ref.read(dashboardProvider.future);
      } catch (_) {
        // Galat ditampilkan lewat state provider (ErrorView).
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Dashboard',
          subtitle: d == null ? 'Bulan berjalan' : '${formatRange(d.from, d.to)} · dibanding periode sama bulan lalu',
          actions: [
            OutlinedButton.icon(
              onPressed: () => context.go('/finance'),
              icon: const Icon(Icons.bar_chart, size: 16),
              label: const Text('Laporan'),
            ),
            SizedBox.square(
              dimension: 40,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: data.isLoading ? null : refresh,
                child: const Icon(Icons.refresh, size: 18),
              ),
            ),
          ],
        ),
        Expanded(
          child: switch (data) {
            AsyncValue(:final value?) => RefreshIndicator(
              onRefresh: refresh,
              child: _DashboardBody(data: value, reminders: reminders),
            ),
            AsyncValue(:final error?) => ErrorView(error: error, onRetry: refresh),
            _ => const LoadingView(),
          },
        ),
      ],
    );
  }
}

class _DashboardBody extends StatelessWidget {
  const _DashboardBody({required this.data, required this.reminders});

  final DashboardData data;
  final List<Reminder> reminders;

  @override
  Widget build(BuildContext context) {
    const gap = 16.0;
    final today = reminders.where((r) => r.urgent).toList();
    final kpis = [
      KpiCard(
        label: 'Penjualan bersih',
        value: formatIDR(data.netRevenue),
        delta: data.vsNetRevenue,
        note: 'vs bulan lalu',
      ),
      KpiCard(
        label: 'Laba bersih',
        value: formatIDR(data.netProfit),
        delta: data.vsNetProfit,
        note: 'margin ${formatPercent(data.netProfitPercent)}',
      ),
      KpiCard(
        label: 'Kas keluar',
        value: formatIDR(data.totalCashOut),
        delta: data.vsCashOut,
        neutralDelta: true,
        note: 'pembelian + biaya',
      ),
      KpiCard(label: 'Estimasi kas', value: formatIDR(data.estimatedCash), note: 'setoran − pengeluaran'),
    ];
    Widget row(List<Widget> items, {double spacing = gap}) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, w) in items.indexed) ...[if (i > 0) SizedBox(width: spacing), Expanded(child: w)],
      ],
    );
    final status = row([
      _StatusCard(count: data.projectsActive, badge: 'Berjalan', tone: Tone.sky, note: 'Dalam pengerjaan'),
      _StatusCard(count: data.projectsWaiting, badge: 'Menunggu', tone: Tone.amber, note: 'Antrean pekerjaan'),
      _StatusCard(count: data.projectsDone, badge: 'Selesai', tone: Tone.green, note: 'Total proyek'),
    ], spacing: 12);

    return LayoutBuilder(
      builder: (context, c) {
        // Landscape 1280×800 → konten ~1144 px: 2 kolom seperti desain U2.
        // Potret 800×1280 → konten ~664 px: satu kolom, KPI 2×2.
        final wide = c.maxWidth >= 1000;
        return ListView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          children: [
            if (today.isNotEmpty) ...[ReminderBanner(items: today), const SizedBox(height: gap)],
            if (wide) row(kpis) else ...[row(kpis.sublist(0, 2)), const SizedBox(height: gap), row(kpis.sublist(2))],
            const SizedBox(height: gap),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 74,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        status,
                        const SizedBox(height: gap),
                        _TopProjects(items: data.topProjects),
                      ],
                    ),
                  ),
                  const SizedBox(width: gap),
                  Expanded(
                    flex: 39,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Restock(items: data.restock),
                        const SizedBox(height: gap),
                        _Expenses(items: data.expenseCategories),
                      ],
                    ),
                  ),
                ],
              )
            else ...[
              status,
              const SizedBox(height: gap),
              _TopProjects(items: data.topProjects),
              const SizedBox(height: gap),
              row([_Restock(items: data.restock), _Expenses(items: data.expenseCategories)]),
            ],
          ],
        );
      },
    );
  }
}

class ReminderBanner extends StatelessWidget {
  const ReminderBanner({super.key, required this.items});

  final List<Reminder> items;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final schedules = items.where((r) => r.isSchedule).toList();
    final bills = items.where((r) => r.kind == 'invoice').length;
    final head = [
      if (schedules.isNotEmpty) '${schedules.length} jadwal hari ini',
      if (bills > 0) '$bills tagihan jatuh tempo',
    ].join(' · ');
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(color: Palette.amber100, borderRadius: BorderRadius.circular(t.radiusPanel)),
      child: Row(
        children: [
          const Icon(Icons.notifications_none, size: 18, color: Palette.amber800),
          const SizedBox(width: 12),
          Text(
            head,
            style: AppFonts.sans(size: 14, weight: FontWeight.w600, color: Palette.amber800),
          ),
          const SizedBox(width: 24),
          Expanded(
            child: Text(
              schedules.map((r) => r.body).where((b) => b.isNotEmpty).join('   ·   '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.sans(size: 14, color: Palette.amber800),
            ),
          ),
          TextButton(onPressed: () => context.go('/calendar'), child: const Text('Buka kalender')),
        ],
      ),
    );
  }
}

class KpiCard extends StatelessWidget {
  const KpiCard({
    super.key,
    required this.label,
    required this.value,
    this.delta,
    this.neutralDelta = false,
    this.note,
  });

  final String label;
  final String value;

  /// Persen perubahan vs periode lalu; null = tidak ditampilkan.
  final int? delta;

  /// Kas keluar: naik/turun tidak otomatis baik/buruk → warna netral.
  final bool neutralDelta;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final d = delta;
    final deltaColor = d == null || neutralDelta || d == 0 ? t.textMuted : (d > 0 ? Palette.green700 : Palette.red700);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SmallLabel(label),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: AppFonts.mono(size: 22, weight: FontWeight.w600, color: t.text),
            ),
          ),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(
              children: [
                if (d != null)
                  TextSpan(
                    text: '${d >= 0 ? '▲' : '▼'} ${d.abs()}%  ',
                    style: TextStyle(color: deltaColor, fontWeight: FontWeight.w500),
                  ),
                if (note != null) TextSpan(text: note),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.sans(size: 12, color: t.textMuted),
          ),
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.count, required this.badge, required this.tone, required this.note});

  final int count;
  final String badge;
  final Tone tone;
  final String note;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$count',
            style: AppFonts.mono(size: 26, weight: FontWeight.w600, color: t.text),
          ),
          const SizedBox(height: 6),
          // Wrap: di potret kartu sempit, keterangan turun ke baris berikutnya.
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusBadge(badge, tone: tone),
              Text(note, style: AppFonts.sans(size: 12, color: t.textMuted)),
            ],
          ),
        ],
      ),
    );
  }
}

class _TopProjects extends StatelessWidget {
  const _TopProjects({required this.items});

  final List<TopProject> items;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget head(String s, {TextAlign align = TextAlign.right}) => SmallLabel(s, textAlign: align);

    Color marginColor(double p) => p < 0 ? Palette.red700 : (p < 15 ? Palette.amber600 : Palette.green700);

    return Panel(
      title: 'Top proyek (margin)',
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: t.surfaceMuted,
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(flex: 5, child: head('Proyek', align: TextAlign.left)),
                Expanded(flex: 2, child: head('Pendapatan')),
                Expanded(flex: 2, child: head('Bersih')),
                Expanded(flex: 1, child: head('Margin')),
              ],
            ),
          ),
          const Divider(),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Belum ada penjualan proyek bulan ini.',
                textAlign: TextAlign.center,
                style: AppFonts.sans(size: 13, color: t.textMuted),
              ),
            ),
          for (final (i, p) in items.indexed) ...[
            if (i > 0) Divider(color: InkColor.c100),
            SizedBox(
              height: 56,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Text(
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.sans(size: 14, color: t.text),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        formatNumber(p.netRevenue),
                        textAlign: TextAlign.right,
                        style: AppFonts.mono(size: 13, color: t.text),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        formatNumber(p.margin),
                        textAlign: TextAlign.right,
                        style: AppFonts.mono(size: 13, color: t.text),
                      ),
                    ),
                    Expanded(
                      flex: 1,
                      child: Text(
                        formatPercent(p.marginPercent),
                        textAlign: TextAlign.right,
                        style: AppFonts.mono(size: 13, color: marginColor(p.marginPercent)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Restock extends StatelessWidget {
  const _Restock({required this.items});

  final List<RestockItem> items;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final shown = items.take(5).toList();
    return Panel(
      title: 'Perlu restock',
      trailing: items.length > shown.length
          ? Text('+${items.length - shown.length} lagi', style: AppFonts.sans(size: 12, color: t.textMuted))
          : null,
      child: shown.isEmpty
          ? Text('Semua stok aman.', style: AppFonts.sans(size: 13, color: t.textMuted))
          : Column(
              children: [
                for (final (i, r) in shown.indexed)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.sans(size: 14, weight: FontWeight.w500, color: t.text),
                              ),
                              const SizedBox(height: 2),
                              Text(r.detail, style: AppFonts.sans(size: 12, color: t.textMuted)),
                            ],
                          ),
                        ),
                        StatusBadge(r.empty ? 'Habis' : 'Menipis', tone: r.empty ? Tone.red : Tone.amber),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _Expenses extends StatelessWidget {
  const _Expenses({required this.items});

  final List<ExpenseCategory> items;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Panel(
      title: 'Pengeluaran per kategori',
      child: items.isEmpty
          ? Text('Belum ada pengeluaran bulan ini.', style: AppFonts.sans(size: 13, color: t.textMuted))
          : Column(
              children: [
                for (final (i, c) in items.indexed)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(c.name, style: AppFonts.sans(size: 13, color: t.text)),
                            ),
                            Text(formatNumber(c.amount), style: AppFonts.mono(size: 13, color: t.text)),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: c.percent / 100,
                            minHeight: 6,
                            backgroundColor: InkColor.c100,
                            color: c.color ?? InkColor.c500,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
