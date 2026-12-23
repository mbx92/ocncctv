import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart';
import '../../widgets/common.dart';
import '../access/access_data.dart' show projectAccessProvider;
import '../rab/item_picker.dart';
import '../rab/rab_detail_data.dart';
import '../rab/rab_dialogs.dart';
import 'project_data.dart';
import 'project_dialogs.dart';

/// Muat ulang detail & daftar setelah perubahan di server.
Future<void> refreshProject(WidgetRef ref, int id) async {
  ref.invalidate(projectDetailProvider(id));
  ref.invalidate(projectListProvider);
  ref.invalidate(projectAccessProvider(id));
  try {
    await ref.read(projectDetailProvider(id).future);
  } catch (_) {
    // ditampilkan ErrorView
  }
}

/// Jalankan aksi ke server lalu tampilkan hasil atau galatnya.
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

Future<void> _editWages(BuildContext context, WidgetRef ref, ProjectDetail p) async {
  final wages = await showWagesDialog(context, wages: p.wages, shareable: p.finance.netService);
  if (wages == null || !context.mounted) return;
  await runProjectAction(
    context,
    ref,
    p.id,
    () => ref.read(projectRepositoryProvider).saveWages(p.id, wages),
    success: 'Upah teknisi disimpan',
  );
}

Widget _hint(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 10),
  child: Text(text, style: AppFonts.sans(color: context.tokens.textMuted)),
);

// ===========================================================================
// Ringkasan

class ProjectInfoTab extends ConsumerWidget {
  const ProjectInfoTab({super.key, required this.p, required this.onOpenItems, this.canEdit = false});

  final ProjectDetail p;
  final VoidCallback onOpenItems;
  final bool canEdit;

