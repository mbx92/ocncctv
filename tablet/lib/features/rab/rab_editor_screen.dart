import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import 'rab_data.dart';
import 'rab_detail_data.dart';
import 'rab_dialogs.dart';
import 'rab_editor_controller.dart';
import 'item_picker.dart';
import 'rab_share.dart';

/// T1 · RAB editor (survei): katalog di kiri, isi RAB + total di kanan, tersimpan otomatis.
class RabEditorScreen extends ConsumerWidget {
  const RabEditorScreen({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(rabEditorProvider(id));
    return switch (async) {
      AsyncValue(:final value?) => _Editor(id: id, s: value),
      AsyncValue(:final error?) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PageHeader(title: 'RAB'),
          Expanded(
            child: ErrorView(error: error, onRetry: () => ref.invalidate(rabEditorProvider(id))),
          ),
        ],
      ),
      _ => const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(title: 'RAB'),
          Expanded(child: LoadingView()),
        ],
      ),
    };
  }
}

class _Editor extends ConsumerStatefulWidget {
  const _Editor({required this.id, required this.s});

  final int id;
  final RabEditorState s;

  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  /// Layar sempit (potret): 0 = isi RAB, 1 = tambah item.
  int _pane = 0;

  @override
  Widget build(BuildContext context) {
    final d = widget.s.detail;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(id: widget.id, s: widget.s),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              final lines = _LinesPane(id: widget.id, s: widget.s);
              if (d.locked) return lines;
              if (c.maxWidth >= 1000) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 480,
                      child: ItemPicker(
                        lines: d.lines,
                        onChanged: ref.read(rabEditorProvider(widget.id).notifier).setLines,
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(child: lines),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Material(
                    color: context.tokens.surface,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Row(
                        children: [
                          PillChip(
                            key: const Key('pane-lines'),
                            label: 'Isi RAB',
                            count: d.lines.length,
                            selected: _pane == 0,
                            onTap: () => setState(() => _pane = 0),
                          ),
                          const SizedBox(width: 8),
                          PillChip(
                            key: const Key('pane-picker'),
                            label: 'Tambah item',
                            icon: Icons.add,
                            selected: _pane == 1,
                            onTap: () => setState(() => _pane = 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(),
                  Expanded(
                    child: _pane == 0
                        ? lines
                        : ItemPicker(
                            lines: d.lines,
                            onChanged: ref.read(rabEditorProvider(widget.id).notifier).setLines,
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Header

class _Header extends ConsumerWidget {
  const _Header({required this.id, required this.s});

  final int id;
  final RabEditorState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final d = s.detail;
    final ctl = ref.read(rabEditorProvider(id).notifier);

    Future<void> back() async {
      if (!await ctl.flush() && context.mounted) {
        final leave = await confirmDialog(
          context,
          title: 'Perubahan belum tersimpan',
          message:
              '${ref.read(rabEditorProvider(id)).value?.saveError ?? 'Server tidak bisa dihubungi.'}\n\nTetap keluar? Perubahan terakhir bisa hilang.',
          confirmText: 'Tetap keluar',
          danger: true,
        );
        if (!leave) return;
      }
      if (context.mounted) context.go('/rab');
    }

    Future<void> share() async {
      try {
        final link = await ctl.share();
        if (context.mounted) await showShareDialog(context, ref, link: link, customer: d.customerName, title: d.title);
      } catch (e) {
        if (context.mounted) showMessage(context, e is StateError ? e.message : errorText(e), error: true);
      }
    }

    Future<void> present() async {
      await ctl.flush();
      if (context.mounted) unawaited(context.push('/rab/$id/present'));
    }

    Future<void> menu(String action) async {
      String? err;
      switch (action) {
        case 'edit':
          final input = await showRabHeaderDialog(context, initial: d);
          if (input == null) return;
          final ok = await ctl.updateHeader(
            date: input.date,
            customerName: input.customerName,
            title: input.title,
            jobType: input.jobType,
            notes: input.notes,
          );
          if (!ok && context.mounted) {
            showMessage(context, ref.read(rabEditorProvider(id)).value?.saveError ?? 'Gagal menyimpan', error: true);
          }
          return;
        case 'sent':
          err = await ctl.markSent();
          if (err == null && context.mounted) showMessage(context, 'RAB ditandai dikirim');
        case 'deal':
          if (!await confirmDialog(
            context,
            title: 'Deal jadi proyek',
            message:
                'Deal RAB "${d.title}"? Akan dibuat proyek baru. Kas dan stok belum berubah. RAB tidak bisa diubah lagi.',
            confirmText: 'Ya, Deal',
          )) {
            return;
          }
          err = await ctl.markDeal();
          if (err == null && context.mounted) showMessage(context, 'Proyek dibuat dari RAB');
        case 'lost':
          if (!context.mounted ||
              !await confirmDialog(
                context,
                title: 'Tidak deal',
                message: 'Tandai RAB "${d.title}" sebagai Tidak deal? RAB tidak bisa diubah lagi.',
                confirmText: 'Ya, tandai',
                danger: true,
              )) {
            return;
          }
          err = await ctl.markLost();
          if (err == null && context.mounted) showMessage(context, 'RAB ditandai Tidak deal');
      }
      if (err != null && context.mounted) showMessage(context, err, error: true);
    }

    final busy = s.busy != null;
    final compact = MediaQuery.sizeOf(context).width < 1000;
    final shareIcon = s.busy == 'share'
        ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
        : const Icon(Icons.share_outlined, size: 18);
    return Material(
      color: t.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 88,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('rab-back'),
                    tooltip: 'Kembali ke daftar RAB',
                    onPressed: back,
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'RAB · ${d.customerName} — ${d.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.sans(size: 20, weight: FontWeight.w600, color: t.textTitle),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            StatusBadge(d.status.label, tone: d.status.tone),
                            const SizedBox(width: 8),
                            Flexible(
                              child: _Subtitle(id: id, s: s),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (compact)
                    IconButton.outlined(
                      key: const Key('rab-share'),
                      tooltip: 'Bagikan',
                      onPressed: busy ? null : share,
                      icon: shareIcon,
                      style: IconButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        side: BorderSide(color: t.borderInput),
                      ),
                    )
                  else
                    OutlinedButton.icon(
                      key: const Key('rab-share'),
                      onPressed: busy ? null : share,
                      icon: shareIcon,
                      label: const Text('Bagikan'),
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                    ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const Key('rab-present'),
                    onPressed: busy ? null : present,
                    icon: const Icon(Icons.play_arrow_outlined, size: 20),
                    label: const Text('Presentasikan'),
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                  ),
                  if (!d.locked) ...[
                    const SizedBox(width: 4),
                    PopupMenuButton<String>(
                      key: const Key('rab-menu'),
                      tooltip: 'Aksi RAB',
                      enabled: !busy,
                      onSelected: menu,
                      icon: busy && s.busy != 'share'
                          ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.more_vert),
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          key: Key('menu-edit'),
                          value: 'edit',
                          child: ListTile(
                            leading: Icon(Icons.edit_outlined),
                            title: Text('Ubah data RAB'),
                            dense: true,
                          ),
                        ),
                        const PopupMenuDivider(),
                        if (d.status == RabStatus.draft)
                          const PopupMenuItem(
                            key: Key('menu-sent'),
                            value: 'sent',
                            child: ListTile(
                              leading: Icon(Icons.send_outlined),
                              title: Text('Tandai dikirim'),
                              dense: true,
                            ),
                          ),
                        const PopupMenuItem(
                          key: Key('menu-deal'),
                          value: 'deal',
                          child: ListTile(
                            leading: Icon(Icons.handshake_outlined),
                            title: Text('Deal → jadi proyek'),
                            dense: true,
                          ),
                        ),
                        const PopupMenuItem(
                          key: Key('menu-lost'),
                          value: 'lost',
                          child: ListTile(leading: Icon(Icons.block_outlined), title: Text('Tidak deal'), dense: true),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const Divider(),
        ],
      ),
    );
  }
}

/// "Pasang baru · Survei 24 Nov · disimpan otomatis" — satu baris yang terpotong di ujung.
/// Saat gagal menyimpan, baris ini bisa diketuk untuk mencoba lagi.
class _Subtitle extends ConsumerWidget {
  const _Subtitle({required this.id, required this.s});

  final int id;
  final RabEditorState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final d = s.detail;
    final failed = s.save == SaveState.failed;
    final save = d.locked
        ? null
        : switch (s.save) {
            SaveState.saved => 'disimpan otomatis',
            SaveState.pending || SaveState.saving => 'menyimpan…',
            SaveState.failed => 'gagal menyimpan · ketuk untuk coba lagi',
          };
    final text = Text.rich(
      TextSpan(
        children: [
          TextSpan(text: [if (d.jobType != null) d.jobType!.label, 'Survei ${formatDayMonth(d.date)}'].join(' · ')),
          if (save != null)
            TextSpan(
              text: ' · $save',
              style: failed ? AppFonts.sans(size: 13, weight: FontWeight.w600, color: Palette.red600) : null,
            ),
        ],
      ),
      key: const Key('rab-subtitle'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppFonts.sans(size: 13, color: t.textMuted),
    );
    if (!failed) return text;
    return Tooltip(
      message: s.saveError ?? '',
      child: InkWell(
        key: const Key('save-retry'),
        onTap: () => ref.read(rabEditorProvider(id).notifier).flush(),
        child: text,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Kanan: isi RAB + ringkasan.

class _LinesPane extends ConsumerWidget {
  const _LinesPane({required this.id, required this.s});

  final int id;
  final RabEditorState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final d = s.detail;
    final ctl = ref.read(rabEditorProvider(id).notifier);
    final editable = !d.locked;

    Future<void> editLine(int i) async {
      final r = await showLineDialog(context, line: d.lines[i]);
      if (r == null) return;
      if (r.delete) {
        ctl.removeLine(i);
      } else {
        ctl.replaceLine(i, r.line!);
      }
    }

    Future<void> editLot() async {
      final v = await showLotDialog(context, d.lotSale);
      if (v != null) ctl.setLot(v);
    }

    return ColoredBox(
      color: t.bg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (d.locked) ...[_LockedBanner(d: d), const SizedBox(height: 16)],
            Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 10),
              child: SmallLabel('Isi RAB · ${d.lines.length} baris'),
            ),
            Expanded(
              child: ListView(
                key: const Key('rab-lines'),
                children: [
                  if (d.lines.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(28),
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        border: Border.all(color: t.borderInput),
                        borderRadius: BorderRadius.circular(t.radiusPanel),
                      ),
                      child: Text(
                        editable
                            ? 'Belum ada baris. Pilih barang katalog, stok gudang, atau jasa.'
                            : 'RAB ini tidak punya baris.',
                        textAlign: TextAlign.center,
                        style: AppFonts.sans(size: 14, color: t.textMuted),
                      ),
                    ),
                  for (final (i, l) in d.lines.indexed)
                    _LineCard(
                      key: Key('line-$i'),
                      title: l.name.isEmpty ? '(tanpa nama)' : l.name,
                      type: l.lineType.label,
                      tone: l.lineType.tone,
                      detail: '${formatNumber(l.quantity)} ${l.unit} × ${formatIDR(l.salePrice)}',
                      amount: l.amount,
                      onTap: editable ? () => editLine(i) : null,
                      onDelete: editable ? () => ctl.removeLine(i) : null,
                      deleteKey: Key('line-del-$i'),
                    ),
                  _LineCard(
                    key: const Key('line-lot'),
                    title: lotName,
                    type: 'Lot',
                    tone: Tone.gray,
                    detail: '1 Lot × ${formatIDR(d.lotSale)}',
                    amount: d.lotSale,
                    onTap: editable ? editLot : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _Summary(totals: d.totals),
          ],
        ),
      ),
    );
  }
}

class _LockedBanner extends StatelessWidget {
  const _LockedBanner({required this.d});

  final RabDetail d;

  @override
  Widget build(BuildContext context) {
    final deal = d.status == RabStatus.deal;
    final tone = deal ? Tone.green : Tone.gray;
    return Container(
      key: const Key('rab-locked'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(context.tokens.radiusPanel)),
      child: Row(
        children: [
          Icon(deal ? Icons.check_circle_outline : Icons.lock_outline, color: tone.fg, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              deal
                  ? 'RAB ini sudah Deal${d.projectName == null || d.projectName!.isEmpty ? '' : ' dan menjadi proyek "${d.projectName}"'}. Isinya tidak bisa diubah lagi.'
                  : 'RAB ini ditandai Tidak deal. Isinya tidak bisa diubah lagi.',
              style: AppFonts.sans(size: 14, weight: FontWeight.w500, color: tone.fg),
            ),
          ),
          if (deal && d.projectId != null)
            TextButton(onPressed: () => context.go('/projects/${d.projectId}'), child: const Text('Buka proyek')),
        ],
      ),
    );
  }
}

class _LineCard extends StatelessWidget {
  const _LineCard({
    super.key,
    required this.title,
    required this.type,
    required this.tone,
    required this.detail,
    required this.amount,
    this.onTap,
    this.onDelete,
    this.deleteKey,
  });

  final String title;
  final String type;
  final Tone tone;
  final String detail;
  final int amount;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;
  final Key? deleteKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: t.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(t.radiusPanel),
          side: BorderSide(color: t.border),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(t.radiusPanel),
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 10, onDelete == null ? 16 : 4, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.sans(size: 15, weight: FontWeight.w600, color: t.text),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          StatusBadge(type, tone: tone),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              detail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.mono(size: 12, color: t.textMuted),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  formatIDR(amount),
                  style: AppFonts.mono(size: 16, weight: FontWeight.w700, color: t.text),
                ),
                if (onDelete != null)
                  IconButton(
                    key: deleteKey,
                    tooltip: 'Hapus baris',
                    onPressed: onDelete,
                    icon: Icon(Icons.delete_outline, size: 20, color: t.textMuted),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.totals});

  final RabTotals totals;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final negative = totals.margin < 0;
    Widget row(String k, int v) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(k, style: AppFonts.sans(size: 13, color: onDarkMuted)),
          ),
          Text(formatIDR(v), style: AppFonts.mono(size: 13, color: Palette.white)),
        ],
      ),
    );
    return Container(
      key: const Key('rab-summary'),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(color: t.navBg, borderRadius: BorderRadius.circular(t.radiusPanel)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row('Barang & jasa', totals.goods),
          row(lotName, totals.lot),
          row('Modal', totals.cost),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(color: Color(0x26FFFFFF)),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.label('Total penawaran'),
                      style: AppFonts.sans(
                        size: 11,
                        weight: FontWeight.w600,
                        color: onDarkFaint,
                        letterSpacing: t.uppercaseLabels ? 0.8 : 0,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formatIDR(totals.sale),
                        key: const Key('rab-total'),
                        style: AppFonts.mono(size: 30, weight: FontWeight.w700, color: Palette.white),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: negative ? marginChipBgNeg : marginChipBg,
                  borderRadius: BorderRadius.circular(t.radiusControl),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Margin', style: AppFonts.sans(size: 11, color: negative ? marginChipFgNeg : marginChipFg)),
                    const SizedBox(height: 2),
                    Text(
                      '${formatPercent(totals.marginPercent)} · ${formatCompactIDR(totals.margin)}',
                      key: const Key('rab-margin'),
                      style: AppFonts.mono(
                        size: 14,
                        weight: FontWeight.w600,
                        color: negative ? marginChipFgNeg : marginChipFg,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
