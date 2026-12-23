import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart';
import '../../widgets/common.dart';
import '../../widgets/schedule_board.dart';
import '../projects/project_data.dart';
import '../projects/project_files_tab.dart' show ProjectFileList;
import 'technician_data.dart';

Widget _load(WidgetRef ref, Widget Function(TechWork) build) {
  final async = ref.watch(techWorkProvider);
  return switch (async) {
    AsyncValue(:final error?) when !async.hasValue => ErrorView(
      error: error,
      onRetry: () => ref.invalidate(techWorkProvider),
    ),
    AsyncValue(:final value?) => build(value),
    _ => const LoadingView(),
  };
}

/// Beranda teknisi: jadwal, proyek berikutnya, upah, dan barang yang dibawa.
class TechnicianHomeScreen extends ConsumerWidget {
  const TechnicianHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = ref.watch(techWorkProvider).value;
    final today = w?.today ?? DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: w == null || w.name.isEmpty ? 'Beranda' : 'Halo, ${w.name}',
          subtitle: formatLongDate(today),
          actions: [RefreshButton(onPressed: () => ref.invalidate(techWorkProvider))],
        ),
        Expanded(
          child: _load(ref, (w) {
            final active = w.sorted.where((p) => p.status != ProjectStatus.done).toList();
            const gap = SizedBox(height: 20);
            final next = Panel(
              title: 'Pekerjaan aktif',
              trailing: LinkAction('Semua proyek', onTap: () => context.go('/projects')),
              child: active.isEmpty
                  ? Text('Tidak ada pekerjaan aktif.', style: AppFonts.sans(color: context.tokens.textMuted))
                  : Column(
                      children: [
                        for (final (i, p) in active.indexed)
                          ListLine(
                            key: ValueKey('tech-project-${p.id}'),
                            title: p.name,
                            subtitle: [?p.customerName, p.when].join(', '),
                            trailing: StatusBadge(p.status.label, tone: p.status.tone),
                            last: i == active.length - 1,
                            onTap: () => context.go('/projects/${p.id}'),
                          ),
                      ],
                    ),
            );
            final wage = Panel(
              title: 'Upah saya',
              trailing: LinkAction('Rincian', onTap: () => context.go('/wages')),
              child: Column(
                children: [
                  SumRow('Belum dibayar', formatIDR(w.unpaidTotal)),
                  SumRow('Dibayar bulan ini', formatIDR(w.monthPaid)),
                  SumRow('Total upah', formatIDR(w.wageTotal)),
                ],
              ),
            );
            final carry = w.carry.isEmpty
                ? null
                : Panel(
                    title: 'Barang dibawa',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Untuk ${w.carryLabel}', style: AppFonts.sans(color: context.tokens.textMuted)),
                        const SizedBox(height: 4),
                        for (final (i, l) in w.carry.indexed)
                          ListLine(title: l.name, value: l.amount, last: i == w.carry.length - 1),
                      ],
                    ),
                  );
            return LayoutBuilder(
              builder: (context, c) => ListView(
                padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
                children: [
                  SchedulePanel(items: w.schedule, today: today),
                  gap,
                  if (c.maxWidth >= 900)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: next),
                        const SizedBox(width: 20),
                        Expanded(
                          flex: 2,
                          child: Column(
                            children: [
                              wage,
                              if (carry != null) ...[gap, carry],
                            ],
                          ),
                        ),
                      ],
                    )
                  else ...[
                    next,
                    gap,
                    wage,
                    if (carry != null) ...[gap, carry],
                  ],
                ],
              ),
            );
          }),
        ),
      ],
    );
  }
}

/// Proyek saya: daftar di kiri, rincian di kanan. Potret: satu per satu.
class TechnicianProjectsScreen extends ConsumerWidget {
  const TechnicianProjectsScreen({super.key, this.selectedId});

  final int? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = ref.watch(techWorkProvider).value;
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final list = w?.sorted ?? const <TechProject>[];
    final selected = list.where((p) => p.id == selectedId).firstOrNull ?? (wide ? list.firstOrNull : null);
    final single = !wide && selected != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: single ? selected.name : 'Proyek saya',
          subtitle: single ? selected.customerName : '${list.length} proyek ditugaskan',
          back: single ? 'Proyek saya' : null,
          onBack: () => context.go('/projects'),
        ),
        Expanded(
          child: _load(ref, (_) {
            if (list.isEmpty) {
              return const EmptyState(
                icon: HeroiconsOutline.briefcase,
                title: 'Belum ada proyek',
                text: 'Proyek muncul di sini setelah nama Anda dicatat di upah proyek.',
              );
            }
            if (single) {
              return ListView(
                padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
                children: [_TechProjectDetail(p: selected)],
              );
            }
            final listPanel = Panel(
              padding: const EdgeInsets.all(12),
              fill: true,
              child: ListView(
                children: [
                  for (final p in list)
                    SelectableTile(
                      key: ValueKey('tech-project-${p.id}'),
                      selected: p.id == selected?.id,
                      onTap: () => context.go('/projects/${p.id}'),
                      child: Row(
                        children: [
                          Expanded(child: CellTitle(p.name, subtitle: [?p.customerName, p.when].join(', '))),
                          const SizedBox(width: 8),
                          StatusBadge(p.status.label, tone: p.status.tone),
                        ],
                      ),
                    ),
                ],
              ),
            );
            return Padding(
              padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (wide) SizedBox(width: 360, child: listPanel) else Expanded(child: listPanel),
                  if (wide) ...[
                    const SizedBox(width: 20),
                    Expanded(
                      child: SingleChildScrollView(child: _TechProjectDetail(p: selected!)),
                    ),
                  ],
                ],
              ),
            );
          }),
        ),
      ],
    );
  }
}

