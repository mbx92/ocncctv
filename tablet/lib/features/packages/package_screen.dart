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
import '../rab/rab_share.dart';
import 'package_data.dart';

/// Paket: kumpulan item siap pakai (katalog, stok, jasa) yang bisa dibagikan ke pelanggan.
/// Daftar di kiri, editor di kanan (potret: bergantian).
class PackagesScreen extends ConsumerWidget {
  const PackagesScreen({super.key, this.selectedId});

  final int? selectedId;

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final input = await showDialog<({String name, String description})>(
      context: context,
      builder: (_) => const _NewPackageDialog(),
    );
    if (input == null || !context.mounted) return;
    try {
      final id = await ref.read(packageRepositoryProvider).create(name: input.name, description: input.description);
      ref.invalidate(packageListProvider);
      if (context.mounted) context.go('/packages/$id');
    } catch (e) {
      if (context.mounted) showMessage(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final list = _PackageList(selectedId: selectedId);
    final detail = selectedId == null
        ? null
        : _PackageEditor(key: ValueKey('package-editor-$selectedId'), id: selectedId!, showBack: !wide);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Paket',
          subtitle: 'Paket siap jual: barang, stok gudang & jasa',
          actions: [
            FilledButton.icon(
              key: const Key('package-add'),
              onPressed: () => _create(context, ref),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Paket baru'),
            ),
          ],
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(width: 360, child: list),
                      const SizedBox(width: 16),
                      Expanded(
                        child:
                            detail ??
                            Panel(
                              fill: true,
                              child: Center(
                                child: Text(
                                  'Pilih paket di sebelah kiri, atau buat paket baru.',
                                  style: AppFonts.sans(size: 14, color: context.tokens.textMuted),
                                ),
                              ),
                            ),
                      ),
                    ],
                  )
                : (detail ?? list),
          ),
        ),
      ],
    );
  }
}

class _PackageList extends ConsumerStatefulWidget {
  const _PackageList({required this.selectedId});

  final int? selectedId;

  @override
  ConsumerState<_PackageList> createState() => _PackageListState();
}

class _PackageListState extends ConsumerState<_PackageList> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final async = ref.watch(packageListProvider);
    return Panel(
      padding: EdgeInsets.zero,
      fill: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              key: const Key('package-search'),
              onChanged: (q) => setState(() => _query = q),
              decoration: const InputDecoration(hintText: 'Cari paket', prefixIcon: Icon(Icons.search, size: 18)),
            ),
          ),
          const Divider(),
          Expanded(
            child: switch (async) {
              AsyncValue(:final error?) when !async.hasValue => ErrorView(
                error: error,
                onRetry: () => ref.invalidate(packageListProvider),
              ),
              AsyncValue(:final value?) => () {
                final shown = value.where((p) => p.matches(_query)).toList();
                if (shown.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        value.isEmpty ? 'Belum ada paket.' : 'Tidak ada paket yang cocok.',
                        style: AppFonts.sans(size: 14, color: t.textMuted),
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  itemCount: shown.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (_, i) {
                    final p = shown[i];
                    final selected = p.id == widget.selectedId;
                    return Material(
                      color: selected ? t.primarySoft : Colors.transparent,
                      child: InkWell(
                        key: ValueKey('package-row-${p.id}'),
                        onTap: () => context.go('/packages/${p.id}'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      p.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppFonts.sans(size: 14, weight: FontWeight.w600, color: t.text),
                                    ),
                                  ),
                                  Text(
                                    formatIDR(p.totalSale),
                                    style: AppFonts.mono(size: 13, weight: FontWeight.w600, color: t.text),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                [packageNumber(p.id), '${p.lineCount} item', ?p.description].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.sans(size: 12, color: t.textMuted),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              }(),
              _ => const LoadingView(),
            },
          ),
        ],
      ),
    );
  }
}

class _PackageEditor extends ConsumerWidget {
  const _PackageEditor({super.key, required this.id, required this.showBack});

  final int id;
  final bool showBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(packageDetailProvider(id));
    return switch (async) {
      AsyncValue(:final error?) when !async.hasValue => ErrorView(
        error: error,
        onRetry: () => ref.invalidate(packageDetailProvider(id)),
      ),
      AsyncValue(:final value?) => _EditorBody(initial: value, showBack: showBack),
      _ => const LoadingView(),
    };
  }
}

class _EditorBody extends ConsumerStatefulWidget {
  const _EditorBody({required this.initial, required this.showBack});

  final PackageDetail initial;
  final bool showBack;

  @override
  ConsumerState<_EditorBody> createState() => _EditorBodyState();
}

class _EditorBodyState extends ConsumerState<_EditorBody> {
  late PackageDetail _p = widget.initial;
  late final _name = TextEditingController(text: _p.name);
  late final _desc = TextEditingController(text: _p.description);
  late final _notes = TextEditingController(text: _p.notes);
  bool _dirty = false;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _setLines(List<RabLine> lines) => setState(() {
    _p = _p.copyWith(lines: lines);
    _dirty = true;
  });

