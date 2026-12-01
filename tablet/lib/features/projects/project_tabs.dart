import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../rab/item_picker.dart';
import '../rab/rab_detail_data.dart';
import '../rab/rab_dialogs.dart';
import '../receipts/receipt_widgets.dart';
import 'project_data.dart';
import 'project_dialogs.dart';

/// Muat ulang detail & daftar setelah perubahan di server.
Future<void> refreshProject(WidgetRef ref, int id) async {
  ref.invalidate(projectDetailProvider(id));
  ref.invalidate(projectListProvider);
  try {
    await ref.read(projectDetailProvider(id).future);
  } catch (_) {
    // ditampilkan ErrorView
  }
}

/// Jalankan aksi ke server dengan snackbar hasil / galat.
Future<bool> runProjectAction(
  BuildContext context,
  WidgetRef ref,
  int id,
  Future<void> Function() call, {
  String? success,
}) async {
  try {
    await call();
    await refreshProject(ref, id);
    if (success != null && context.mounted) showMessage(context, success);
    return true;
  } catch (e) {
    if (context.mounted) showMessage(context, errorText(e), error: true);
    return false;
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 36,
    child: Row(
      children: [
        Expanded(child: SmallLabel(text)),
        ?trailing,
      ],
    ),
  );
}

// ===========================================================================
// K5 · Info

class ProjectInfoTab extends ConsumerWidget {
  const ProjectInfoTab({super.key, required this.p, required this.onOpenItems, this.canEdit = false});

