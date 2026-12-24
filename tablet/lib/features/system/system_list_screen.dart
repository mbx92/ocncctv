import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/json.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart';
import '../../widgets/common.dart';
import '../../widgets/row_menu.dart';
import '../subscriptions/subscription_data.dart';
import 'system_data.dart';
import 'system_dialogs.dart';

/// Tab bersama Proyek Sistem, Langganan, dan Server di bawah menu Sistem.
class SystemTabs extends StatelessWidget {
  const SystemTabs(this.current, {super.key});

  final String current;

  @override
  Widget build(BuildContext context) => TabStrip<String>(
    value: current,
    onChanged: (v) => context.go(v),
    items: const [
      TabItem('/system-projects', 'Proyek', key: Key('system-tab-projects')),
      TabItem('/subscriptions', 'Langganan', key: Key('system-tab-subscriptions')),
    ],
  );
}

/// Proyek Sistem: papan per tahap atau daftar.
class SystemListScreen extends ConsumerStatefulWidget {
  const SystemListScreen({super.key});

  @override
  ConsumerState<SystemListScreen> createState() => _SystemListScreenState();
}

class _SystemListScreenState extends ConsumerState<SystemListScreen> {
  static const _boardLimit = 5;

  bool _list = false;
  String _query = '';
  String _client = '';
  String _stage = 'all';

  Future<void> _add({bool investment = false}) async {
    final id = await showNewSystemProject(context, ref, investment: investment);
    if (id == null || !mounted) return;
    ref.invalidate(systemProjectsProvider);
    context.go('/system-projects/$id');
  }

  void _open(SystemRow p) => context.go('/system-projects/${p.id}');

