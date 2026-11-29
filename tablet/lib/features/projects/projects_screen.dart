import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../auth/auth.dart';
import '../rab/rab_detail_data.dart';
import 'project_data.dart';
import 'project_dialogs.dart';
import 'project_tabs.dart';
import '../sales/project_invoice_tab.dart';

/// K5–K7 · Proyek: daftar di kiri, detail bertab di kanan (potret: bergantian).
class ProjectsScreen extends ConsumerWidget {
  const ProjectsScreen({super.key, this.selectedId});

  final int? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(projectListProvider);
    final all = list.value ?? const <ProjectSummary>[];
    final running = all.where((p) => p.status == ProjectStatus.inProgress).length;
    final isAdmin = ref.watch(authControllerProvider).value?.isAdmin ?? false;

    Future<void> create() async {
      final input = await showProjectInfoDialog(context);
      if (input == null || !context.mounted) return;
      try {
        final id = await ref
            .read(projectRepositoryProvider)
            .create(
              name: input.name,
              customerName: input.customerName,
              jobType: input.jobType,
              description: input.description,
            );
        ref.invalidate(projectListProvider);
        if (context.mounted) context.go('/projects/$id');
      } catch (e) {
        if (context.mounted) showMessage(context, errorText(e), error: true);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Proyek',
          subtitle: list.hasValue ? '${all.length} proyek · $running berjalan' : null,
          actions: [
            if (isAdmin)
              FilledButton.icon(
                key: const Key('project-add'),
                onPressed: create,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Tambah Proyek'),
              ),
          ],
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth >= 1000;
              final listPanel = _ListPanel(selectedId: selectedId, list: list);
              if (wide) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(width: 372, child: listPanel),
                      const SizedBox(width: 16),
                      Expanded(
                        child: selectedId == null
                            ? const _NoSelection()
                            : _DetailPanel(key: GlobalObjectKey(selectedId!), id: selectedId!, showBack: false),
                      ),
                    ],
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: selectedId == null
                    ? listPanel
                    : _DetailPanel(key: GlobalObjectKey(selectedId!), id: selectedId!, showBack: true),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _NoSelection extends StatelessWidget {
  const _NoSelection();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Panel(
      fill: true,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.folder_open_outlined, size: 40, color: t.textMuted),
            const SizedBox(height: 10),
            Text('Pilih proyek di sebelah kiri', style: AppFonts.sans(size: 15, color: t.textMuted)),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Daftar

class _ListPanel extends ConsumerWidget {
  const _ListPanel({required this.selectedId, required this.list});

  final int? selectedId;
  final AsyncValue<List<ProjectSummary>> list;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final filter = ref.watch(projectFilterProvider);
    final query = ref.watch(projectQueryProvider);
    final shown = (list.value ?? const <ProjectSummary>[])
        .where((p) => filter.accepts(p.status) && p.matches(query))
        .toList();

    Future<void> refresh() async {
      ref.invalidate(projectListProvider);
      try {
        await ref.read(projectListProvider.future);
      } catch (_) {}
    }

    return Panel(
      padding: EdgeInsets.zero,
      fill: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const Key('project-search'),
                  onChanged: ref.read(projectQueryProvider.notifier).set,
                  decoration: const InputDecoration(
                    hintText: 'Cari nama atau deskripsi…',
                    prefixIcon: Icon(Icons.search, size: 18),
                  ),
                ),
                const SizedBox(height: 10),
                SegmentedTabs<ProjectFilter>(
                  values: ProjectFilter.values,
                  value: filter,
                  label: (f) => f.label,
                  onChanged: ref.read(projectFilterProvider.notifier).set,
                  keyPrefix: 'project-filter',
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: switch (list) {
              AsyncValue(:final error?) when !list.hasValue => ErrorView(error: error, onRetry: refresh),
              AsyncValue(hasValue: true) => RefreshIndicator(
                onRefresh: refresh,
                child: shown.isEmpty
                    ? ListView(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(32),
                            child: Text(
                              'Tidak ada proyek ${filter == ProjectFilter.all ? '' : filter.label.toLowerCase()} yang cocok.',
                              textAlign: TextAlign.center,
                              style: AppFonts.sans(size: 14, color: t.textMuted),
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        itemCount: shown.length,
                        separatorBuilder: (_, _) => const Divider(),
                        itemBuilder: (context, i) => _ProjectRow(p: shown[i], selected: shown[i].id == selectedId),
                      ),
              ),
              _ => const LoadingView(),
            },
          ),
        ],
      ),
    );
  }
}

class _ProjectRow extends StatelessWidget {
  const _ProjectRow({required this.p, required this.selected});