  PackageDetail get _draft => _p.copyWith(name: _name.text, description: _desc.text, notes: _notes.text);

  void _load(PackageDetail fresh) {
    _p = fresh;
    _name.text = fresh.name;
    _desc.text = fresh.description;
    _notes.text = fresh.notes;
    _dirty = false;
  }

  Future<bool> _run(Future<void> Function() f, {String? ok}) async {
    setState(() => _busy = true);
    try {
      await f();
      ref.invalidate(packageListProvider);
      if (ok != null && mounted) showMessage(context, ok);
      return true;
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      showMessage(context, 'Nama paket wajib diisi.', error: true);
      return;
    }
    await _run(() async {
      final saved = await ref.read(packageRepositoryProvider).save(_draft);
      setState(() => _load(saved));
    }, ok: 'Paket disimpan');
  }

  Future<void> _sync() async {
    await _run(() async {
      final repo = ref.read(packageRepositoryProvider);
      // Simpan dulu perubahan yang belum terkirim, lalu harga diperbarui di server (sama seperti web).
      if (_dirty) await repo.save(_draft);
      final synced = await repo.syncPrices(_p.id);
      setState(() => _load(synced));
    }, ok: 'Harga diperbarui dari katalog & stok');
  }

  Future<void> _share() async {
    await _run(() async {
      final link = await ref.read(packageRepositoryProvider).share(_p.id);
      if (!mounted) return;
      await showShareDialog(context, ref, link: link, customer: 'Bapak/Ibu', title: _p.name, kind: ShareKind.package);
    });
  }

  Future<void> _delete() async {
    final yes = await confirmDialog(
      context,
      title: 'Hapus paket',
      message: 'Hapus "${_p.name}"? Tautan yang sudah dibagikan tidak bisa dibuka lagi.',
      confirmText: 'Hapus',
      danger: true,
    );
    if (!yes || !mounted) return;
    final ok = await _run(() => ref.read(packageRepositoryProvider).delete(_p.id), ok: 'Paket dihapus');
    if (ok && mounted) context.go('/packages');
  }

  Future<void> _editLine(int i) async {
    final res = await showLineDialog(context, line: _p.lines[i]);
    if (res == null) return;
    final next = [..._p.lines];
    if (res.delete) {
      next.removeAt(i);
    } else {
      next[i] = res.line!;
    }
    _setLines(next);
  }