  final ProjectDetail p;
  final VoidCallback onOpenItems;
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final f = p.finance;
    final scope = [
      for (final l in p.rabLines) (l.line, l.reduced ? l.originalQuantity : null, l.omitted, false),
      for (final l in p.extraLines) (l, null, false, true),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      children: [
        _StatusBar(p: p),
        const SizedBox(height: 16),
        Row(
          children: [
            for (final (i, (label, value, color)) in [
              ('Pendapatan', f.revenue, null),
              ('Modal', f.goodsCost, null),
              ('Upah teknisi', f.wageTotal, null),
              ('Laba', f.profit, f.profit >= 0 ? Palette.green700 : Palette.red600),
            ].indexed) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(
                child: Container(
                  key: Key('kpi-$i'),
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  decoration: BoxDecoration(
                    color: t.surfaceMuted,
                    borderRadius: BorderRadius.circular(t.radiusControl),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SmallLabel(label),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          formatNumber(value),
                          style: AppFonts.mono(size: 17, weight: FontWeight.w600, color: color ?? t.text),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 20),
        if (p.description != null) ...[
          Text(p.description!, style: AppFonts.sans(size: 14, color: t.textMuted)),
          const SizedBox(height: 12),
        ],
        _SectionLabel(
          'Lingkup pekerjaan',
          trailing: TextButton(onPressed: onOpenItems, child: const Text('Semua item')),
        ),
        if (scope.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              p.hasRab
                  ? 'RAB proyek ini belum punya baris.'
                  : 'Proyek ini belum terkait RAB. Tambah barang dan jasa di tab Item.',
              style: AppFonts.sans(size: 14, color: t.textMuted),
            ),
          ),
        for (final (line, rabQty, omitted, extra) in scope)
          Container(
            height: 40,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: InkColor.c100)),
            ),
            child: Row(
              children: [
                Icon(omitted ? Icons.close : Icons.check, size: 18, color: omitted ? Palette.red600 : Palette.green600),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    line.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.sans(size: 14, color: omitted ? t.textMuted : t.text),
                  ),
                ),
                if (extra)
                  const StatusBadge('Tambahan', tone: Tone.sky)
                else if (omitted)
                  const StatusBadge('Dibatalkan', tone: Tone.red)
                else if (rabQty != null)
                  const StatusBadge('Dikurangi', tone: Tone.amber),
                const SizedBox(width: 16),
                SizedBox(
                  width: 150,
                  child: Text(
                    rabQty != null && !omitted
                        ? '$rabQty → ${formatNumber(line.quantity)} ${line.unit}'
                        : '${formatNumber(omitted ? (rabQty ?? 0) : line.quantity)} ${line.unit}',
                    textAlign: TextAlign.right,
                    style: AppFonts.mono(size: 13, color: omitted ? t.textMuted : t.text),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: t.surfaceMuted, borderRadius: BorderRadius.circular(t.radiusControl)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (label, value, mono) in [
                ('Teknisi', p.wages.isEmpty ? 'Belum diatur' : p.wages.map((w) => w.name).join(', '), false),
                (
                  p.startedAt != null ? 'Mulai' : 'Tanggal akan dimulai',
                  (p.startedAt ?? p.plannedStartDate) == null ? '—' : formatDate((p.startedAt ?? p.plannedStartDate)!),
                  false,
                ),
                ('Uang muka (DP)', formatIDR(p.downPaymentTotal), true),
              ])
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SmallLabel(label),
                      const SizedBox(height: 6),
                      Text(
                        value,
                        style: mono
                            ? AppFonts.mono(size: 15, weight: FontWeight.w600, color: t.text)
                            : AppFonts.sans(size: 15, weight: FontWeight.w600, color: t.text),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        DownPaymentSection(p: p, canEdit: canEdit),
      ],
    );
  }
}

/// Mulai / selesai / jadwal rencana mulai.
class _StatusBar extends ConsumerWidget {
  const _StatusBar({required this.p});

  final ProjectDetail p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final repo = ref.read(projectRepositoryProvider);
    final today = DateUtils.dateOnly(DateTime.now());

    Future<void> pickSchedule() async {
      final d = await showDatePicker(
        context: context,
        initialDate: p.plannedStartDate ?? today,
        firstDate: DateTime(2020),
        lastDate: DateTime(today.year + 2, 12, 31),
        helpText: 'Tanggal akan dimulai',
      );
      if (d != null && context.mounted) {
        await runProjectAction(context, ref, p.id, () => repo.schedule(p.id, d), success: 'Tanggal rencana disimpan');
      }
    }

    Future<void> start() async {
      if (!await confirmDialog(
        context,
        title: 'Mulai proyek',
        message: 'Mulai "${p.name}" hari ini (${formatDate(today)})?',
        confirmText: 'Mulai',
      )) {
        return;
      }
      if (context.mounted) {
        await runProjectAction(context, ref, p.id, () => repo.start(p.id, today), success: 'Proyek dimulai');
      }
    }

    Future<void> complete() async {
      if (!await confirmDialog(
        context,
        title: 'Proyek selesai',
        message: 'Tandai "${p.name}" selesai hari ini (${formatDate(today)})? Item proyek tidak bisa diubah lagi.',
        confirmText: 'Tandai selesai',
      )) {
        return;
      }
      if (context.mounted) {
        await runProjectAction(
          context,
          ref,
          p.id,
          () => repo.complete(p.id, today),
          success: 'Proyek ditandai selesai',
        );
      }
    }

    final (text, actions) = switch (p.status) {
      ProjectStatus.waiting || ProjectStatus.pending => (
        [
          if (p.status == ProjectStatus.pending) 'Diimpor dari ERP — periksa item & upah, lalu mulai.',
          p.plannedStartDate == null ? 'Belum dijadwalkan' : 'Rencana mulai ${formatDate(p.plannedStartDate!)}',
        ].join(' '),
        [
          OutlinedButton.icon(
            key: const Key('project-schedule'),
            onPressed: pickSchedule,
            icon: const Icon(Icons.event_outlined, size: 18),
            label: Text(p.plannedStartDate == null ? 'Jadwalkan' : 'Ubah tanggal'),
          ),
          FilledButton.icon(
            key: const Key('project-start'),
            onPressed: start,
            icon: const Icon(Icons.play_arrow_outlined, size: 18),
            label: const Text('Mulai'),
          ),
        ],
      ),
      ProjectStatus.inProgress => (
        'Dimulai ${p.startedAt == null ? '—' : formatDate(p.startedAt!)}',
        [
          FilledButton.icon(
            key: const Key('project-complete'),
            onPressed: complete,
            icon: const Icon(Icons.check_circle_outline, size: 18),
            label: const Text('Tandai selesai'),
          ),
        ],
      ),
      ProjectStatus.done => (
        [
          if (p.startedAt != null) 'Dimulai ${formatDate(p.startedAt!)}',
          if (p.completedAt != null) 'selesai ${formatDate(p.completedAt!)}',
        ].join(' · '),
        const <Widget>[],
      ),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
      decoration: BoxDecoration(
        border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(t.radiusControl),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: AppFonts.sans(size: 14, color: t.text)),
          ),
          for (final a in actions) ...[const SizedBox(width: 8), a],
          if (actions.isEmpty) const SizedBox(height: 40),
        ],
      ),
    );
  }
}