  final ProjectSummary p;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final compact = formatCompactIDR(p.revenue).replaceFirst('Rp ', '');
    return Material(
      color: selected ? Accent.c50 : t.surface,
      child: InkWell(
        key: ValueKey('project-row-${p.id}'),
        onTap: () => context.go('/projects/${p.id}'),
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 12, 16, 12),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: selected ? t.primary : Colors.transparent, width: 3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.sans(size: 15, weight: FontWeight.w600, color: t.text),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    p.revenue == 0 ? '—' : compact,
                    style: AppFonts.mono(size: 14, weight: FontWeight.w600, color: t.text),
                  ),
                ],
              ),
              if (p.subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  p.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(size: 13, color: t.textMuted),
                ),
              ],
              const SizedBox(height: 6),
              StatusBadge(p.status.label, tone: p.status.tone),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Detail

enum _Tab { info, files, items, invoice, revenue }

class _DetailPanel extends ConsumerStatefulWidget {
  const _DetailPanel({super.key, required this.id, required this.showBack});

  final int id;
  final bool showBack;

  @override
  ConsumerState<_DetailPanel> createState() => _DetailPanelState();
}

class _DetailPanelState extends ConsumerState<_DetailPanel> {
  _Tab _tab = _Tab.info;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(projectDetailProvider(widget.id));
    final isAdmin = ref.watch(authControllerProvider).value?.isAdmin ?? false;
    return Panel(
      padding: EdgeInsets.zero,
      fill: true,
      child: switch (async) {
        AsyncValue(:final value?) => _detail(value, isAdmin),
        AsyncValue(:final error?) => ErrorView(
          error: error,
          onRetry: () => ref.invalidate(projectDetailProvider(widget.id)),
        ),
        _ => const LoadingView(),
      },
    );
  }

  Widget _detail(ProjectDetail p, bool isAdmin) {
    final t = context.tokens;

    Future<void> editInfo() async {
      final input = await showProjectInfoDialog(context, initial: p);
      if (input == null || !mounted) return;
      await runProjectAction(
        context,
        ref,
        p.id,
        () => ref
            .read(projectRepositoryProvider)
            .updateInfo(
              p.id,
              name: input.name,
              customerName: input.customerName,
              jobType: input.jobType,
              description: input.description,
            ),
        success: 'Info proyek disimpan',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(widget.showBack ? 8 : 20, 14, 16, 0),
          child: Row(
            children: [
              if (widget.showBack)
                IconButton(
                  key: const Key('project-back'),
                  tooltip: 'Kembali ke daftar',
                  onPressed: () => context.go('/projects'),
                  icon: const Icon(Icons.arrow_back),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      key: const Key('project-title'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.sans(size: 19, weight: FontWeight.w600, color: t.textTitle),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        StatusBadge(p.status.label, tone: p.status.tone),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            p.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.sans(size: 13, color: t.textMuted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (isAdmin)
                OutlinedButton.icon(
                  key: const Key('project-edit'),
                  onPressed: editInfo,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Ubah info'),
                ),
              if (p.hasRab) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  key: const Key('project-open-rab'),
                  onPressed: () => context.go('/rab/${p.rabId}'),
                  icon: const Icon(Icons.assignment_outlined, size: 18),
                  label: const Text('Buka RAB'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final (tab, label) in [
                (_Tab.info, 'Info'),
                (_Tab.files, 'File'),
                (_Tab.items, 'Item'),
                (_Tab.invoice, 'Invoice'),
                (_Tab.revenue, 'Revenue'),
              ])
                InkWell(
                  key: Key('project-tab-${tab.name}'),
                  onTap: () => setState(() => _tab = tab),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: _tab == tab ? t.primary : Colors.transparent, width: 2)),
                    ),
                    child: Text(
                      label,
                      style: AppFonts.sans(
                        size: 15,
                        weight: _tab == tab ? FontWeight.w600 : FontWeight.w400,
                        color: _tab == tab ? t.primaryText : t.textMuted,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: switch (_tab) {
            _Tab.info => ProjectInfoTab(p: p, onOpenItems: () => setState(() => _tab = _Tab.items)),
            _Tab.items => ProjectItemsTab(p: p, canEdit: isAdmin),
            _Tab.revenue => ProjectRevenueTab(p: p, canEdit: isAdmin),
            _Tab.files => const _WebOnly(
              icon: Icons.folder_outlined,
              text: 'Foto & dokumen proyek belum ada di aplikasi tablet. Sementara buka di versi web.',
            ),
            _Tab.invoice => ProjectInvoiceTab(p: p),
          },
        ),
      ],
    );
  }
}

class _WebOnly extends StatelessWidget {
  const _WebOnly({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 36, color: t.textMuted),
            const SizedBox(height: 10),
            Text(
              text,
              textAlign: TextAlign.center,
              style: AppFonts.sans(size: 14, color: t.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
