import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../projects/project_data.dart';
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

List<Widget> _wageTiles(TechWork w) => [
  StatTile(label: 'Total upah', value: formatIDR(w.wageTotal), icon: Icons.payments_outlined),
  StatTile(
    label: 'Sudah dibayar',
    value: formatIDR(w.paidTotal),
    color: Palette.green700,
    icon: Icons.check_circle_outline,
  ),
  StatTile(label: 'Belum dibayar', value: formatIDR(w.unpaidTotal), color: Palette.amber800, icon: Icons.schedule),
];

/// R1 · Teknisi — beranda.
class TechnicianHomeScreen extends ConsumerWidget {
  const TechnicianHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(techWorkProvider).value?.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: name == null || name.isEmpty ? 'Beranda' : 'Halo, $name',
          subtitle: formatLongDate(DateTime.now()),
          actions: [
            IconButton(
              tooltip: 'Muat ulang',
              onPressed: () => ref.invalidate(techWorkProvider),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        Expanded(
          child: _load(ref, (w) {
            final t = context.tokens;
            final active = w.sorted.where((p) => p.status != ProjectStatus.done).toList();
            return ListView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              children: [
                EqualRow(
                  children: [
                    StatTile(label: 'Proyek', value: '${w.projects.length}', icon: Icons.folder_outlined),
                    ..._wageTiles(w),
                  ],
                ),
                const SizedBox(height: 16),
                Panel(
                  title: 'Pekerjaan berjalan & berikutnya',
                  padding: EdgeInsets.zero,
                  trailing: TextButton(onPressed: () => context.go('/projects'), child: const Text('Semua proyek')),
                  child: active.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(28),
                          child: Center(
                            child: Text(
                              'Tidak ada pekerjaan aktif. Istirahat dulu!',
                              style: AppFonts.sans(size: 14, color: t.textMuted),
                            ),
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (i, p) in active.indexed) ...[
                              if (i > 0) const Divider(),
                              _ProjectRow(p: p, onTap: () => context.go('/projects/${p.id}')),
                            ],
                          ],
                        ),
                ),
              ],
            );
          }),
        ),
      ],
    );
  }
}

class _ProjectRow extends StatelessWidget {
  const _ProjectRow({required this.p, required this.onTap, this.selected = false, this.showWage = false});

  final TechProject p;
  final VoidCallback onTap;
  final bool selected;
  final bool showWage;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: selected ? t.primarySoft : Colors.transparent,
      child: InkWell(
        key: ValueKey('tech-project-${p.id}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      style: AppFonts.sans(size: 14, weight: FontWeight.w600, color: t.text),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [?p.customerName, ?p.jobType?.label, p.when].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.sans(size: 12, color: t.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (showWage) ...[
                Text(formatIDR(p.wage), style: AppFonts.mono(size: 13, color: t.text)),
                const SizedBox(width: 12),
              ],
              StatusBadge(p.status.label, tone: p.status.tone),
            ],
          ),
        ),
      ),
    );
  }
}

/// R2 · Teknisi — proyek saya (daftar kiri, detail kanan).
class TechnicianProjectsScreen extends ConsumerWidget {
  const TechnicianProjectsScreen({super.key, this.selectedId});

  final int? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PageHeader(title: 'Proyek saya', subtitle: 'Proyek yang ditugaskan ke Anda'),
        Expanded(
          child: _load(ref, (w) {
            final list = w.sorted;
            final selected = list.where((p) => p.id == selectedId).firstOrNull;
            final wide = MediaQuery.sizeOf(context).width >= 1000;
            final listPanel = Panel(
              padding: EdgeInsets.zero,
              fill: true,
              child: list.isEmpty
                  ? Center(
                      child: Text(
                        'Belum ada proyek yang ditugaskan.',
                        style: AppFonts.sans(size: 14, color: context.tokens.textMuted),
                      ),
                    )
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (_, i) => _ProjectRow(
                        p: list[i],
                        selected: list[i].id == selectedId,
                        showWage: true,
                        onTap: () => context.go('/projects/${list[i].id}'),
                      ),
                    ),
            );
            if (!wide && selected != null) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
                child: ListView(
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => context.go('/projects'),
                        icon: const Icon(Icons.chevron_left),
                        label: const Text('Daftar proyek'),
                      ),
                    ),
                    _TechProjectDetail(p: selected),
                  ],
                ),
              );
            }
            if (!wide) return Padding(padding: const EdgeInsets.fromLTRB(24, 16, 24, 20), child: listPanel);
            return Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: 420, child: listPanel),
                  const SizedBox(width: 16),
                  Expanded(
                    child: selected == null
                        ? Panel(
                            fill: true,
                            child: Center(
                              child: Text(
                                'Pilih proyek di sebelah kiri.',
                                style: AppFonts.sans(size: 14, color: context.tokens.textMuted),
                              ),
                            ),
                          )
                        : SingleChildScrollView(child: _TechProjectDetail(p: selected)),
                  ),
                ],
              ),
            );
          }),
        ),
      ],
    );
  }
}