// ===========================================================================
// K6 · Item — kurangi qty RAB, tambah item di luar RAB.

class ProjectItemsTab extends ConsumerStatefulWidget {
  const ProjectItemsTab({super.key, required this.p, required this.canEdit});

  final ProjectDetail p;
  final bool canEdit;

  @override
  ConsumerState<ProjectItemsTab> createState() => _ProjectItemsTabState();
}

class _ProjectItemsTabState extends ConsumerState<ProjectItemsTab> {
  late List<ProjectRabLine> _rab = widget.p.rabLines;
  late List<RabLine> _extras = widget.p.extraLines;
  bool _dirty = false;
  bool _saving = false;

  @override
  void didUpdateWidget(ProjectItemsTab old) {
    super.didUpdateWidget(old);
    if (!identical(old.p, widget.p) && !_dirty) {
      _rab = widget.p.rabLines;
      _extras = widget.p.extraLines;
    }
  }

  bool get _editable => widget.canEdit && !widget.p.itemsLocked;

  void _change(VoidCallback f) {
    // Snackbar peringatan jangan menutupi bar "Simpan item".
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      f();
      _dirty = true;
    });
  }

  void _reset() => setState(() {
    _rab = widget.p.rabLines;
    _extras = widget.p.extraLines;
    _dirty = false;
  });

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await runProjectAction(
      context,
      ref,
      widget.p.id,
      () => ref.read(projectRepositoryProvider).saveItems(widget.p.id, _rab, _extras),
      success: 'Item proyek disimpan',
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _dirty = false;
    });
    if (ok) _reset();
  }

  Future<void> _addExtras() async {
    var draft = _extras;
    final result = await showDialog<List<RabLine>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setLocal) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: 520,
            height: 680,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('Tambahan di luar RAB', style: Theme.of(dialogContext).textTheme.titleMedium),
                      ),
                      FilledButton(
                        key: const Key('extras-done'),
                        onPressed: () => Navigator.pop(dialogContext, draft),
                        child: const Text('Selesai'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ItemPicker(lines: draft, onChanged: (l) => setLocal(() => draft = l)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (result != null && !identical(result, _extras)) _change(() => _extras = result);
  }

  Future<void> _editExtra(int i) async {
    final r = await showLineDialog(context, line: _extras[i]);
    if (r == null) return;
    _change(
      () => _extras = r.delete
          ? setQuantity(_extras, i, 0)
          : [for (final (j, l) in _extras.indexed) j == i ? r.line! : l],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final goods = [
      for (final (i, l) in _rab.indexed)
        if (l.line.lineType != LineType.service) i,
    ];
    final services = [
      for (final (i, l) in _rab.indexed)
        if (l.line.lineType == LineType.service) i,
    ];

    Widget rabRows(List<int> idx) => Column(children: [for (final i in idx) _rabRow(i)]);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            children: [
              if (widget.p.hasRab) ...[
                _SectionLabel(
                  'Barang dari RAB',
                  trailing: TextButton(
                    onPressed: () => context.go('/rab/${widget.p.rabId}'),
                    child: const Text('Buka RAB'),
                  ),
                ),
                _tableHeader(t),
                if (goods.isEmpty) _empty(t, 'Tidak ada barang di RAB.'),
                rabRows(goods),
                const SizedBox(height: 16),
                const _SectionLabel('Jasa dari RAB'),
                if (services.isEmpty) _empty(t, 'Tidak ada jasa di RAB.'),
                rabRows(services),
                const SizedBox(height: 16),
              ],
              _SectionLabel(
                'Tambahan di luar RAB',
                trailing: _editable
                    ? FilledButton.tonalIcon(
                        key: const Key('extras-add'),
                        onPressed: _addExtras,
                        style: FilledButton.styleFrom(backgroundColor: t.primarySoft, foregroundColor: t.primaryText),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Tambah'),
                      )
                    : null,
              ),
              if (_extras.isEmpty) _empty(t, 'Belum ada item tambahan.'),
              for (final (i, l) in _extras.indexed)
                InkWell(
                  key: Key('extra-$i'),
                  onTap: _editable ? () => _editExtra(i) : null,
                  child: Container(
                    height: 48,
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: InkColor.c100)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.sans(size: 14, color: t.text),
                          ),
                        ),
                        const StatusBadge('Tambahan', tone: Tone.sky),
                        const SizedBox(width: 16),
                        SizedBox(
                          width: 170,
                          child: Text(
                            '${formatNumber(l.quantity)} ${l.unit} × ${formatNumber(l.salePrice)}',
                            style: AppFonts.mono(size: 12, color: t.textMuted),
                          ),
                        ),
                        SizedBox(
                          width: 110,
                          child: Text(
                            formatNumber(l.amount),
                            textAlign: TextAlign.right,
                            style: AppFonts.mono(size: 14, color: t.text),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              if (widget.p.itemsLocked)
                const _Note(
                  tone: Tone.gray,
                  icon: Icons.lock_outline,
                  text: 'Proyek sudah selesai. Item tidak bisa diubah lagi.',
                )
              else if (!widget.canEdit)
                const _Note(
                  tone: Tone.gray,
                  icon: Icons.lock_outline,
                  text: 'Hanya admin yang bisa mengubah item proyek.',
                )
              else if (widget.p.hasRab)
                const _Note(
                  tone: Tone.amber,
                  icon: Icons.inventory_2_outlined,
                  text: 'Qty aktual hanya bisa dikurangi dari RAB. Butuh lebih? Catat di "Tambahan di luar RAB".',
                ),
            ],
          ),
        ),
        if (_dirty)
          Container(
            key: const Key('items-dirty'),
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
            decoration: BoxDecoration(
              color: Accent.c50,
              border: Border(top: BorderSide(color: t.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Perubahan item belum disimpan',
                    style: AppFonts.sans(size: 14, weight: FontWeight.w500, color: t.text),
                  ),
                ),
                TextButton(onPressed: _saving ? null : _reset, child: const Text('Batal')),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('items-save'),
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Menyimpan…' : 'Simpan item'),
                ),
              ],
            ),
          ),
      ],
    );
  }

  static const _cols = (qtyRab: 72.0, stepper: 140.0, cost: 100.0, amount: 120.0);

  Widget _tableHeader(OcnTokens t) => Container(
    height: 36,
    color: t.surfaceMuted,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Row(
      children: [
        const Expanded(child: SmallLabel('Item')),
        SizedBox(
          width: _cols.qtyRab,
          child: const SmallLabel('Qty RAB', textAlign: TextAlign.right),
        ),
        SizedBox(
          width: _cols.stepper,
          child: const SmallLabel('Qty aktual', textAlign: TextAlign.center),
        ),
        SizedBox(
          width: _cols.cost,
          child: const SmallLabel('Modal', textAlign: TextAlign.right),
        ),
        SizedBox(
          width: _cols.amount,
          child: const SmallLabel('Jumlah', textAlign: TextAlign.right),
        ),
      ],
    ),
  );

  Widget _rabRow(int i) {
    final t = context.tokens;
    final l = _rab[i];
    final changed = l.quantity != widget.p.rabLines[i].quantity;
    final service = l.line.lineType == LineType.service;
    return Container(
      key: Key('rabline-$i'),
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: changed ? Accent.c50 : null,
        border: Border(bottom: BorderSide(color: InkColor.c100)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.line.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(
                    size: 14,
                    color: l.omitted ? t.textMuted : t.text,
                  ).copyWith(decoration: l.omitted ? TextDecoration.lineThrough : null),
                ),
                Text(
                  [
                    service ? '${l.line.unit} × ${formatNumber(l.line.salePrice)}' : 'per ${l.line.unit}',
                    if (l.line.stockQuantity != null) 'stok ${formatNumber(l.line.stockQuantity)}',
                    if (l.omitted) 'dibatalkan',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(size: 12, color: l.omitted ? Palette.red600 : t.textMuted),
                ),
              ],
            ),
          ),
          SizedBox(
            width: _cols.qtyRab,
            child: Text(
              formatNumber(l.originalQuantity),
              textAlign: TextAlign.right,
              style: AppFonts.mono(size: 14, color: t.textMuted),
            ),
          ),
          SizedBox(
            width: _cols.stepper,
            child: Center(
              child: _editable
                  ? _QtyStepper(
                      keyName: 'rab-$i',
                      value: l.quantity,
                      canMinus: l.quantity > 0,
                      canPlus: l.quantity < l.originalQuantity,
                      onChanged: (q) =>
                          _change(() => _rab = [for (final (j, x) in _rab.indexed) j == i ? x.withQuantity(q) : x]),
                      onBlockedPlus: () => showMessage(
                        context,
                        'Qty aktual tidak bisa melebihi RAB (${formatNumber(l.originalQuantity)}). Tambah lewat "Tambahan di luar RAB".',
                      ),
                    )
                  : Text(
                      formatNumber(l.quantity),
                      style: AppFonts.mono(size: 14, weight: FontWeight.w600, color: t.text),
                    ),
            ),
          ),
          SizedBox(
            width: _cols.cost,
            child: Text(
              service ? '—' : formatNumber(l.line.costPrice),
              textAlign: TextAlign.right,
              style: AppFonts.mono(size: 14, color: t.text),
            ),
          ),
          SizedBox(
            width: _cols.amount,
            child: Text(
              formatNumber(l.line.amount),
              textAlign: TextAlign.right,
              style: AppFonts.mono(size: 14, color: t.text),
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty(OcnTokens t, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
    child: Text(text, style: AppFonts.sans(size: 13, color: t.textMuted)),
  );
}

class _QtyStepper extends StatelessWidget {
  const _QtyStepper({
    required this.keyName,
    required this.value,
    required this.canMinus,
    required this.canPlus,
    required this.onChanged,
    required this.onBlockedPlus,
  });

  final String keyName;
  final int value;
  final bool canMinus;
  final bool canPlus;
  final ValueChanged<int> onChanged;
  final VoidCallback onBlockedPlus;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      height: 36,
      decoration: BoxDecoration(color: t.surfaceMuted, borderRadius: BorderRadius.circular(18)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: Key('minus-$keyName'),
            visualDensity: VisualDensity.compact,
            onPressed: canMinus ? () => onChanged(value - 1) : null,
            icon: Icon(Icons.remove, size: 18, color: canMinus ? t.primaryText : t.textMuted),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 32),
            child: Text(
              formatNumber(value),
              textAlign: TextAlign.center,
              style: AppFonts.mono(size: 14, weight: FontWeight.w600, color: t.text),
            ),
          ),
          IconButton(
            key: Key('plus-$keyName'),
            visualDensity: VisualDensity.compact,
            onPressed: canPlus ? () => onChanged(value + 1) : onBlockedPlus,
            icon: Icon(Icons.add, size: 18, color: canPlus ? t.primaryText : t.textMuted),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.tone, required this.icon, required this.text});

  final Tone tone;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(context.tokens.radiusControl)),
    child: Row(
      children: [
        Icon(icon, size: 18, color: tone.fg),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: AppFonts.sans(size: 13, weight: FontWeight.w500, color: tone.fg),
          ),
        ),
      ],
    ),
  );
}