  void _refresh() {
    ref.invalidate(systemProjectsProvider);
    ref.invalidate(subscriptionsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(systemProjectsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Proyek sistem',
          subtitle: 'Dari prospek sampai pemeliharaan',
          actions: [
            const SystemTabs('/system-projects'),
            OutlinedButton(
              key: const Key('system-templates'),
              onPressed: () => context.go('/system-projects/templates'),
              child: const Text('Template modul'),
            ),
            FilledButton.icon(
              key: const Key('system-new'),
              onPressed: _add,
              icon: const Icon(HeroiconsOutline.plus),
              label: const Text('Buat proyek'),
            ),
          ],
        ),
        Expanded(
          child: switch (async) {
            AsyncValue(hasValue: true) => _content(async.requireValue),
            AsyncValue(:final error?) => ErrorView(error: error, onRetry: _refresh),
            _ => const LoadingView(),
          },
        ),
      ],
    );
  }

  List<Stat> _stats(List<SystemRow> all) {
    final sales = all.where((p) => !p.isInvestment).toList();
    final pipeline = sales.where((p) => const ['prospect', 'quote'].contains(p.stage)).toList();
    final running = sales.where((p) => const ['deal', 'development', 'uat', 'handover'].contains(p.stage)).toList();
    final late = sales.where((p) => p.overdue).length;
    final subs = (ref.watch(subscriptionsProvider).value ?? const []).where((s) => s.status == 'active').toList();
    int sum(Iterable<SystemRow> l) => l.fold(0, (s, p) => s + p.value);
    return [
      Stat(
        'Nilai pipeline',
        formatIDR(sum(pipeline)),
        note: pipeline.isEmpty ? 'tidak ada prospek' : '${pipeline.length} proyek belum deal',
      ),
      Stat('Kontrak berjalan', formatIDR(sum(running)), note: '${running.length} proyek'),
      Stat(
        'Piutang termin',
        formatIDR(sales.fold<int>(0, (s, p) => s + p.outstanding)),
        note: late > 0 ? '$late proyek terlambat' : 'tidak ada yang terlambat',
        noteTone: late > 0 ? Tone.red : null,
      ),
      Stat(
        'Pendapatan berulang',
        formatIDR(subs.fold<int>(0, (s, x) => s + x.monthly)),
        note: 'per bulan, ${subs.length} langganan',
        noteTone: Tone.green,
      ),
    ];
  }

  Widget _content(List<SystemRow> all) {
    const pad = EdgeInsets.fromLTRB(32, 0, 32, 32);
    if (all.isEmpty) {
      return SingleChildScrollView(
        padding: pad,
        child: Panel(
          child: EmptyState(
            icon: HeroiconsOutline.codeBracketSquare,
            title: 'Belum ada proyek sistem',
            text: 'Catat prospek pertama untuk mulai membuat penawaran.',
            action: FilledButton.icon(
              onPressed: _add,
              icon: const Icon(HeroiconsOutline.plus),
              label: const Text('Buat proyek'),
            ),
          ),
        ),
      );
    }
    final q = _query.trim().toLowerCase();
    final found = all.where((p) => p.matches(q)).toList();
    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 1000;
          return ListView(
            padding: pad,
            children: [
              StatStrip(_stats(all), perRow: wide ? 4 : 2),
              const SizedBox(height: 20),
              _toolbar(all),
              const SizedBox(height: 20),
              if (_list) _table(found, wide) else ..._board(found),
            ],
          );
        },
      ),
    );
  }

  Widget _toolbar(List<SystemRow> all) {
    final clients = {
      for (final p in all)
        if (!p.isInvestment) p.customer,
    }.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    int count(String v) => all.where((p) => p.stage == v).length;
    return ToolRow(
      leading: TabStrip<bool>(
        value: _list,
        onChanged: (v) => setState(() => _list = v),
        items: [
          const TabItem(false, 'Papan', key: Key('system-view-board')),
          TabItem(true, 'Daftar', count: all.length, key: const Key('system-view-list')),
        ],
      ),
      tools: [
        (
          width: 200,
          child: _list
              ? AppSelect<String>(
                  key: const Key('system-stage-filter'),
                  value: _stage,
                  onChanged: (v) => setState(() => _stage = v ?? 'all'),
                  options: [
                    const SelectOption('all', 'Semua tahap'),
                    for (final s in saleStages) SelectOption(s.value, s.label, subtitle: '${count(s.value)} proyek'),
                    for (final s in closedStages)
                      if (count(s.value) > 0) SelectOption(s.value, s.label, subtitle: '${count(s.value)} proyek'),
                    if (all.any((p) => p.isInvestment)) const SelectOption('investment', 'Investasi'),
                  ],
                )
              : AppSelect<String>(
                  key: const Key('system-client-filter'),
                  value: _client,
                  onChanged: (v) => setState(() => _client = v ?? ''),
                  options: [const SelectOption('', 'Semua klien'), for (final n in clients) SelectOption(n, n)],
                ),
        ),
        (
          width: 220,
          child: SearchBox(
            fieldKey: const Key('system-search'),
            hint: 'Proyek atau klien',
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Papan

  List<Widget> _board(List<SystemRow> found) {
    final sales = found.where((p) => !p.isInvestment && (_client.isEmpty || p.customer == _client)).toList();
    final investments = _client.isEmpty
        ? found.where((p) => p.isInvestment && !p.isClosed).toList()
        : const <SystemRow>[];
    if (sales.isEmpty && investments.isEmpty) return [const EmptyPanel('Tidak ada proyek yang cocok.')];
    final cols = [for (final s in saleStages) (stage: s, items: sales.where((p) => p.stage == s.value).toList())]
        .where((c) => c.items.isNotEmpty || !const ['uat', 'maintenance'].contains(c.stage.value))
        .toList();
    return [
      LayoutBuilder(
        builder: (context, c) {
          const gap = 12.0;
          final fit = (c.maxWidth - gap * (cols.length - 1)) / cols.length;
          final width = fit < 186 ? 186.0 : fit;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, col) in cols.indexed) ...[
                  if (i > 0) const SizedBox(width: gap),
                  SizedBox(width: width, child: _column(col.stage, col.items)),
                ],
              ],
            ),
          );
        },
      ),
      if (investments.isNotEmpty) ...[
        const SizedBox(height: 20),
        Panel(
          title: 'Investasi sendiri',
          trailing: LinkAction('Tambah', onTap: () => _add(investment: true)),
          child: Column(
            children: [
              for (final (i, p) in investments.indexed)
                ListLine(
                  title: p.name,
                  subtitle: 'Partner ${p.customer}, ${p.paidBack ? 'sudah balik modal' : p.progress!.note}',
                  value: formatIDR(p.value),
                  trailing: StatusBadge(p.stageName, tone: stageTone(p.stage)),
                  last: i == investments.length - 1,
                  onTap: () => _open(p),
                ),
            ],
          ),
        ),
      ],
    ];
  }

  Widget _column(Stage stage, List<SystemRow> items) {
    final t = context.tokens;
    final total = items.fold<int>(0, (s, p) => s + p.value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                stage.label,
                style: AppFonts.sans(weight: FontWeight.w600, color: t.text),
              ),
              Text(
                total > 0 ? formatIDR(total) : ' ',
                maxLines: 1,
                style: AppFonts.sans(size: 12, color: t.textMuted, height: 1.4),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final p in items.take(_boardLimit)) ...[_card(p), const SizedBox(height: 10)],
        if (items.length > _boardLimit)
          LinkAction(
            '${items.length - _boardLimit} proyek lagi',
            onTap: () => setState(() {
              _stage = stage.value;
              _list = true;
            }),
          ),
        if (items.isEmpty)
          Container(
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(t.radiusPanel),
              border: Border.all(color: t.border),
            ),
            child: Text('Kosong', style: AppFonts.sans(size: 13, color: t.textMuted)),
          ),
      ],
    );
  }

  Widget _card(SystemRow p) {
    final t = context.tokens;
    final next = joinText([p.nextTitle, p.nextSub]);
    return Material(
      key: Key('system-card-${p.id}'),
      color: t.surface,
      borderRadius: BorderRadius.circular(t.radiusPanel),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(p),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p.name,
                style: AppFonts.sans(weight: FontWeight.w600, color: t.text, height: 1.35),
              ),
              Text(p.customer, style: AppFonts.sans(size: 12, color: t.textMuted, height: 1.45)),
              const SizedBox(height: 10),
              Text(
                p.value > 0 ? formatIDR(p.value) : 'Belum ada nilai',
                style: AppFonts.sans(weight: FontWeight.w500, color: t.text),
              ),
              if (next.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  next,
                  style: AppFonts.sans(size: 12, color: noteColor(context, p.nextTone) ?? t.textMuted, height: 1.4),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Daftar

  Widget _table(List<SystemRow> found, bool wide) {
    final rows = found
        .where(
          (p) => switch (_stage) {
            'all' => true,
            'investment' => p.isInvestment,
            _ => p.stage == _stage,
          },
        )
        .toList();
    final remaining = rows.where((p) => !p.isClosed).fold<int>(0, (s, p) => s + p.remaining);
    return AppTable(
      cols: [
        const Col('Proyek', flex: 4),
        const Col('Tahap', flex: 3),
        const Col('Nilai atau modal', flex: 3),
        if (wide) const Col('Terbayar atau kembali', flex: 3),
        const Col('Berikutnya', flex: 3),
        if (wide) const Col('Per bulan', flex: 2, right: true),
      ],
      empty: const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: Text('Tidak ada proyek yang cocok.')),
      ),
      footer: remaining > 0 ? Hint('Yang belum dibayar dari semua kontrak: ${formatIDR(remaining)}.') : null,
      rows: [
        for (final p in rows)
          TableLine(key: Key('system-row-${p.id}'), onTap: () => _open(p), [
            CellTitle(p.name, subtitle: p.isInvestment ? 'Investasi, partner ${p.customer}' : p.customer),
            StatusBadge(p.stageName, tone: stageTone(p.stage)),
            CellNote(p.value > 0 || p.isInvestment ? formatIDR(p.value) : '-', p.valueNote),
            if (wide)
              switch (p.progress) {
                null => const CellNote('-', 'belum kontrak'),
                final g => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MiniRing(g.percent / 100),
                    const SizedBox(width: 12),
                    Flexible(child: CellNote(g.text, g.note)),
                  ],
                ),
              },
            CellNote(p.nextTitle, p.nextSub, noteColor: noteColor(context, p.nextTone)),
            if (wide) CellMoney(p.monthly > 0 ? formatIDR(p.monthly) : '-'),
          ]),
      ],
    );
  }
}