class _TechProjectDetail extends StatelessWidget {
  const _TechProjectDetail({required this.p});

  final TechProject p;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget kv(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(k, style: AppFonts.sans(size: 13, color: t.textMuted)),
          ),
          Expanded(
            child: Text(v, style: AppFonts.sans(size: 14, color: t.text)),
          ),
        ],
      ),
    );
    return Column(
      key: Key('tech-detail-${p.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      p.name,
                      style: AppFonts.sans(size: 20, weight: FontWeight.w600, color: t.text),
                    ),
                  ),
                  StatusBadge(p.status.label, tone: p.status.tone),
                ],
              ),
              const SizedBox(height: 12),
              kv('Pelanggan', p.customerName ?? '—'),
              kv('Jenis pekerjaan', p.jobType?.label ?? '—'),
              kv('Rencana mulai', p.plannedStartDate == null ? '—' : formatLongDate(p.plannedStartDate!)),
              kv('Mulai', p.startedAt == null ? '—' : formatLongDate(p.startedAt!)),
              kv('Selesai', p.completedAt == null ? '—' : formatLongDate(p.completedAt!)),
              if (p.description != null) ...[
                const Divider(),
                const SizedBox(height: 8),
                const SmallLabel('Catatan pekerjaan'),
                const SizedBox(height: 6),
                Text(p.description!, style: AppFonts.sans(size: 14, color: t.text, height: 1.45)),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Panel(
          title: 'Upah saya',
          trailing: StatusBadge(p.payStatus.label, tone: p.payStatus.tone),
          child: EqualRow(
            children: [
              _Money(label: 'Upah', value: p.wage),
              _Money(label: 'Dibayar', value: p.paid, color: Palette.green700),
              _Money(label: 'Sisa', value: p.unpaid, color: p.unpaid > 0 ? Palette.amber800 : null),
            ],
          ),
        ),
      ],
    );
  }
}

class _Money extends StatelessWidget {
  const _Money({required this.label, required this.value, this.color});

  final String label;
  final int value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SmallLabel(label),
      const SizedBox(height: 4),
      Text(
        formatIDR(value),
        style: AppFonts.mono(size: 16, weight: FontWeight.w600, color: color ?? context.tokens.text),
      ),
    ],
  );
}

/// R3 · Teknisi — upah.
class TechnicianWagesScreen extends ConsumerWidget {
  const TechnicianWagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PageHeader(title: 'Upah', subtitle: 'Pembagian upah proyek & status pembayaran dari kas'),
        Expanded(
          child: _load(ref, (w) {
            final t = context.tokens;
            final head = AppFonts.sans(size: 12, weight: FontWeight.w600, color: t.textMuted);
            final compact = MediaQuery.sizeOf(context).width < 1000;
            final wMoney = compact ? 112.0 : 140.0;
            final wStatus = compact ? 130.0 : 160.0;
            final withWage = w.sorted.where((p) => p.wage > 0).toList();
            return ListView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              children: [
                EqualRow(children: _wageTiles(w)),
                const SizedBox(height: 16),
                Panel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        color: t.surfaceMuted,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        child: Row(
                          children: [
                            Expanded(child: Text(t.label('Proyek'), style: head)),
                            for (final h in ['Upah', 'Dibayar', 'Sisa'])
                              SizedBox(
                                width: wMoney,
                                child: Text(t.label(h), textAlign: TextAlign.right, style: head),
                              ),
                            SizedBox(
                              width: wStatus,
                              child: Text(t.label('Status'), textAlign: TextAlign.center, style: head),
                            ),
                          ],
                        ),
                      ),
                      if (withWage.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(28),
                          child: Center(
                            child: Text('Belum ada upah tercatat.', style: AppFonts.sans(size: 14, color: t.textMuted)),
                          ),
                        )
                      else
                        for (final p in withWage) ...[
                          const Divider(),
                          InkWell(
                            key: ValueKey('wage-${p.id}'),
                            onTap: () => context.go('/projects/${p.id}'),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p.name,
                                          style: AppFonts.sans(size: 14, weight: FontWeight.w500, color: t.text),
                                        ),
                                        if (p.customerName != null)
                                          Text(p.customerName!, style: AppFonts.sans(size: 12, color: t.textMuted)),
                                      ],
                                    ),
                                  ),
                                  for (final v in [p.wage, p.paid, p.unpaid])
                                    SizedBox(
                                      width: wMoney,
                                      child: Text(
                                        formatIDR(v),
                                        textAlign: TextAlign.right,
                                        style: AppFonts.mono(size: 13, color: t.text),
                                      ),
                                    ),
                                  SizedBox(
                                    width: wStatus,
                                    child: Center(child: StatusBadge(p.payStatus.label, tone: p.payStatus.tone)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                    ],
                  ),
                ),
              ],
            );
          }),
        ),
      ],
    );
  }
}
