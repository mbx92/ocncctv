import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart';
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
    final id = selectedId ?? (wide ? ref.watch(packageListProvider).value?.firstOrNull?.id : null);
    final list = _PackageList(selectedId: id);
    final detail = id == null ? null : _PackageEditor(key: ValueKey('package-editor-$id'), id: id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Paket',
          subtitle: 'Barang, stok gudang, dan jasa siap jual',
          back: !wide && detail != null ? 'Semua paket' : null,
          onBack: () => context.go('/packages'),
          actions: [
            FilledButton.icon(
              key: const Key('package-add'),
              onPressed: () => _create(context, ref),
              icon: const Icon(HeroiconsOutline.plus),
              label: const Text('Buat paket'),
            ),
          ],
        ),
        Expanded(
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(width: 32),
                    SizedBox(width: 340, child: list),
                    Expanded(
                      child:
                          detail ??
                          const EmptyState(
                            icon: HeroiconsOutline.archiveBox,
                            title: 'Belum ada paket dipilih',
                            text: 'Pilih paket di sebelah kiri, atau buat paket baru.',
                          ),
                    ),
                  ],
                )
              : detail ?? Padding(padding: const EdgeInsets.symmetric(horizontal: 32), child: list),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchBox(
          fieldKey: const Key('package-search'),
          width: null,
          hint: 'Cari paket',
          onChanged: (q) => setState(() => _query = q),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: switch (async) {
            AsyncValue(:final error?) when !async.hasValue => ErrorView(
              error: error,
              onRetry: () => ref.invalidate(packageListProvider),
            ),
            AsyncValue(:final value?) => () {
              final shown = value.where((p) => p.matches(_query)).toList();
              if (shown.isEmpty) {
                return EmptyState(
                  icon: HeroiconsOutline.archiveBox,
                  title: value.isEmpty ? 'Belum ada paket' : 'Tidak ada paket yang cocok',
                );
              }
              return SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 24),
                child: Panel(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      for (final p in shown)
                        SelectableTile(
                          key: ValueKey('package-row-${p.id}'),
                          selected: p.id == widget.selectedId,
                          onTap: () => context.go('/packages/${p.id}'),
                          child: Row(
                            children: [
                              Expanded(
                                child: CellTitle(p.name, subtitle: ['${p.lineCount} item', ?p.description].join(', ')),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                formatIDR(p.totalSale),
                                style: AppFonts.sans(weight: FontWeight.w500, color: t.text),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }(),
            _ => const LoadingView(),
          },
        ),
      ],
    );
  }
}

class _PackageEditor extends ConsumerWidget {
  const _PackageEditor({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(packageDetailProvider(id));
    return switch (async) {
      AsyncValue(:final error?) when !async.hasValue => ErrorView(
        error: error,
        onRetry: () => ref.invalidate(packageDetailProvider(id)),
      ),
      AsyncValue(:final value?) => _EditorBody(initial: value),
      _ => const LoadingView(),
    };
  }
}

class _EditorBody extends ConsumerStatefulWidget {
  const _EditorBody({required this.initial});