  Future<void> _addItems() async {
    var draft = _p.lines;
    final result = await showDialog<List<RabLine>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setLocal) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: 560,
            height: 680,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('Tambah item ke paket', style: Theme.of(dialogContext).textTheme.titleMedium),
                      ),
                      FilledButton(
                        key: const Key('package-items-done'),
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
    if (result != null && !identical(result, _p.lines)) _setLines(result);
  }

  void _step(int i, int dir) {
    final l = _p.lines[i];
    final q = l.quantity + dir * (l.step < 1 ? 1 : l.step);
    final next = [..._p.lines];
    if (q <= 0) {
      next.removeAt(i);
    } else {
      next[i] = l.copyWith(quantity: q);
    }
    _setLines(next);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final totals = PackageTotals.of(_p.lines);
    final info = Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (widget.showBack)
                IconButton(
                  tooltip: 'Daftar paket',
                  onPressed: () => context.go('/packages'),
                  icon: const Icon(Icons.chevron_left),
                ),
              Text(packageNumber(_p.id), style: AppFonts.mono(size: 13, color: t.textMuted)),
              const SizedBox(width: 10),
              Expanded(
                child: _dirty
                    ? const Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: StatusBadge('Belum disimpan', tone: Tone.amber),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              IconButton(
                key: const Key('package-delete'),
                tooltip: 'Hapus paket',
                onPressed: _busy ? null : _delete,
                icon: Icon(Icons.delete_outline, color: t.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('package-name'),
            controller: _name,
            onChanged: (_) => setState(() => _dirty = true),
            style: AppFonts.sans(size: 16, weight: FontWeight.w600, color: t.text),
            decoration: const InputDecoration(labelText: 'Nama paket'),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('package-desc'),
            controller: _desc,
            onChanged: (_) => setState(() => _dirty = true),
            decoration: const InputDecoration(labelText: 'Deskripsi singkat', hintText: 'mis. 4 kamera 2MP + NVR'),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('package-notes'),
            controller: _notes,
            onChanged: (_) => setState(() => _dirty = true),
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Catatan untuk pelanggan'),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const Key('package-save'),
                onPressed: _busy || !_dirty ? null : _save,
                icon: const Icon(Icons.check, size: 18),
                label: const Text('Simpan'),
              ),
              OutlinedButton.icon(
                key: const Key('package-sync'),
                onPressed: _busy || _p.lines.isEmpty ? null : _sync,
                icon: const Icon(Icons.sync, size: 18),
                label: const Text('Sync harga'),
              ),
              OutlinedButton.icon(
                key: const Key('package-share'),
                onPressed: _busy || _dirty ? null : _share,
                icon: const Icon(Icons.share_outlined, size: 18),
                label: const Text('Bagikan'),
              ),
            ],
          ),
          if (_dirty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Simpan dulu sebelum membagikan.', style: AppFonts.sans(size: 12, color: t.textMuted)),
            ),
        ],
      ),
    );

    final lines = Panel(
      title: 'Isi paket (${_p.lines.length})',
      trailing: TextButton.icon(
        key: const Key('package-add-items'),
        onPressed: _addItems,
        icon: const Icon(Icons.add, size: 18),
        label: const Text('Tambah item'),
      ),
      padding: EdgeInsets.zero,
      child: _p.lines.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(28),
              child: Center(
                child: Text(
                  'Belum ada item. Tambah dari katalog supplier, stok gudang, atau jasa.',
                  textAlign: TextAlign.center,
                  style: AppFonts.sans(size: 14, color: t.textMuted),
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, l) in _p.lines.indexed) ...[
                  if (i > 0) const Divider(),
                  InkWell(
                    key: ValueKey('package-line-$i'),
                    onTap: () => _editLine(i),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                      child: Row(
                        children: [
                          Icon(l.lineType.icon, size: 20, color: l.lineType.tone.fg),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.sans(size: 14, weight: FontWeight.w500, color: t.text),
                                ),
                                Text(
                                  [
                                    l.lineType.label,
                                    if (l.code.isNotEmpty) l.code,
                                    '${formatIDR(l.salePrice)}/${l.unit}',
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.sans(size: 12, color: t.textMuted),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            key: Key('package-minus-$i'),
                            onPressed: () => _step(i, -1),
                            icon: const Icon(Icons.remove_circle_outline, size: 22),
                          ),
                          SizedBox(
                            width: 64,
                            child: Text(
                              '${formatNumber(l.quantity)} ${l.unit}',
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.mono(size: 13, color: t.text),
                            ),
                          ),
                          IconButton(
                            key: Key('package-plus-$i'),
                            onPressed: () => _step(i, 1),
                            icon: const Icon(Icons.add_circle_outline, size: 22),
                          ),
                          SizedBox(
                            width: 120,
                            child: Text(
                              formatIDR(l.amount),
                              textAlign: TextAlign.right,
                              style: AppFonts.mono(size: 14, weight: FontWeight.w600, color: t.text),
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

    final summary = Container(
      key: const Key('package-summary'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: BoxDecoration(color: t.navBg, borderRadius: BorderRadius.circular(t.radiusPanel)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.label('Harga paket'),
                  style: AppFonts.sans(size: 11, weight: FontWeight.w600, color: onDarkFaint),
                ),
                const SizedBox(height: 4),
                Text(
                  formatIDR(totals.sale),
                  key: const Key('package-total'),
                  style: AppFonts.mono(size: 26, weight: FontWeight.w700, color: Palette.white),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('Modal ${formatIDR(totals.cost)}', style: AppFonts.mono(size: 13, color: onDarkMuted)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: totals.margin < 0 ? marginChipBgNeg : marginChipBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Margin ${formatIDR(totals.margin)} · ${formatPercent(totals.marginPercent)}',
                  style: AppFonts.mono(
                    size: 12,
                    weight: FontWeight.w600,
                    color: totals.margin < 0 ? marginChipFgNeg : marginChipFg,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= 760) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 300, child: SingleChildScrollView(child: info)),
              const SizedBox(width: 16),
              Expanded(child: ListView(children: [summary, const SizedBox(height: 16), lines])),
            ],
          );
        }
        return ListView(children: [info, const SizedBox(height: 16), summary, const SizedBox(height: 16), lines]);
      },
    );
  }
}

class _NewPackageDialog extends StatefulWidget {
  const _NewPackageDialog();

  @override
  State<_NewPackageDialog> createState() => _NewPackageDialogState();
}

class _NewPackageDialogState extends State<_NewPackageDialog> {
  final _name = TextEditingController();
  final _desc = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Paket baru'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('new-package-name'),
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nama paket', hintText: 'mis. Paket Rumah 4 Kamera'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _desc,
              decoration: const InputDecoration(labelText: 'Deskripsi singkat (opsional)'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: AppFonts.sans(size: 13, color: Palette.red700)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          key: const Key('new-package-save'),
          onPressed: () {
            if (_name.text.trim().isEmpty) {
              setState(() => _error = 'Nama paket wajib diisi.');
              return;
            }
            Navigator.pop(context, (name: _name.text, description: _desc.text));
          },
          child: const Text('Buat paket'),
        ),
      ],
    );
  }
}
