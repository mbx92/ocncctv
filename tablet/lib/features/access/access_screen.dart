import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart';
import '../../widgets/common.dart';
import '../projects/project_data.dart';
import '../rab/rab_detail_data.dart' show errorText;
import 'access_data.dart';
import 'access_dialogs.dart';

/// Akses Perangkat: password perangkat semua pelanggan dan status serah terimanya.
class AccessScreen extends ConsumerStatefulWidget {
  const AccessScreen({super.key});

  @override
  ConsumerState<AccessScreen> createState() => _AccessScreenState();
}

class _AccessScreenState extends ConsumerState<AccessScreen> {
  String _query = '';
  HandoverStatus? _status;

  Future<void> _add() async {
    final List<ProjectSummary> projects;
    try {
      projects = await ref.read(projectRepositoryProvider).list();
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
      return;
    }
    if (!mounted) return;
    final id = await showAccessForm(context, projects: projects);
    if (id == null || !mounted) return;
    ref.invalidate(accessListProvider);
    showMessage(context, 'Akses disimpan');
    context.go('/projects/$id?tab=access');
  }

  void _open(AccessProject r) {
    final action = switch (r.status) {
      HandoverStatus.pending => '&aksi=serahkan',
      HandoverStatus.waiting => '&aksi=kirim',
      _ => '',
    };
    context.go('/projects/${r.id}?tab=access$action');
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(accessListProvider);
    final all = async.value ?? const <AccessProject>[];
    final total = all.fold(0, (n, r) => n + r.accessCount);
    final customers = {for (final r in all) r.who.toLowerCase()}.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Akses perangkat',
          subtitle: async.hasValue ? '$total akses di $customers pelanggan' : null,
          actions: [
            FilledButton.icon(
              key: const Key('access-new'),
              onPressed: _add,
              icon: const Icon(HeroiconsOutline.plus),
              label: const Text('Tambah akses'),
            ),
          ],
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
            child: switch (async) {
              AsyncValue(hasValue: true) => all.isEmpty ? _empty() : _content(all),
              AsyncValue(:final error?) => ErrorView(error: error, onRetry: () => ref.invalidate(accessListProvider)),
              _ => const LoadingView(),
            },
          ),
        ),
      ],
    );
  }

  Widget _empty() => Align(
    alignment: Alignment.topCenter,
    child: Panel(
      child: EmptyState(
        icon: HeroiconsOutline.key,
        title: 'Belum ada akses tersimpan',
        text: 'Catat password NVR, kamera, dan WiFi saat memasang, lalu serahkan ke pelanggan dengan tanda terima.',
        action: FilledButton.icon(
          onPressed: _add,
          icon: const Icon(HeroiconsOutline.plus),
          label: const Text('Tambah akses'),
        ),
      ),
    ),
  );

  Widget _content(List<AccessProject> all) {
    final q = _query.trim().toLowerCase();
    final matched = all.where((r) => r.matches(q)).toList()..sort(AccessProject.compare);
    final rows = matched.where((r) => _status == null || r.status == _status).toList();
    int count(HandoverStatus s) => matched.where((r) => r.status == s).length;
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900;
        final tabs = TabStrip<HandoverStatus?>(
          items: [
            TabItem(null, 'Semua', count: matched.length, key: const Key('access-filter-all')),
            for (final s in [HandoverStatus.pending, HandoverStatus.waiting, HandoverStatus.accepted])
              TabItem(s, s.label, count: count(s), key: Key('access-filter-${s.name}')),
          ],
          value: _status,
          onChanged: (s) => setState(() => _status = s),
        );
        final search = SearchBox(
          hint: 'Pelanggan, IP, nomor seri',
          fieldKey: const Key('access-search'),
          width: wide ? 280 : null,
          onChanged: (v) => setState(() => _query = v),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Summary(all),
            const SizedBox(height: 20),
            if (wide)
              Row(
                children: [
                  Expanded(child: tabs),
                  const SizedBox(width: 16),
                  search,
                ],
              )
            else ...[
              tabs,
              const SizedBox(height: 12),
              search,
            ],
            const SizedBox(height: 16),
            Expanded(
              child: AppTable(
                fill: true,
                onRefresh: () => ref.refresh(accessListProvider.future),
                cols: [
                  const Col('Pelanggan', flex: 3),
                  Col('Akses', width: wide ? 90 : 78),
                  Col('Serah terima', flex: wide ? 3 : 2),
                  if (wide) const Col('Diminta ulang', width: 130),
                  Col('', width: wide ? 148 : 142, right: true),
                ],
                empty: const EmptyState(icon: HeroiconsOutline.key, title: 'Tidak ada yang cocok'),
                rows: [
                  for (final r in rows)
                    TableLine(key: Key('access-row-${r.id}'), onTap: () => context.go('/projects/${r.id}?tab=access'), [
                      CellTitle(r.who, subtitle: r.customerName.isEmpty ? null : r.name),
                      '${r.accessCount}',
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          StatusBadge(r.status.label, tone: r.status.tone),
                          const SizedBox(height: 4),
                          SmallLabel(r.note),
                        ],
                      ),
                      if (wide) (r.latest?.resendCount ?? 0) > 0 ? '${r.latest!.resendCount} kali' : '',
                      r.late
                          ? FilledButton(
                              key: Key('access-action-${r.id}'),
                              onPressed: () => _open(r),
                              child: const Text('Serahkan'),
                            )
                          : OutlinedButton(
                              key: Key('access-action-${r.id}'),
                              onPressed: () => _open(r),
                              child: Text(switch (r.status) {
                                HandoverStatus.pending => 'Serahkan',
                                HandoverStatus.waiting => 'Kirim ulang',
                                _ => 'Buka',
                              }),
                            ),
                    ]),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.all);

  final List<AccessProject> all;

  @override
  Widget build(BuildContext context) {
    final late = all.where((r) => r.late).toList();
    final names = {for (final r in late) r.who}.toList();
    final sentence = names.isEmpty
        ? 'Semua proyek selesai sudah punya bukti terima.'
        : '${names.length > 2 ? '${names.take(2).join(', ')}, dan ${names.length - 2} lainnya' : names.join(' dan ')} belum punya bukti terima.';
    final weak = all.fold(0, (n, r) => n + r.weakCount);
    int count(HandoverStatus s) => all.where((r) => r.status == s).length;
    Widget figure(String label, int value, {Color? color}) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppFonts.sans(size: 13, color: NightPanel.muted)),
        const SizedBox(height: 2),
        Text(
          '$value',
          style: AppFonts.sans(size: 22, weight: FontWeight.w600, color: color ?? NightPanel.text),
        ),
      ],
    );
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Selesai, akses belum diserahkan', style: AppFonts.sans(size: 13, color: NightPanel.muted)),
        const SizedBox(height: 4),
        Text(
          '${late.length} proyek',
          key: const Key('access-late'),
          style: AppFonts.sans(size: 28, weight: FontWeight.w600, color: NightPanel.text),
        ),
        const SizedBox(height: 4),
        Text(sentence, style: AppFonts.sans(color: NightPanel.muted, height: 1.45)),
      ],
    );
    final figures = [
      figure('Menunggu', count(HandoverStatus.waiting)),
      figure('Diterima', count(HandoverStatus.accepted)),
      figure('Password bawaan', weak, color: weak > 0 ? Palette.amber400 : null),
    ];
    return NightPanel(
      child: LayoutBuilder(
        builder: (context, c) => c.maxWidth >= 860
            ? Row(
                children: [
                  Expanded(child: head),
                  for (final f in figures) ...[const SizedBox(width: 40), f],
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  head,
                  const SizedBox(height: 20),
                  Row(children: [for (final f in figures) Expanded(child: f)]),
                ],
              ),
      ),
    );
  }
}
