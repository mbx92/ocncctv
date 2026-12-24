import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart';
import '../../widgets/common.dart';
import 'rab_data.dart';
import 'rab_detail_data.dart';
import 'rab_dialogs.dart';
import 'rab_editor_controller.dart';
import 'item_picker.dart';
import 'rab_share.dart';

/// Editor RAB: isi di kiri, harga dan tambah item di kanan, tersimpan otomatis.
class RabEditorScreen extends ConsumerWidget {
  const RabEditorScreen({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(rabEditorProvider(id));
    if (async.value case final value?) return _Editor(id: id, s: value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(title: 'Isi RAB', back: 'RAB', onBack: () => context.go('/rab')),
        Expanded(
          child: async.hasError
              ? ErrorView(error: async.error!, onRetry: () => ref.invalidate(rabEditorProvider(id)))
              : const LoadingView(),
        ),
      ],
    );
  }
}

class _Editor extends ConsumerWidget {
  const _Editor({required this.id, required this.s});

  final int id;
  final RabEditorState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
            title: 'Deal, buat proyek',
            message:
                'Deal RAB "${d.title}"? Akan dibuat proyek baru. Kas dan stok belum berubah. RAB tidak bisa diubah lagi.',
            confirmText: 'Deal, buat proyek',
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
    const spinner = SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2));

    Future<void> addItems() async {
      final lines = await pickItems(context, title: 'Tambah item', lines: d.lines);
      if (lines != null && !identical(lines, d.lines)) ctl.setLines(lines);
    }

    final summary = _Summary(
      totals: d.totals,
      compact: compact,
      actions: [
        if (!d.locked)
          FilledButton(
            key: const Key('rab-deal'),
            onPressed: busy ? null : () => menu('deal'),
            child: s.busy == 'deal' ? spinner : const Text('Deal, buat proyek'),
          )
        else if (d.projectId != null)
          FilledButton(onPressed: () => context.go('/projects/${d.projectId}'), child: const Text('Buka proyek')),
        OutlinedButton(
          key: const Key('rab-present'),
          style: nightButtonStyle(context),
          onPressed: busy ? null : present,
          child: const Text('Presentasikan'),
        ),
      ],
    );
    final lines = _LinesPanel(id: id, s: s);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: d.title,
          back: 'RAB',
          onBack: back,
          subtitleWidget: _Subtitle(id: id, s: s),
          actions: [
            if (!d.locked && !compact)
              OutlinedButton(
                key: const Key('rab-edit'),
                onPressed: busy ? null : () => menu('edit'),
                child: const Text('Ubah data'),
              ),
            OutlinedButton.icon(
              key: const Key('rab-share'),
              onPressed: busy ? null : share,
              icon: s.busy == 'share' ? spinner : const Icon(HeroiconsOutline.share),
              label: const Text('Bagikan'),
            ),
            if (!d.locked) ...[
              if (compact)
                FilledButton.icon(
                  key: const Key('rab-add-items'),
                  onPressed: addItems,
                  icon: const Icon(HeroiconsOutline.plus),
                  label: const Text('Tambah item'),
                ),
              PopupMenuButton<String>(
                key: const Key('rab-menu'),
                tooltip: 'Aksi RAB',
                enabled: !busy,
                onSelected: menu,
                icon: const Icon(HeroiconsOutline.ellipsisVertical),
                itemBuilder: (_) => [
                  if (compact) const PopupMenuItem(key: Key('menu-edit'), value: 'edit', child: Text('Ubah data')),
                  if (d.status == RabStatus.draft)
                    const PopupMenuItem(key: Key('menu-sent'), value: 'sent', child: Text('Tandai dikirim')),
                  const PopupMenuItem(key: Key('menu-lost'), value: 'lost', child: Text('Tandai tidak deal')),
                ],
              ),
            ],
          ],
        ),
        Expanded(
          child: compact
              ? ListView(
                  key: const Key('rab-lines'),
                  padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
                  children: [summary, const SizedBox(height: 20), lines],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ListView(
                        key: const Key('rab-lines'),
                        padding: const EdgeInsets.fromLTRB(32, 0, 20, 32),
                        children: [lines],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 0, 32, 24),
                      child: SizedBox(
                        width: 392,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            summary,
                            if (!d.locked) ...[
                              const SizedBox(height: 20),
                              Expanded(
                                child: Panel(
                                  title: 'Tambah item',
                                  fill: true,
                                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                                  child: ItemPicker(lines: d.lines, onChanged: ctl.setLines),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Pelanggan, tanggal survei, status, dan keadaan simpan.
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
            SaveState.saved => 'Tersimpan',
            SaveState.pending || SaveState.saving => 'Menyimpan',
            SaveState.failed => 'Gagal menyimpan, coba lagi',
          };
    final row = Row(
      children: [
        Flexible(
          child: Text(
            [d.customerName, formatDate(d.date), ?d.jobType?.label].join(', '),
            key: const Key('rab-subtitle'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.sans(color: t.textMuted, height: 1.43),
          ),
        ),
        const SizedBox(width: 10),
        StatusBadge(d.status.label, tone: d.status.tone),
        if (save != null) ...[
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              save,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.sans(
                size: 12,
                weight: failed ? FontWeight.w600 : FontWeight.w400,
                color: failed ? Palette.red600 : t.textMuted,
              ),
            ),
          ),
        ],
      ],
    );
    if (!failed) return row;
    return Tooltip(
      message: s.saveError ?? '',
      child: InkWell(
        key: const Key('save-retry'),
        onTap: () => ref.read(rabEditorProvider(id).notifier).flush(),
        child: row,
      ),
    );
  }
}

class _LinesPanel extends ConsumerWidget {
  const _LinesPanel({required this.id, required this.s});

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

    Widget trailing(Widget qty, int amount) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(width: 152, child: qty),
        SizedBox(width: 116, child: CellMoney(formatIDR(amount))),
      ],
    );
    Widget plain(String s) => Text(
      s,
      textAlign: TextAlign.center,
      style: AppFonts.sans(weight: FontWeight.w600, color: t.text),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (d.locked) ...[
          NoteBox(
            key: const Key('rab-locked'),
            d.status == RabStatus.deal
                ? 'RAB ini sudah deal${d.projectName == null || d.projectName!.isEmpty ? '' : ' dan menjadi proyek "${d.projectName}"'}. Isinya tidak bisa diubah lagi.'
                : 'RAB ini ditandai tidak deal. Isinya tidak bisa diubah lagi.',
            tone: d.status == RabStatus.deal ? Tone.green : Tone.gray,
          ),
          const SizedBox(height: 20),
        ],
        Panel(
          title: 'Isi RAB',
          trailing: Text('${d.lines.length + 1} baris', style: AppFonts.sans(color: t.textMuted)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (d.lines.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    editable
                        ? 'Belum ada baris. Pilih barang katalog, stok gudang, atau jasa.'
                        : 'RAB ini tidak punya baris barang.',
                    style: AppFonts.sans(color: t.textMuted),
                  ),
                ),
              for (final (i, l) in d.lines.indexed)
                ListLine(
                  key: Key('line-$i'),
                  title: l.name.isEmpty ? 'Tanpa nama' : l.name,
                  subtitle: '${formatIDR(l.salePrice)} per ${l.unit}',
                  onTap: editable ? () => editLine(i) : null,
                  trailing: trailing(
                    editable
                        ? QtyStepper(
                            minusKey: Key('line-minus-$i'),
                            plusKey: Key('line-plus-$i'),
                            removes: l.quantity <= lineStep(l),
                            onMinus: () => ctl.setQty(i, l.quantity - lineStep(l)),
                            onPlus: () => ctl.setQty(i, l.quantity + lineStep(l)),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: plain('${formatNumber(l.quantity)} ${l.unit}'),
                            ),
                          )
                        : plain('${formatNumber(l.quantity)} ${l.unit}'),
                    l.amount,
                  ),
                ),
              ListLine(
                key: const Key('line-lot'),
                title: lotName,
                subtitle: 'Klem, konektor, dan bahan habis pakai',
                last: true,
                onTap: editable ? editLot : null,
                trailing: trailing(plain('1 lot'), d.lotSale),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.totals, required this.compact, required this.actions});

  final RabTotals totals;
  final bool compact;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final negative = totals.margin < 0;
    final red = negative ? Palette.red300 : null;
    final price = [
      Text('Harga ke pelanggan', style: AppFonts.sans(color: NightPanel.muted)),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          formatIDR(totals.sale),
          key: const Key('rab-total'),
          style: AppFonts.sans(size: 28, weight: FontWeight.w600, color: Palette.white),
        ),
      ),
    ];
    final rows = [
      SumRow('Modal', formatIDR(totals.cost), night: true),
      SumRow(
        'Laba, margin ${formatPercent(totals.marginPercent)}',
        formatIDR(totals.margin),
        night: true,
        color: red,
        valueKey: const Key('rab-margin'),
      ),
    ];
    if (compact) {
      final share = totals.sale <= 0 ? 0.0 : (totals.margin / totals.sale).clamp(0.0, 1.0);
      return NightPanel(
        key: const Key('rab-summary'),
        child: Row(
          children: [
            RingGauge(
              outer: 1 - share,
              inner: share,
              value: formatPercent(totals.marginPercent, digits: 0),
              caption: 'margin',
            ),
            const SizedBox(width: 28),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...price,
                  const SizedBox(height: 6),
                  ...rows,
                  const SizedBox(height: 14),
                  Wrap(spacing: 8, runSpacing: 8, children: actions),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return NightPanel(
      key: const Key('rab-summary'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...price,
          const SizedBox(height: 6),
          ...rows,
          const SizedBox(height: 14),
          Row(
            children: [
              for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: a)],
            ],
          ),
        ],
      ),
    );
  }
}