  static const _shown = 6;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = [
      for (final l in p.rabLines) (l.line, l.reduced ? l.originalQuantity : null, l.omitted, false),
      for (final l in p.extraLines) (l, null, false, true),
    ];
    final rows = scope.take(_shown).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (p.status == ProjectStatus.pending) ...[
          const NoteBox('Proyek ini masuk dari ERP. Periksa item dan upahnya, lalu mulai.', tone: Tone.amber),
          const SizedBox(height: 16),
        ],
        Panel(
          title: 'Lingkup pekerjaan',
          trailing: LinkAction('Semua item', key: const Key('project-all-items'), onTap: onOpenItems),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (p.description != null) _hint(context, p.description!),
              if (scope.isEmpty)
                _hint(
                  context,
                  p.hasRab
                      ? 'RAB proyek ini belum punya baris.'
                      : 'Proyek ini belum terkait RAB. Tambah barang dan jasa di tab Item.',
                ),
              for (final (i, (line, rabQty, omitted, extra)) in rows.indexed)
                ListLine(
                  title: line.name,
                  subtitle: omitted
                      ? '${formatNumber(rabQty ?? 0)} ${line.unit}'
                      : '${formatNumber(line.quantity)} ${line.unit}${rabQty == null ? '' : ', dari ${formatNumber(rabQty)}'}',
                  badge: extra
                      ? const StatusBadge('Tambahan', tone: Tone.sky)
                      : omitted
                      ? const StatusBadge('Dibatalkan', tone: Tone.red)
                      : rabQty != null
                      ? const StatusBadge('Dikurangi', tone: Tone.amber)
                      : null,
                  value: formatIDR(line.amount),
                  last: i == rows.length - 1,
                ),
              if (scope.length > _shown) _hint(context, 'Dan ${scope.length - _shown} item lain.'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Panel(
          title: 'Teknisi dan upah',
          trailing: canEdit ? LinkAction('Atur upah', onTap: () => _editWages(context, ref, p)) : null,
          child: p.wages.isEmpty
              ? _hint(context, 'Belum ada teknisi di proyek ini.')
              : Column(
                  children: [
                    for (final (i, w) in p.wages.indexed)
                      ListLine(
                        title: w.name,
                        subtitle: w.paidLabel,
                        value: formatIDR(w.amount),
                        last: i == p.wages.length - 1,
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

// ===========================================================================
// Item: kurangi jumlah dari RAB, tambah item di luar RAB.

/// Perubahan item yang belum disimpan. Disimpan di atas tab supaya tidak hilang saat pindah tab.
class ItemsDraft extends ChangeNotifier {
  List<ProjectRabLine> rab = const [];
  List<RabLine> extras = const [];
  bool dirty = false;
  bool saving = false;
  ProjectDetail? _from;

  /// Ikuti data server selama belum ada perubahan. Dipanggil saat build, jadi tidak memberi tahu pendengar.
  void sync(ProjectDetail p) {
    if (identical(p, _from) || dirty) return;
    _from = p;
    rab = p.rabLines;
    extras = p.extraLines;
  }

  void change({List<ProjectRabLine>? rab, List<RabLine>? extras}) {
    this.rab = rab ?? this.rab;
    this.extras = extras ?? this.extras;
    dirty = true;
    notifyListeners();
  }

  void reset(ProjectDetail p) {
    dirty = false;
    saving = false;
    _from = null;
    sync(p);
    notifyListeners();
  }

  void setSaving(bool v) {
    saving = v;
    notifyListeners();
  }
}

class ProjectItemsTab extends StatelessWidget {
  const ProjectItemsTab({super.key, required this.p, required this.draft, required this.canEdit});

  final ProjectDetail p;
  final ItemsDraft draft;
  final bool canEdit;

  bool get _editable => canEdit && !p.itemsLocked;

  Future<void> _addExtras(BuildContext context) async {
    final result = await pickItems(context, title: 'Tambahan di luar RAB', lines: draft.extras);
    if (result != null && !identical(result, draft.extras)) draft.change(extras: result);
  }

  Future<void> _editExtra(BuildContext context, int i) async {
    final r = await showLineDialog(context, line: draft.extras[i]);
    if (r == null) return;
    draft.change(
      extras: r.delete
          ? setQuantity(draft.extras, i, 0)
          : [for (final (j, l) in draft.extras.indexed) j == i ? r.line! : l],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: draft,
    builder: (context, _) => LayoutBuilder(builder: (context, c) => _body(context, c.maxWidth >= 680)),
  );

  Widget _body(BuildContext context, bool roomy) {
    List<int> where(bool service) => [
      for (final (i, l) in draft.rab.indexed)
        if ((l.line.lineType == LineType.service) == service) i,
    ];
    final cols = [
      const Col('Item'),
      const Col('RAB', width: 96, right: true),
      const Col('Dipakai', width: 168, right: true),
      if (roomy) const Col('Modal', width: 116, right: true),
      const Col('Jumlah', width: 132, right: true),
    ];
    Widget table(String title, List<int> idx, String empty, {Widget? trailing}) => AppTable(
      title: title,
      trailing: trailing,
      cols: cols,
      empty: _hint(context, empty),
      rows: [for (final i in idx) _rabRow(context, i, roomy)],
    );
    final extras = draft.extras;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (p.hasRab) ...[
          table(
            'Barang dari RAB',
            where(false),
            'Tidak ada barang di RAB.',
            trailing: LinkAction('Buka RAB', onTap: () => context.go('/rab/${p.rabId}')),
          ),
          const SizedBox(height: 16),
          table('Jasa dari RAB', where(true), 'Tidak ada jasa di RAB.'),
          const SizedBox(height: 16),
        ],
        Panel(
          title: p.hasRab ? 'Tambahan di luar RAB' : 'Barang dan jasa',
          trailing: _editable
              ? OutlinedButton.icon(
                  key: const Key('extras-add'),
                  onPressed: () => _addExtras(context),
                  icon: const Icon(HeroiconsOutline.plus),
                  label: const Text('Tambah'),
                )
              : null,
          child: extras.isEmpty
              ? _hint(context, 'Belum ada item tambahan.')
              : Column(
                  children: [
                    for (final (i, l) in extras.indexed)
                      ListLine(
                        key: Key('extra-$i'),
                        title: l.name,
                        subtitle: '${formatNumber(l.quantity)} ${l.unit}, ${formatIDR(l.salePrice)} per ${l.unit}',
                        badge: p.hasRab ? const StatusBadge('Tambahan', tone: Tone.sky) : null,
                        value: formatIDR(l.amount),
                        last: i == extras.length - 1,
                        onTap: _editable ? () => _editExtra(context, i) : null,
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 16),
        if (p.itemsLocked)
          const NoteBox('Proyek sudah selesai. Item tidak bisa diubah lagi.', tone: Tone.gray)
        else if (!canEdit)
          const NoteBox('Hanya admin yang bisa mengubah item proyek.', tone: Tone.gray)
        else if (p.hasRab)
          const NoteBox('Jumlah dipakai hanya bisa dikurangi dari RAB. Butuh lebih? Catat di Tambahan di luar RAB.'),
      ],
    );
  }

  TableLine _rabRow(BuildContext context, int i, bool roomy) {
    final t = context.tokens;
    final l = draft.rab[i];
    final service = l.line.lineType == LineType.service;
    final muted = AppFonts.sans(color: t.textMuted);
    void set(int q) => draft.change(rab: [for (final (j, x) in draft.rab.indexed) j == i ? x.withQuantity(q) : x]);
    void blocked() => showMessage(
      context,
      'Jumlah dipakai tidak bisa melebihi RAB (${formatNumber(l.originalQuantity)}). Catat di Tambahan di luar RAB.',
    );
    return TableLine(key: Key('rabline-$i'), [
      CellTitle(
        l.line.name,
        subtitle: [
          service ? '${formatIDR(l.line.salePrice)} per ${l.line.unit}' : 'Per ${l.line.unit}',
          if (l.line.stockQuantity != null) 'stok ${formatNumber(l.line.stockQuantity)}',
          if (l.omitted) 'dibatalkan',
        ].join(', '),
      ),
      Text('${formatNumber(l.originalQuantity)} ${l.line.unit}', textAlign: TextAlign.right, style: muted),
      _editable
          ? QtyStepper(
              minusKey: Key('minus-rab-$i'),
              plusKey: Key('plus-rab-$i'),
              onMinus: l.quantity > 0 ? () => set(l.quantity - 1) : null,
              onPlus: l.quantity < l.originalQuantity ? () => set(l.quantity + 1) : blocked,
              child: Text(
                formatNumber(l.quantity),
                style: AppFonts.sans(weight: FontWeight.w600, color: t.text),
              ),
            )
          : Text(
              formatNumber(l.quantity),
              style: AppFonts.sans(weight: FontWeight.w600, color: t.text),
            ),
      if (roomy) Text(service ? '-' : formatIDR(l.line.costPrice), textAlign: TextAlign.right, style: muted),
      CellMoney(formatIDR(l.line.amount), color: l.omitted ? t.textMuted : null),
    ]);
  }
}

/// Bar gelap di bawah layar selama ada perubahan item yang belum disimpan.
class ItemsSaveBar extends ConsumerWidget {
  const ItemsSaveBar({super.key, required this.p, required this.draft, required this.padding, this.onOpen});

  final ProjectDetail p;
  final ItemsDraft draft;
  final EdgeInsetsGeometry padding;

  /// Diisi bila tab Item sedang tidak terbuka.
  final VoidCallback? onOpen;

  Future<void> _save(BuildContext context, WidgetRef ref) async {
    draft.setSaving(true);
    final ok = await runProjectAction(
      context,
      ref,
      p.id,
      () => ref.read(projectRepositoryProvider).saveItems(p.id, draft.rab, draft.extras),
      success: 'Item proyek disimpan',
    );
    if (!context.mounted) return;
    if (ok) {
      draft.reset(ref.read(projectDetailProvider(p.id)).value ?? p);
    } else {
      draft.setSaving(false);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListenableBuilder(
    listenable: draft,
    builder: (context, _) => !draft.dirty
        ? const SizedBox.shrink()
        : Padding(
            key: const Key('items-dirty'),
            padding: padding,
            child: NightPanel(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Perubahan item belum disimpan', style: AppFonts.sans(color: NightPanel.text)),
                  ),
                  if (onOpen != null) LinkAction('Lihat', night: true, onTap: onOpen!),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    key: const Key('items-cancel'),
                    style: nightButtonStyle(context),
                    onPressed: draft.saving ? null : () => draft.reset(p),
                    child: const Text('Batal'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const Key('items-save'),
                    onPressed: draft.saving ? null : () => _save(context, ref),
                    icon: const Icon(HeroiconsOutline.check),
                    label: Text(draft.saving ? 'Menyimpan' : 'Simpan item'),
                  ),
                ],
              ),
            ),
          ),
  );
}

// ===========================================================================
// Revenue dan upah

class ProjectRevenueTab extends ConsumerWidget {
  const ProjectRevenueTab({super.key, required this.p, required this.canEdit});

  final ProjectDetail p;
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final f = p.finance;

    Widget total(String label, String? note, int value, {Tone? tone, required Key key}) => Container(
      key: key,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: tone?.bg ?? t.surfaceMuted,
        borderRadius: BorderRadius.circular(t.radiusControl),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppFonts.sans(weight: FontWeight.w600, color: t.text),
                ),
                if (note != null) Text(note, style: AppFonts.sans(size: 13, color: tone?.fg ?? t.textMuted)),
              ],
            ),
          ),
          Text(
            formatIDR(value),
            style: AppFonts.sans(size: 22, weight: FontWeight.w600, color: tone?.fg ?? t.text),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          title: 'Pendapatan proyek',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListLine(
                title: 'Pendapatan barang',
                subtitle: f.lotSale > 0 ? 'Termasuk perlengkapan pasang ${formatIDR(f.lotSale)}' : 'Harga jual barang',
                value: formatIDR(f.goodsSale),
              ),
              ListLine(title: 'Pendapatan jasa', subtitle: 'Harga jual pemasangan', value: formatIDR(f.serviceSale)),
              ListLine(
                title: 'Diskon',
                subtitle: 'Dari penjualan atau invoice',
                value: f.discountAmount > 0 ? '- ${formatIDR(f.discountAmount)}' : formatIDR(0),
                last: true,
              ),
              total('Total pendapatan', null, f.revenue, key: const Key('rev-total')),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Panel(
          title: 'Biaya dan laba',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListLine(
                title: 'Modal barang',
                subtitle: f.materialCost > 0
                    ? 'Harga pokok item, termasuk perlengkapan ${formatIDR(f.materialCost)}'
                    : 'Harga pokok item',
                value: formatIDR(f.goodsCost),
              ),
              ListLine(
                key: const Key('rev-wages'),
                title: 'Upah teknisi',
                subtitle: p.wages.isEmpty
                    ? 'Belum diatur'
                    : p.wages.map((w) => '${w.name} ${formatIDR(w.amount)}').join(', '),
                trailing: canEdit
                    ? OutlinedButton(
                        key: const Key('wages-edit'),
                        onPressed: () => _editWages(context, ref, p),
                        child: const Text('Atur upah'),
                      )
                    : null,
                value: formatIDR(f.wageTotal),
                last: f.expenseTotal == 0,
              ),
              if (f.expenseTotal > 0)
                ListLine(
                  title: 'Pengeluaran proyek',
                  subtitle: p.expenses.map((e) => plainText(e.description)).take(3).join(', '),
                  value: formatIDR(f.expenseTotal),
                  last: true,
                ),
              total(
                'Laba proyek',
                f.marginPercent == null ? null : 'Margin ${formatPercent(f.marginPercent)}',
                f.profit,
                tone: f.profit >= 0 ? Tone.green : Tone.red,
                key: const Key('rev-profit'),
              ),
              if (f.netService > 0) ...[
                const SizedBox(height: 12),
                Text(
                  'Sisa jasa yang bisa dibagi untuk upah ${formatIDR(f.netService)}, setelah perlengkapan terpakai.',
                  style: AppFonts.sans(size: 13, color: t.textMuted),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
