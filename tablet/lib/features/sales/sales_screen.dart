import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../auth/auth.dart';
import '../projects/project_data.dart';
import '../rab/rab_detail_data.dart' show errorText;
import '../rab/rab_share.dart';
import 'sale_dialogs.dart';
import 'sales_data.dart';

/// Muat ulang daftar, invoice, dan proyek (status `hasSale` berubah) setelah aksi.
void refreshSales(WidgetRef ref, [int? id]) {
  ref.invalidate(saleListProvider);
  if (id != null) ref.invalidate(invoiceProvider(id));
  ref.invalidate(projectListProvider);
}

/// K8 · Penjualan: ringkasan bulan, daftar di kiri, detail di kanan (potret: bergantian).
class SalesScreen extends ConsumerWidget {
  const SalesScreen({super.key, this.selectedId});

  final int? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final month = ref.watch(saleMonthProvider);
    final list = ref.watch(saleListProvider);
    final rows = list.value ?? const <Sale>[];
    final totals = SalesTotals.of(rows);

    Future<void> create() async {
      final id = await showCreateSaleSheet(context);
      if (id == null || !context.mounted) return;
      refreshSales(ref);
      showMessage(context, 'Penjualan dicatat');
      context.go('/sales/$id');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Penjualan',
          subtitle: '${formatMonthYear(month)} · ${list.hasValue ? '${rows.length} transaksi' : 'memuat…'}',
          actions: [
            IconButton(
              key: const Key('sale-month-prev'),
              tooltip: 'Bulan sebelumnya',
              onPressed: () => ref.read(saleMonthProvider.notifier).shift(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            IconButton(
              key: const Key('sale-month-next'),
              tooltip: 'Bulan berikutnya',
              onPressed: () => ref.read(saleMonthProvider.notifier).shift(1),
              icon: const Icon(Icons.chevron_right),
            ),
            SizedBox(
              width: MediaQuery.sizeOf(context).width < 1000 ? 180 : 240,
              child: TextField(
                key: const Key('sale-search'),
                onChanged: ref.read(saleQueryProvider.notifier).set,
                decoration: const InputDecoration(
                  hintText: 'Cari pelanggan / invoice',
                  prefixIcon: Icon(Icons.search, size: 18),
                ),
              ),
            ),
            FilledButton.icon(
              key: const Key('sale-add'),
              onPressed: create,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Catat Penjualan'),
            ),
          ],
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth >= 1000;
              final pad = wide ? 24.0 : 16.0;
              final kpis = IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, (label, value, color)) in [
                      ('Revenue kotor', totals.gross, null),
                      ('Revenue bersih', totals.net, null),
                      ('Sudah dibayar', totals.received, null),
                      ('Sisa tagihan', totals.outstanding, totals.outstanding > 0 ? Palette.amber600 : null),
                    ].indexed) ...[
                      if (i > 0) const SizedBox(width: 16),
                      Expanded(
                        child: Panel(
                          key: Key('sale-kpi-$i'),
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SmallLabel(label),
                              const SizedBox(height: 6),
                              SizedBox(
                                height: 26,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    formatNumber(value),
                                    style: AppFonts.mono(size: 19, weight: FontWeight.w600, color: color ?? t.text),
                                  ),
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
              final listPanel = _ListPanel(selectedId: selectedId, list: list);
              final detail = selectedId == null
                  ? null
                  : _DetailPanel(key: GlobalObjectKey('sale-$selectedId'), id: selectedId!, showBack: !wide);
              return Padding(
                padding: EdgeInsets.fromLTRB(pad, 20, pad, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (wide || selectedId == null) ...[kpis, const SizedBox(height: 16)],
                    Expanded(
                      child: wide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(flex: 50, child: listPanel),
                                const SizedBox(width: 16),
                                Expanded(flex: 63, child: detail ?? const _NoSelection()),
                              ],
                            )
                          : detail ?? listPanel,
                    ),
                  ],
                ),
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
            Icon(Icons.receipt_long_outlined, size: 40, color: t.textMuted),
            const SizedBox(height: 10),
            Text('Pilih penjualan di sebelah kiri', style: AppFonts.sans(size: 15, color: t.textMuted)),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _ListPanel extends ConsumerWidget {
  const _ListPanel({required this.selectedId, required this.list});

  final int? selectedId;
  final AsyncValue<List<Sale>> list;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final filter = ref.watch(saleFilterProvider);
    final query = ref.watch(saleQueryProvider);
    final shown = (list.value ?? const <Sale>[]).where((s) => s.accepts(filter) && s.matches(query)).toList();

    Future<void> refresh() async {
      ref.invalidate(saleListProvider);
      try {
        await ref.read(saleListProvider.future);
      } catch (_) {}
    }

    return Panel(
      padding: EdgeInsets.zero,
      fill: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SegmentedTabs<SaleFilter>(
              values: SaleFilter.values,
              value: filter,
              label: (f) => f.label,
              onChanged: ref.read(saleFilterProvider.notifier).set,
              keyPrefix: 'sale-filter',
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
                              list.value!.isEmpty
                                  ? 'Belum ada penjualan di bulan ini.'
                                  : 'Tidak ada penjualan yang cocok.',
                              textAlign: TextAlign.center,
                              style: AppFonts.sans(size: 14, color: t.textMuted),
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        itemCount: shown.length,
                        separatorBuilder: (_, _) => const Divider(),
                        itemBuilder: (context, i) => _SaleRow(s: shown[i], selected: shown[i].id == selectedId),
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

class _SaleRow extends StatelessWidget {
  const _SaleRow({required this.s, required this.selected});

  final Sale s;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final note = s.paid
        ? (s.paidAt == null ? 'Lunas' : 'Lunas ${formatDayMonth(s.paidAt!)}')
        : 'Sisa ${formatNumber(s.remaining)}';
    return Material(
      color: selected ? Accent.c50 : t.surface,
      child: InkWell(
        key: ValueKey('sale-row-${s.id}'),
        onTap: () => context.go('/sales/${s.id}'),
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 12, 16, 12),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: selected ? t.primary : Colors.transparent, width: 3)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.sans(size: 15, weight: FontWeight.w600, color: t.text),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatNumber(s.net),
                    style: AppFonts.mono(size: 15, weight: FontWeight.w600, color: t.text),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      [formatDayMonth(s.date), ?s.invoiceNumber].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.sans(size: 13, color: t.textMuted),
                    ),
                  ),
                  Text(note, style: AppFonts.sans(size: 12, color: s.tone.fg)),
                  const SizedBox(width: 8),
                  StatusBadge(s.statusLabel, tone: s.tone),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Detail

class _DetailPanel extends ConsumerWidget {
  const _DetailPanel({super.key, required this.id, required this.showBack});

  final int id;
  final bool showBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(saleListProvider);
    final sale = (list.value ?? const <Sale>[]).where((s) => s.id == id).firstOrNull;
    final invoice = ref.watch(invoiceProvider(id));
    return Panel(
      padding: EdgeInsets.zero,
      fill: true,
      child: switch ((sale, invoice)) {
        (final s?, AsyncValue(value: final inv?)) => _Detail(s: s, inv: inv, showBack: showBack),
        (_, AsyncValue(:final error?)) => ErrorView(error: error, onRetry: () => ref.invalidate(invoiceProvider(id))),
        (null, _) when list.hasValue => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Penjualan ini tidak ada di bulan yang sedang ditampilkan.',
              textAlign: TextAlign.center,
              style: AppFonts.sans(size: 14, color: context.tokens.textMuted),
            ),
          ),
        ),
        _ => const LoadingView(),
      },
    );
  }
}

class _Detail extends ConsumerWidget {
  const _Detail({required this.s, required this.inv, required this.showBack});