class _TechProjectDetail extends ConsumerWidget {
  const _TechProjectDetail({required this.p});

  final TechProject p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final detail = ref.watch(techProjectProvider(p.id));
    const gap = SizedBox(height: 20);
    final info = [
      ('Pelanggan', p.customerName),
      ('Jenis pekerjaan', p.jobType?.label),
      ('Rencana mulai', p.plannedStartDate == null ? null : formatLongDate(p.plannedStartDate!)),
      ('Mulai', p.startedAt == null ? null : formatLongDate(p.startedAt!)),
      ('Selesai', p.completedAt == null ? null : formatLongDate(p.completedAt!)),
      if (detail.value case final d?) ('Teknisi', d.crew.isEmpty ? null : d.crew.join(', ')),
    ];
    return Column(
      key: Key('tech-detail-${p.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NightPanel(
          title: 'Upah saya',
          trailing: StatusBadge(p.payStatus.label, tone: p.payStatus.tone),
          child: Row(
            children: [
              for (final (label, value) in [('Upah', p.wage), ('Dibayar', p.paid), ('Sisa', p.unpaid)])
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SmallLabel(label, color: NightPanel.muted),
                      const SizedBox(height: 2),
                      Text(
                        formatIDR(value),
                        style: AppFonts.sans(size: 20, weight: FontWeight.w600, color: NightPanel.text),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        gap,
        Panel(
          title: 'Info pekerjaan',
          trailing: StatusBadge(p.status.label, tone: p.status.tone),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (label, value) in info)
                if (value != null) SumRow(label, value),
              if (p.description != null) ...[
                const SizedBox(height: 10),
                Text(p.description!, style: AppFonts.sans(color: t.text, height: 1.45)),
              ],
            ],
          ),
        ),
        gap,
        ...switch (detail) {
          AsyncValue(:final value?) => [
            Panel(
              title: 'Lingkup pekerjaan',
              child: value.scope.isEmpty
                  ? Text('Belum ada rincian barang atau jasa di proyek ini.', style: AppFonts.sans(color: t.textMuted))
                  : Column(
                      children: [
                        for (final (i, l) in value.scope.indexed)
                          ListLine(title: l.name, value: l.amount, last: i == value.scope.length - 1),
                      ],
                    ),
            ),
            gap,
            Panel(
              title: 'Foto dan denah',
              child: value.files.isEmpty
                  ? Text('Belum ada foto atau denah.', style: AppFonts.sans(color: t.textMuted))
                  : ProjectFileList(files: value.files),
            ),
          ],
          AsyncValue(:final error?) => [
            Panel(
              child: ErrorView(error: error, onRetry: () => ref.invalidate(techProjectProvider(p.id))),
            ),
          ],
          _ => const [Padding(padding: EdgeInsets.all(32), child: LoadingView())],
        },
      ],
    );
  }
}

/// Upah: total dan rincian per proyek.
class TechnicianWagesScreen extends ConsumerWidget {
  const TechnicianWagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PageHeader(title: 'Upah', subtitle: 'Bagian Anda di tiap proyek dan status pembayarannya'),
        Expanded(
          child: _load(ref, (w) {
            final rows = w.sorted.where((p) => p.wage > 0).toList();
            return ListView(
              padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
              children: [
                StatStrip([
                  Stat('Total upah', formatIDR(w.wageTotal)),
                  Stat('Sudah dibayar', formatIDR(w.paidTotal)),
                  Stat('Belum dibayar', formatIDR(w.unpaidTotal)),
                ]),
                const SizedBox(height: 20),
                AppTable(
                  cols: const [
                    Col('Proyek'),
                    Col('Status', width: 150),
                    Col('Dibayar', width: 130, right: true),
                    Col('Sisa', width: 130, right: true),
                    Col('Upah', width: 130, right: true),
                  ],
                  empty: const EmptyState(icon: HeroiconsOutline.banknotes, title: 'Belum ada upah tercatat'),
                  rows: [
                    for (final p in rows)
                      TableLine(key: ValueKey('wage-${p.id}'), onTap: () => context.go('/projects/${p.id}'), [
                        CellTitle(p.name, subtitle: p.customerName),
                        StatusBadge(p.payStatus.label, tone: p.payStatus.tone),
                        CellMoney(formatIDR(p.paid), strong: false),
                        CellMoney(formatIDR(p.unpaid), strong: false),
                        CellMoney(formatIDR(p.wage)),
                      ]),
                  ],
                ),
              ],
            );
          }),
        ),
      ],
    );
  }
}
