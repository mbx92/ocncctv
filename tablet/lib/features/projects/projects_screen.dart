import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart' show SearchBox;
import '../../widgets/common.dart';
import '../access/access_data.dart';
import '../access/access_tab.dart';
import '../auth/auth.dart';
import '../rab/rab_detail_data.dart';
import '../sales/project_invoice_tab.dart';
import '../sales/sales_data.dart' show saleForProjectProvider;
import 'project_data.dart';
import 'project_dialogs.dart';
import 'project_files_tab.dart';
import 'project_tabs.dart';

/// Proyek: daftar di kiri, detail bertab di kanan. Potret: bergantian.
class ProjectsScreen extends ConsumerWidget {
  const ProjectsScreen({super.key, this.selectedId, this.initialTab, this.action});

  final int? selectedId;

  /// Nama tab yang langsung dibuka, mis. dari halaman Akses.
  final String? initialTab;
  final AccessAction? action;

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

    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 1000;
        final id = selectedId;
        final detail = id == null
            ? null
            : _Detail(
                key: GlobalObjectKey<_DetailState>(id),
                id: id,
                wide: wide,
                initialTab: initialTab,
                action: action,
              );
        if (!wide && detail != null) return detail;
        final header = PageHeader(
          title: 'Proyek',
          subtitle: list.hasValue ? '${all.length} proyek, $running sedang dikerjakan' : null,
          actions: [
            if (isAdmin)
              FilledButton.icon(
                key: const Key('project-add'),
                onPressed: create,
                icon: const Icon(HeroiconsOutline.plus),
                label: const Text('Tambah proyek'),
              ),
          ],
        );
        final listing = _ProjectList(selectedId: id, list: list, autoOpen: wide);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(width: 340, child: listing),
                          const SizedBox(width: 20),
                          Expanded(
                            child:
                                detail ??
                                const Align(
                                  alignment: Alignment.topCenter,
                                  child: Panel(
                                    child: EmptyState(
                                      icon: HeroiconsOutline.folderOpen,
                                      title: 'Pilih proyek di sebelah kiri',
                                    ),
                                  ),
                                ),
                          ),
                        ],
                      )
                    : listing,
              ),
            ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Daftar

class _ProjectList extends ConsumerStatefulWidget {
  const _ProjectList({required this.selectedId, required this.list, required this.autoOpen});

  final int? selectedId;
  final AsyncValue<List<ProjectSummary>> list;

  /// Layar lebar: buka proyek pertama supaya sisi kanan tidak kosong.
  final bool autoOpen;

  @override
  ConsumerState<_ProjectList> createState() => _ProjectListState();
}