  final Sale s;
  final Invoice inv;
  final bool showBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final isAdmin = ref.watch(authControllerProvider).value?.isAdmin ?? false;
    final repo = ref.read(saleRepositoryProvider);

    Future<void> act(Future<void> Function() call, String ok) async {
      try {
        await call();
        refreshSales(ref, s.id);
        if (context.mounted) showMessage(context, ok);
      } catch (e) {
        if (context.mounted) showMessage(context, errorText(e), error: true);
      }
    }

    Future<void> pay() async {
      final ok = await showPaymentSheet(context, s);
      if (ok == true && context.mounted) {
        refreshSales(ref, s.id);
        showMessage(context, 'Pembayaran disimpan');
      }
    }

    Future<void> share() async {
      try {
        final link = await repo.share(s.id);
        if (context.mounted) {
          await showShareDialog(
            context,
            ref,
            link: link,
            customer: s.customerName ?? inv.customerName,
            title: inv.invoiceNumber,
            business: inv.businessName,
            kind: ShareKind.invoice,
          );
        }
      } catch (e) {
        if (context.mounted) showMessage(context, errorText(e), error: true);
      }
    }

    Future<void> menu(String action) async {
      switch (action) {
        case 'unpaid':
          await act(() => repo.recordPayment(s.id, paid: false), 'Ditandai belum bayar');
        case 'delete':
          if (await confirmDialog(
                context,
                title: 'Hapus penjualan',
                message:
                    'Hapus catatan penjualan ${s.invoiceNumber ?? ''} untuk "${s.title}"? Invoice & tautannya ikut hilang. '
                    'Tindakan ini tidak bisa dibatalkan.',
                confirmText: 'Hapus',
                danger: true,
              ) &&
              context.mounted) {
            try {
              await repo.delete(s.id);
              refreshSales(ref);
              if (context.mounted) {
                showMessage(context, 'Penjualan dihapus');
                context.go('/sales');
              }
            } catch (e) {
              if (context.mounted) showMessage(context, errorText(e), error: true);
            }
          }
      }
    }