  final PackageDetail initial;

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
    }, ok: 'Harga diperbarui dari katalog dan stok');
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
    final result = await pickItems(context, title: 'Tambah item ke paket', lines: _p.lines);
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
      title: 'Data paket',
      trailing: LinkAction(
        'Hapus paket',
        key: const Key('package-delete'),
        danger: true,
        onTap: _busy ? null : _delete,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Labeled(
            'Nama paket',
            TextField(
              key: const Key('package-name'),
              controller: _name,
              onChanged: (_) => setState(() => _dirty = true),
            ),
          ),
          const SizedBox(height: 16),
          Labeled(
            'Deskripsi singkat',
            TextField(
              key: const Key('package-desc'),
              controller: _desc,
              onChanged: (_) => setState(() => _dirty = true),
              decoration: const InputDecoration(hintText: '4 kamera 2MP dan NVR'),
            ),
          ),
          const SizedBox(height: 16),
          Labeled(
            'Catatan untuk pelanggan',
            TextField(
              key: const Key('package-notes'),
              controller: _notes,
              onChanged: (_) => setState(() => _dirty = true),
              minLines: 2,
              maxLines: 4,
            ),
          ),
        ],
      ),
    );

    final lines = Panel(
      title: 'Isi paket',
      badge: Text('${_p.lines.length} item', style: AppFonts.sans(color: t.textMuted)),
      trailing: LinkAction('Tambah item', key: const Key('package-add-items'), onTap: _addItems),
      child: _p.lines.isEmpty
          ? Text(
              'Belum ada item. Tambah dari katalog supplier, stok gudang, atau jasa.',
              style: AppFonts.sans(color: t.textMuted),
            )
          : Column(
              children: [
                for (final (i, l) in _p.lines.indexed)
                  ListLine(
                    key: ValueKey('package-line-$i'),
                    title: l.name,
                    subtitle: [if (l.code.isNotEmpty) l.code, '${formatIDR(l.salePrice)}/${l.unit}'].join(', '),
                    onTap: () => _editLine(i),
                    last: i == _p.lines.length - 1,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        QtyStepper(
                          minusKey: Key('package-minus-$i'),
                          plusKey: Key('package-plus-$i'),
                          onMinus: () => _step(i, -1),
                          onPlus: () => _step(i, 1),
                          child: Text(
                            '${formatNumber(l.quantity)} ${l.unit}',
                            maxLines: 1,
                            style: AppFonts.sans(weight: FontWeight.w600, color: t.text),
                          ),
                        ),
                        SizedBox(width: 124, child: CellMoney(formatIDR(l.amount))),
                      ],
                    ),
                  ),
              ],
            ),
    );

    final night = nightButtonStyle(context);
    final summary = NightPanel(
      key: const Key('package-summary'),
      title: _p.name,
      trailing: _dirty
          ? const StatusBadge('Belum disimpan', tone: Tone.amber)
          : Text(packageNumber(_p.id), style: AppFonts.sans(color: NightPanel.muted)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SumRow('Modal', formatIDR(totals.cost), night: true),
          SumRow(
            'Laba, margin ${formatPercent(totals.marginPercent)}',
            formatIDR(totals.margin),
            night: true,
            color: totals.margin < 0 ? Palette.red300 : null,
          ),
          SumRow('Harga jual', formatIDR(totals.sale), night: true, strong: true, valueKey: const Key('package-total')),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (_dirty)
                FilledButton(
                  key: const Key('package-save'),
                  onPressed: _busy ? null : _save,
                  child: const Text('Simpan paket'),
                ),
              OutlinedButton.icon(
                key: const Key('package-share'),
                style: night,
                onPressed: _busy || _dirty ? null : _share,
                icon: const Icon(HeroiconsOutline.share),
                label: const Text('Bagikan'),
              ),
              OutlinedButton.icon(
                key: const Key('package-sync'),
                style: night,
                onPressed: _busy || _p.lines.isEmpty ? null : _sync,
                icon: const Icon(HeroiconsOutline.arrowPath),
                label: const Text('Sinkronkan harga'),
              ),
            ],
          ),
          if (_dirty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('Simpan dulu sebelum membagikan.', style: AppFonts.sans(size: 12, color: NightPanel.muted)),
            ),
        ],
      ),
    );

    final wide = MediaQuery.sizeOf(context).width >= 1000;
    return ListView(
      padding: EdgeInsets.fromLTRB(wide ? 20 : 32, 0, 32, 32),
      children: [summary, const SizedBox(height: 20), lines, const SizedBox(height: 20), info],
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
            Labeled(
              'Nama paket',
              TextField(
                key: const Key('new-package-name'),
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'Paket rumah 4 kamera'),
              ),
            ),
            const SizedBox(height: 12),
            Labeled(
              'Deskripsi singkat',
              TextField(
                controller: _desc,
                decoration: const InputDecoration(hintText: 'Boleh dikosongkan'),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: AppFonts.sans(size: 13, color: Palette.red700)),
            ],
          ],
        ),
      ),
      actions: [
        OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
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