class _ProjectListState extends ConsumerState<_ProjectList> {
  late final _search = TextEditingController(text: ref.read(projectQueryProvider));

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(projectListProvider);
    try {
      await ref.read(projectListProvider.future);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.list;
    final filter = ref.watch(projectFilterProvider);
    final query = ref.watch(projectQueryProvider);
    final matched = (list.value ?? const <ProjectSummary>[]).where((p) => p.matches(query)).toList();
    final shown = matched.where((p) => filter.accepts(p.status)).toList();

    if (widget.autoOpen && widget.selectedId == null && shown.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.selectedId == null) context.go('/projects/${shown.first.id}');
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchBox(
          fieldKey: const Key('project-search'),
          hint: 'Nama atau pelanggan',
          width: null,
          controller: _search,
          onChanged: ref.read(projectQueryProvider.notifier).set,
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: TabStrip<ProjectFilter>(
            items: [
              for (final f in ProjectFilter.values)
                TabItem(
                  f,
                  f.label,
                  count: matched.where((p) => f.accepts(p.status)).length,
                  key: Key('project-filter-${f.name}'),
                ),
            ],
            value: filter,
            onChanged: ref.read(projectFilterProvider.notifier).set,
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: switch (list) {
            AsyncValue(:final error?) when !list.hasValue => ErrorView(error: error, onRetry: _refresh),
            AsyncValue(hasValue: true) => RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  Panel(
                    padding: const EdgeInsets.all(12),
                    child: shown.isEmpty
                        ? EmptyState(
                            icon: HeroiconsOutline.folderOpen,
                            title: query.trim().isEmpty
                                ? 'Belum ada proyek ${filter.label.toLowerCase()}'
                                : 'Tidak ada proyek ${filter.label.toLowerCase()} yang cocok',
                          )
                        : Column(
                            children: [for (final p in shown) _ProjectRow(p: p, selected: p.id == widget.selectedId)],
                          ),
                  ),
                ],
              ),
            ),
            _ => const LoadingView(),
          },
        ),
      ],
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
    final date = p.keyDate;
    return SelectableTile(
      key: ValueKey('project-row-${p.id}'),
      selected: selected,
      onTap: () => context.go('/projects/${p.id}'),
      child: Row(
        children: [
          Semantics(label: '${(p.paidShare * 100).round()}% terbayar', child: MiniRing(p.paidShare, size: 36)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(size: 15, weight: FontWeight.w600, color: t.text),
                ),
                Text(
                  [p.customerName ?? 'Tanpa pelanggan', if (p.status == ProjectStatus.pending) 'dari ERP'].join(', '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(size: 13, color: t.textMuted),
                ),
              ],
            ),
          ),
          if (date != null) ...[
            const SizedBox(width: 10),
            Text(formatDayMonth(date), style: AppFonts.sans(size: 13, color: t.text)),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Detail

enum _Tab { info, items, invoice, revenue, access, files }

class _Detail extends ConsumerStatefulWidget {
  const _Detail({super.key, required this.id, required this.wide, this.initialTab, this.action});

  final int id;
  final bool wide;
  final String? initialTab;
  final AccessAction? action;

  @override
  ConsumerState<_Detail> createState() => _DetailState();
}

class _DetailState extends ConsumerState<_Detail> {
  late _Tab _tab = _Tab.values.asNameMap()[widget.initialTab] ?? _Tab.info;
  late AccessAction? _action = widget.action;
  final _draft = ItemsDraft();
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(_Detail old) {
    super.didUpdateWidget(old);
    final wish = _Tab.values.asNameMap()[widget.initialTab];
    if (old.initialTab != widget.initialTab && wish != null) _tab = wish;
    if (old.action != widget.action) _action = widget.action;
  }

  @override
  void dispose() {
    _draft.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _open(_Tab tab) => setState(() => _tab = tab);

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(projectDetailProvider(widget.id));
    final isAdmin = ref.watch(authControllerProvider).value?.isAdmin ?? false;
    return switch (async) {
      AsyncValue(:final value?) => _detail(value, isAdmin),
      AsyncValue(:final error?) => ErrorView(
        error: error,
        onRetry: () => ref.invalidate(projectDetailProvider(widget.id)),
      ),
      _ => const LoadingView(),
    };
  }

  Widget _detail(ProjectDetail p, bool isAdmin) {
    _draft.sync(p);
    final files = ref.watch(projectFilesProvider(p.id)).value;
    final access = ref.watch(projectAccessProvider(p.id)).value;
    final wide = widget.wide;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Money(p: p),
        const SizedBox(height: 16),
        TabStrip<_Tab>(
          items: [
            const TabItem(_Tab.info, 'Ringkasan', key: Key('project-tab-info')),
            TabItem(_Tab.items, 'Item', count: p.itemCount, key: const Key('project-tab-items')),
            const TabItem(_Tab.invoice, 'Invoice', key: Key('project-tab-invoice')),
            const TabItem(_Tab.revenue, 'Revenue & upah', key: Key('project-tab-revenue')),
            TabItem(_Tab.access, 'Akses', count: access?.accesses.length, key: const Key('project-tab-access')),
            TabItem(_Tab.files, 'File', count: files?.length, key: const Key('project-tab-files')),
          ],
          value: _tab,
          onChanged: _open,
        ),
        const SizedBox(height: 16),
        switch (_tab) {
          _Tab.info => ProjectInfoTab(p: p, canEdit: isAdmin, onOpenItems: () => _open(_Tab.items)),
          _Tab.items => ProjectItemsTab(p: p, draft: _draft, canEdit: isAdmin),
          _Tab.revenue => ProjectRevenueTab(p: p, canEdit: isAdmin),
          _Tab.access => ProjectAccessTab(
            projectId: p.id,
            projectName: p.name,
            customerName: p.customerName ?? '',
            projectDone: p.status == ProjectStatus.done,
            action: _action,
            onActionTaken: () => _action = null,
          ),
          _Tab.files => ProjectFilesTab(projectId: p.id),
          _Tab.invoice => ProjectInvoiceTab(p: p, canEdit: isAdmin),
        },
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!wide) _Heading(p: p, isAdmin: isAdmin, wide: false),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => refreshProject(ref, p.id),
            child: SingleChildScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(wide ? 0 : 32, 0, wide ? 0 : 32, 24),
              child: wide
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Heading(p: p, isAdmin: isAdmin, wide: true),
                        body,
                      ],
                    )
                  : body,
            ),
          ),
        ),
        ItemsSaveBar(
          p: p,
          draft: _draft,
          padding: EdgeInsets.fromLTRB(wide ? 0 : 32, 0, wide ? 0 : 32, 20),
          onOpen: _tab == _Tab.items ? null : () => _open(_Tab.items),
        ),
      ],
    );
  }
}

/// Judul proyek, tombol tahap berikutnya, dan menu aksi lain.
class _Heading extends ConsumerWidget {
  const _Heading({required this.p, required this.isAdmin, required this.wide});

  final ProjectDetail p;
  final bool isAdmin;
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final repo = ref.read(projectRepositoryProvider);
    final today = DateUtils.dateOnly(DateTime.now());

    Future<void> run(Future<void> Function() call, String success) =>
        runProjectAction(context, ref, p.id, call, success: success);

    Future<void> editInfo() async {
      final input = await showProjectInfoDialog(context, initial: p);
      if (input == null || !context.mounted) return;
      await run(
        () => repo.updateInfo(
          p.id,
          name: input.name,
          customerName: input.customerName,
          jobType: input.jobType,
          description: input.description,
        ),
        'Info proyek disimpan',
      );
    }