    Widget row(String k, String v, {bool strong = false, Color? color, bool muted = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              k,
              style: AppFonts.sans(
                size: strong ? 15 : 14,
                weight: strong ? FontWeight.w600 : FontWeight.w400,
                color: muted ? t.textMuted : t.text,
              ),
            ),
          ),
          Text(
            v,
            style: AppFonts.mono(
              size: strong ? 16 : 14,
              weight: strong ? FontWeight.w600 : FontWeight.w400,
              color: color ?? t.text,
            ),
          ),
        ],
      ),
    );

    final due = s.remaining;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(showBack ? 8 : 20, 16, 12, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showBack)
                IconButton(
                  key: const Key('sale-back'),
                  tooltip: 'Kembali ke daftar',
                  onPressed: () => context.go('/sales'),
                  icon: const Icon(Icons.arrow_back),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.title,
                      key: const Key('sale-title'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.sans(size: 19, weight: FontWeight.w600, color: t.textTitle),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        inv.invoiceNumber,
                        formatDate(s.date),
                        if (!s.paid && s.dueDate != null) 'jatuh tempo ${formatDayMonth(s.dueDate!)}',
                      ].join(' · '),
                      style: AppFonts.sans(size: 13, color: t.textMuted),
                    ),
                  ],
                ),
              ),
              StatusBadge(s.statusLabel, tone: s.tone),
              PopupMenuButton<String>(
                key: const Key('sale-menu'),
                tooltip: 'Aksi lain',
                onSelected: menu,
                itemBuilder: (_) => [
                  if (s.paid)
                    const PopupMenuItem(
                      key: Key('menu-unpaid'),
                      value: 'unpaid',
                      child: ListTile(leading: Icon(Icons.undo), title: Text('Tandai belum bayar'), dense: true),
                    ),
                  if (isAdmin)
                    const PopupMenuItem(
                      key: Key('menu-delete'),
                      value: 'delete',
                      child: ListTile(
                        leading: Icon(Icons.delete_outline, color: Palette.red600),
                        title: Text('Hapus penjualan', style: TextStyle(color: Palette.red600)),
                        dense: true,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            children: [
              if (inv.outOfSync) _OutOfSync(s: s, inv: inv, isAdmin: isAdmin, act: act),
              const SmallLabel('Ringkasan'),
              const SizedBox(height: 8),
              row('Barang', formatNumber(inv.goods), muted: false),
              row('Jasa', formatNumber(inv.services)),
              row(
                'Diskon',
                '- ${formatNumber(s.discount)}',
                muted: true,
                color: s.discount > 0 ? Palette.red600 : t.textMuted,
              ),
              row('Nilai penjualan', formatNumber(s.net), strong: true),
              if (s.goodsCost > 0) row('Modal barang', formatNumber(s.goodsCost), muted: true),
              const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider()),
              const SmallLabel('Pembayaran'),
              const SizedBox(height: 8),
              if (s.downPayment > 0) row('Uang muka (DP)', '- ${formatNumber(s.downPayment)}'),
              if (s.paid)
                row(
                  [
                    'Lunas',
                    if (s.paidAt != null) formatDate(s.paidAt!),
                    if (s.paymentMethod != null) s.paymentMethod!.label,
                  ].join(' · '),
                  formatNumber(s.net - s.downPayment),
                ),
              row('Sudah dibayar', formatNumber(s.received), muted: true),
              if (s.paymentNotes != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(s.paymentNotes!, style: AppFonts.sans(size: 13, color: t.textMuted)),
                ),
              const SizedBox(height: 12),
              Container(
                key: const Key('sale-due'),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: due > 0 ? Palette.amber100 : Palette.green100,
                  borderRadius: BorderRadius.circular(t.radiusControl),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SmallLabel(due > 0 ? 'Sisa tagihan' : 'Lunas'),
                          const SizedBox(height: 6),
                          Text(
                            due > 0 ? formatIDR(due) : 'Tidak ada sisa tagihan',
                            style: AppFonts.mono(
                              size: due > 0 ? 19 : 15,
                              weight: FontWeight.w600,
                              color: due > 0 ? Palette.amber800 : Palette.green700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (due > 0 && s.dueDate != null)
                      Text(
                        'jatuh tempo ${formatDate(s.dueDate!)}',
                        style: AppFonts.sans(size: 12, color: Palette.amber800),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const Key('sale-invoice'),
                    onPressed: () => context.push('/sales/${s.id}/invoice'),
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                    icon: const Icon(Icons.description_outlined, size: 18),
                    label: const Text('Invoice'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('sale-share'),
                    onPressed: share,
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                    icon: const Icon(Icons.share_outlined, size: 18),
                    label: const Text('Bagikan'),
                  ),
                ],
              ),
              FilledButton.icon(
                key: const Key('sale-pay'),
                onPressed: pay,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                icon: const Icon(Icons.payments_outlined, size: 18),
                label: Text(s.paid ? 'Ubah pembayaran' : 'Catat pembayaran'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Item proyek berubah setelah penjualan dicatat: nilai tercatat ≠ jumlah item.
class _OutOfSync extends StatelessWidget {
  const _OutOfSync({required this.s, required this.inv, required this.isAdmin, required this.act});

  final Sale s;
  final Invoice inv;
  final bool isAdmin;
  final Future<void> Function(Future<void> Function(), String) act;

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        final repo = ref.read(saleRepositoryProvider);
        return Container(
          key: const Key('sale-outofsync'),
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          decoration: BoxDecoration(
            color: Palette.amber100,
            borderRadius: BorderRadius.circular(context.tokens.radiusControl),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Item proyek berubah setelah penjualan dicatat. Nilai tercatat ${formatIDR(inv.saleRecorded)}, '
                'item proyek sekarang ${formatIDR(inv.subtotal)}.',
                style: AppFonts.sans(size: 13, weight: FontWeight.w500, color: Palette.amber800),
              ),
              if (isAdmin)
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      key: const Key('sale-resync'),
                      onPressed: () => act(() => repo.resync(s.id), 'Nilai penjualan dihitung ulang'),
                      child: const Text('Hitung ulang dari proyek'),
                    ),
                    TextButton(
                      key: const Key('sale-keep'),
                      onPressed: () => act(() => repo.keepInvoice(s.id), 'Nilai invoice dipertahankan'),
                      child: const Text('Pertahankan nilai invoice'),
                    ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}
