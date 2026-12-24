import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/schedule_board.dart';
import '../rab/rab_list_screen.dart' show createRab;
import 'dashboard_data.dart';

/// Beranda admin dan staf.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(dashboardProvider);
    final d = data.value;

    Future<void> refresh() async {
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
          title: d == null ? 'Beranda' : formatDayLong(d.to),
          subtitle: d == null
              ? 'Memuat ringkasan hari ini'
              : [
                  '${d.projectsActive} proyek berjalan',
                  if (d.overdueCount > 0) '${d.overdueCount} tagihan terlambat',
                ].join(', '),
          actions: [
            RefreshButton(onPressed: data.isLoading ? null : refresh),
            OutlinedButton.icon(
              onPressed: () => context.go('/calendar'),
              icon: const Icon(HeroiconsOutline.calendar),
              label: const Text('Buka kalender'),
            ),
            FilledButton.icon(
              onPressed: () => createRab(context, ref),
              icon: const Icon(HeroiconsOutline.plus),
              label: const Text('Buat RAB'),
            ),
          ],
        ),
        Expanded(
          child: switch (data) {
            AsyncValue(:final value?) => RefreshIndicator(
              onRefresh: refresh,
              child: _DashboardBody(data: value),
            ),
            AsyncValue(:final error?) => ErrorView(error: error, onRetry: refresh),
            _ => const LoadingView(),
          },
        ),
      ],
    );
  }
}

String _change(int? n) => n == null || n == 0 ? 'sama dengan bulan lalu' : '${n > 0 ? 'naik' : 'turun'} ${n.abs()}%';

class _DashboardBody extends StatelessWidget {
  const _DashboardBody({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 20);
    final stats = StatStrip([
      Stat('Pendapatan', formatIDR(data.netRevenue), note: _change(data.vsNetRevenue)),
      Stat(
        'Laba bersih',
        formatIDR(data.netProfit),
        note: 'margin ${formatPercent(data.netProfitPercent)}',
        noteTone: data.netProfit < 0 ? Tone.red : Tone.green,
      ),
      Stat('Kas keluar', formatIDR(data.totalCashOut), note: _change(data.vsCashOut)),
      Stat(
        'Piutang',
        formatIDR(data.receivable),
        note: data.overdueCount > 0 ? '${data.overdueCount} terlambat' : 'tidak ada yang terlambat',
        noteTone: data.overdueCount > 0 ? Tone.red : null,
      ),
    ]);
    final main = [
      stats,
      if (data.actions.isNotEmpty) ...[gap, _Actions(items: data.actions)],
      gap,
      _Running(items: data.running, today: data.to),
    ];
    final side = [_Restock(items: data.restock), gap, _Expenses(items: data.expenseCategories)];

    return LayoutBuilder(
      builder: (context, c) => ListView(
        padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
        children: [
          SchedulePanel(items: data.schedule, today: data.to),
          gap,
          if (c.maxWidth >= 1000)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Column(children: main)),
                const SizedBox(width: 20),
                SizedBox(width: 320, child: Column(children: side)),
              ],
            )
          else ...[
            ...main,
            gap,
            ...side,
          ],
        ],
      ),
    );
  }
}

/// Alamat web yang punya layar sendiri di tablet.
String _tabletPath(String to) {
  final path = to.split('?').first;
  if (path == '/materials') return '/stock';
  return path;
}

class _Actions extends StatefulWidget {
  const _Actions({required this.items});

  final List<DashboardAction> items;

  @override
  State<_Actions> createState() => _ActionsState();
}

class _ActionsState extends State<_Actions> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final shown = _all ? widget.items : widget.items.take(4).toList();
    return Panel(
      title: 'Perlu tindakan',
      trailing: widget.items.length > 4
          ? LinkAction(
              _all ? 'Tampilkan sedikit' : 'Lihat semua (${widget.items.length})',
              onTap: () => setState(() => _all = !_all),
            )
          : null,
      child: Column(
        children: [
          for (final (i, a) in shown.indexed)
            ListLine(
              title: a.title,
              subtitle: a.body,
              value: a.amount == null ? null : formatIDR(a.amount),
              badge: StatusBadge(
                a.group,
                tone: switch (a.tone) {
                  'red' => Tone.red,
                  'amber' => Tone.amber,
                  _ => Tone.gray,
                },
              ),
              trailing: OutlinedButton(onPressed: () => context.go(_tabletPath(a.to)), child: Text(a.cta)),
              last: i == shown.length - 1,
            ),
        ],
      ),
    );
  }
}

class _Running extends StatelessWidget {
  const _Running({required this.items, required this.today});

  final List<RunningProject> items;
  final DateTime today;

  String _day(RunningProject p) {
    if (p.since == null) return p.customer;
    final n = today.difference(p.since!).inDays + 1;
    return '${p.customer}, ${n <= 1 ? 'mulai hari ini' : 'hari ke-$n'}';
  }

  @override
  Widget build(BuildContext context) => Panel(
    title: 'Proyek berjalan',
    trailing: LinkAction('Semua', onTap: () => context.go('/projects')),
    child: items.isEmpty
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Tidak ada proyek yang sedang berjalan.',
              style: AppFonts.sans(color: context.tokens.textMuted),
            ),
          )
        : Column(
            children: [
              for (final (i, p) in items.indexed)
                ListLine(
                  leading: MiniRing(p.paidShare),
                  title: p.name,
                  subtitle: _day(p),
                  value: p.value > 0 ? formatIDR(p.value) : 'Nilai belum diisi',
                  last: i == items.length - 1,
                  onTap: () => context.go(p.to),
                ),
            ],
          ),
  );
}

class _Restock extends StatelessWidget {
  const _Restock({required this.items});

  final List<RestockItem> items;

  @override
  Widget build(BuildContext context) {
    final shown = items.take(5).toList();
    return Panel(
      title: 'Perlu restok',
      trailing: LinkAction('Buka stok', onTap: () => context.go('/stock')),
      child: shown.isEmpty
          ? Text('Semua stok aman.', style: AppFonts.sans(color: context.tokens.textMuted))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, r) in shown.indexed)
                  ListLine(
                    title: r.name,
                    subtitle: r.detail,
                    trailing: StatusBadge(r.empty ? 'Habis' : 'Menipis', tone: r.empty ? Tone.red : Tone.amber),
                    last: i == shown.length - 1,
                  ),
                if (items.length > shown.length)
                  Text(
                    '${items.length - shown.length} barang lain',
                    style: AppFonts.sans(size: 12, color: context.tokens.textMuted),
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
  Widget build(BuildContext context) => Panel(
    title: 'Pengeluaran bulan ini',
    child: items.isEmpty
        ? Text('Belum ada pengeluaran bulan ini.', style: AppFonts.sans(color: context.tokens.textMuted))
        : Column(children: [for (final c in items) BarLine(c.name, formatIDR(c.amount), c.percent / 100)]),
  );
}