    Future<void> schedule() async {
      final d = await showDatePicker(
        context: context,
        initialDate: p.plannedStartDate ?? today,
        firstDate: DateTime(2020),
        lastDate: DateTime(today.year + 2, 12, 31),
        helpText: 'Tanggal akan dimulai',
      );
      if (d != null && context.mounted) await run(() => repo.schedule(p.id, d), 'Tanggal rencana disimpan');
    }

    Future<void> start() async {
      final ok = await confirmDialog(
        context,
        title: 'Mulai proyek',
        message: '${p.name} dicatat mulai hari ini, ${formatDate(today)}.',
        confirmText: 'Mulai',
      );
      if (ok && context.mounted) await run(() => repo.start(p.id, today), 'Proyek dimulai');
    }

    Future<void> complete() async {
      final ok = await confirmDialog(
        context,
        title: 'Proyek selesai',
        message:
            '${p.name} dicatat selesai hari ini, ${formatDate(today)}. Item proyek tidak bisa diubah lagi setelahnya.',
        confirmText: 'Tandai selesai',
      );
      if (ok && context.mounted) await run(() => repo.complete(p.id, today), 'Proyek ditandai selesai');
    }

    final canSchedule = p.status.notStarted;
    final actions = <Widget>[
      if (isAdmin || canSchedule)
        PopupMenuButton<VoidCallback>(
          key: const Key('project-menu'),
          tooltip: 'Aksi lain',
          onSelected: (f) => f(),
          itemBuilder: (_) => [
            if (isAdmin) PopupMenuItem(key: const Key('project-edit'), value: editInfo, child: const Text('Ubah info')),
            if (canSchedule)
              PopupMenuItem(
                key: const Key('project-schedule'),
                value: schedule,
                child: Text(p.plannedStartDate == null ? 'Jadwalkan' : 'Ubah tanggal rencana'),
              ),
          ],
          icon: const Icon(HeroiconsOutline.ellipsisHorizontal),
        ),
      if (p.hasRab)
        OutlinedButton(
          key: const Key('project-open-rab'),
          onPressed: () => context.go('/rab/${p.rabId}'),
          child: const Text('Buka RAB'),
        ),
      if (canSchedule)
        FilledButton.icon(
          key: const Key('project-start'),
          onPressed: start,
          icon: const Icon(HeroiconsOutline.play),
          label: const Text('Mulai'),
        )
      else if (p.status == ProjectStatus.inProgress)
        FilledButton.icon(
          key: const Key('project-complete'),
          onPressed: complete,
          icon: const Icon(HeroiconsOutline.check),
          label: const Text('Tandai selesai'),
        ),
    ];
    if (!wide) {
      return PageHeader(
        title: p.name,
        titleKey: const Key('project-title'),
        subtitle: p.subtitle,
        badge: StatusBadge(p.status.label, tone: p.status.tone),
        back: 'Proyek',
        onBack: () => context.go('/projects'),
        actions: actions,
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  key: const Key('project-title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(size: 22, weight: FontWeight.w600, color: t.textTitle),
                ),
                const SizedBox(height: 2),
                Text(
                  p.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(size: 13, color: t.textMuted),
                ),
              ],
            ),
          ),
          for (final a in actions) ...[const SizedBox(width: 8), a],
        ],
      ),
    );
  }
}

/// Panel gelap: cincin terbayar dan margin, lalu empat angka.
class _Money extends ConsumerWidget {
  const _Money({required this.p});

  final ProjectDetail p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = p.finance;
    final sale = ref.watch(saleForProjectProvider(p.id)).value;
    final value = f.revenue;
    final paid = sale?.paid == true ? value : p.downPaymentTotal;
    final left = value > paid ? value - paid : 0;
    final share = value <= 0 ? 0.0 : (paid / value).clamp(0, 1).toDouble();
    final margin = f.marginPercent;

    Widget figure(int i, String label, int amount, {Color? color}) => Column(
      key: Key('kpi-$i'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppFonts.sans(size: 13, color: NightPanel.muted),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            formatIDR(amount),
            style: AppFonts.sans(size: 22, weight: FontWeight.w600, color: color ?? NightPanel.text),
          ),
        ),
      ],
    );

    return NightPanel(
      child: Row(
        children: [
          RingGauge(
            outer: share,
            inner: margin == null ? null : (margin / 100).clamp(0, 1).toDouble(),
            value: '${(share * 100).round()}%',
            caption: 'terbayar',
          ),
          const SizedBox(width: 24),
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: figure(0, 'Nilai proyek', value)),
                    const SizedBox(width: 16),
                    Expanded(child: figure(1, 'Sudah dibayar', paid)),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(child: figure(2, 'Sisa', left)),
                    const SizedBox(width: 16),
                    Expanded(
                      child: figure(
                        3,
                        margin == null ? 'Laba' : 'Laba, margin ${formatPercent(margin, digits: 0)}',
                        f.profit,
                        color: f.profit < 0 ? Palette.red300 : null,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