// ===========================================================================
// K7 · Revenue

class ProjectRevenueTab extends ConsumerWidget {
  const ProjectRevenueTab({super.key, required this.p, required this.canEdit});

  final ProjectDetail p;
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final f = p.finance;

    Future<void> editWages() async {
      final wages = await showWagesDialog(context, wages: p.wages, shareable: f.netService);
      if (wages == null || !context.mounted) return;
      await runProjectAction(
        context,
        ref,
        p.id,
        () => ref.read(projectRepositoryProvider).saveWages(p.id, wages),
        success: 'Upah teknisi disimpan',
      );
    }

    Widget row(String title, String? sub, int value, {bool minus = false, Widget? action, Key? key}) => Container(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: InkColor.c100)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppFonts.sans(size: 14, weight: FontWeight.w500, color: t.text),
                ),
                if (sub != null && sub.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(sub, style: AppFonts.sans(size: 12, color: t.textMuted)),
                ],
                ?action,
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            minus ? '- ${formatNumber(value)}' : formatNumber(value),
            style: AppFonts.mono(size: 14, color: minus ? Palette.red600 : t.text),
          ),
        ],
      ),
    );

    Widget total(String label, String value, {required Color bg, required Color fg, Key? key}) => Container(
      key: key,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(t.radiusControl)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SmallLabel(label),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: AppFonts.mono(size: 19, weight: FontWeight.w600, color: fg),
            ),
          ),
        ],
      ),
    );

    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionLabel('Revenue proyek'),
        row(
          'Pendapatan barang',
          f.lotSale > 0 ? 'termasuk 1 Lot consumable ${formatIDR(f.lotSale)}' : null,
          f.goodsSale,
        ),
        row('Pendapatan jasa', 'harga jual pemasangan / jasa', f.serviceSale),
        row('Total sebelum diskon', null, f.grossRevenue),
        row('Diskon', 'dari penjualan / invoice', f.discountAmount, minus: true),
        total('Total pendapatan', formatIDR(f.revenue), bg: t.surfaceMuted, fg: t.text, key: const Key('rev-total')),
      ],
    );
    final profitPositive = f.profit >= 0;
    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionLabel('Biaya & laba'),
        row(
          'Modal barang',
          f.materialCost > 0 ? 'harga pokok item + perlengkapan ${formatIDR(f.materialCost)}' : 'harga pokok item',
          f.goodsCost,
          minus: true,
        ),
        row('Sisa jasa untuk upah', 'jasa − perlengkapan terpakai', f.netService),
        row(
          'Upah teknisi',
          p.wages.isEmpty ? 'belum diatur' : p.wages.map((w) => '${w.name} ${formatCompactIDR(w.amount)}').join(' · '),
          f.wageTotal,
          minus: true,
          key: const Key('rev-wages'),
          action: canEdit
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const Key('wages-edit'),
                    onPressed: editWages,
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 32)),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Atur upah'),
                  ),
                )
              : null,
        ),
        row(
          'Pengeluaran terkait',
          p.expenses.isEmpty ? 'tidak ada' : p.expenses.map((e) => e.description).take(3).join(', '),
          f.expenseTotal,
          minus: true,
        ),
        total(
          'Laba proyek',
          '${formatIDR(f.profit)}${f.marginPercent == null ? '' : ' · ${formatPercent(f.marginPercent)}'}',
          bg: profitPositive ? Palette.green100 : Palette.red100,
          fg: profitPositive ? Palette.green700 : Palette.red700,
          key: const Key('rev-profit'),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, c) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        children: [
          if (c.maxWidth >= 640)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: left),
                const SizedBox(width: 40),
                Expanded(child: right),
              ],
            )
          else ...[
            left,
            const SizedBox(height: 24),
            right,
          ],
        ],
      ),
    );
  }
}
