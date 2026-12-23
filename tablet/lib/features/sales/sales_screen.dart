import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart' show SearchBox;
import '../../widgets/common.dart';
import '../auth/auth.dart';
import '../projects/project_data.dart';
import '../rab/rab_detail_data.dart' show errorText;
import '../rab/rab_share.dart';
import 'invoice_screen.dart' show ReceiptPanel;
import 'sale_dialogs.dart';
import 'sales_data.dart';

/// Muat ulang daftar, invoice, dan proyek (status `hasSale` berubah) setelah aksi.
void refreshSales(WidgetRef ref, [int? id]) {
  ref.invalidate(saleListProvider);
  if (id != null) ref.invalidate(invoiceProvider(id));
  ref.invalidate(projectListProvider);
}

/// Penjualan: ringkasan bulan, daftar di kiri, detail di kanan (potret: bergantian).
class SalesScreen extends ConsumerWidget {
  const SalesScreen({super.key, this.selectedId});

  final int? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(saleMonthProvider);
    final list = ref.watch(saleListProvider);
    final totals = SalesTotals.of(list.value ?? const <Sale>[]);

    Future<void> create() async {
      final id = await showCreateSaleSheet(context);
      if (id == null || !context.mounted) return;
      refreshSales(ref);
      showMessage(context, 'Penjualan dicatat');
      context.go('/sales/$id');
    }

    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 1000;
        final id = selectedId;
        final detail = id == null ? null : _DetailPanel(key: ValueKey(id), id: id, wide: wide);
        if (!wide && detail != null) return detail;
        final listing = _SaleList(selectedId: id, list: list, autoOpen: wide);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: 'Penjualan',
              subtitleWidget: MonthStepper(
                label: formatMonthYear(month),
                prevKey: const Key('sale-month-prev'),
                nextKey: const Key('sale-month-next'),
                onPrev: () => ref.read(saleMonthProvider.notifier).shift(-1),
                onNext: () => ref.read(saleMonthProvider.notifier).shift(1),
              ),
              actions: [
                FilledButton.icon(
                  key: const Key('sale-add'),
                  onPressed: create,
                  icon: const Icon(HeroiconsOutline.plus),
                  label: const Text('Catat penjualan'),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 0, 32, 16),
              child: StatStrip([
                Stat(
                  'Pendapatan kotor',
                  formatIDR(totals.gross),
                  note: '${totals.count} penjualan',
                  valueKey: const Key('sale-kpi-0'),
                ),
                Stat(
                  'Pendapatan bersih',
                  formatIDR(totals.margin),
                  note: 'setelah diskon dan modal',
                  noteTone: totals.margin < 0 ? Tone.red : Tone.green,
                  valueKey: const Key('sale-kpi-1'),
                ),
                Stat(
                  'Sudah dibayar',
                  formatIDR(totals.received),
                  note: 'termasuk DP',
                  valueKey: const Key('sale-kpi-2'),
                ),
                Stat(
                  'Sisa tagihan',
                  formatIDR(totals.outstanding),
                  note: totals.unpaid == 0
                      ? 'semua lunas'
                      : '${totals.unpaid} invoice${totals.late > 0 ? ', ${totals.late} terlambat' : ''}',
                  noteTone: totals.late > 0 ? Tone.red : null,
                  valueKey: const Key('sale-kpi-3'),
                ),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(width: 360, child: listing),
                          const SizedBox(width: 20),
                          Expanded(
                            child:
                                detail ??
                                const Align(
                                  alignment: Alignment.topCenter,
                                  child: Panel(
                                    child: EmptyState(
                                      icon: HeroiconsOutline.shoppingCart,
                                      title: 'Pilih penjualan di sebelah kiri',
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

class _SaleList extends ConsumerStatefulWidget {
  const _SaleList({required this.selectedId, required this.list, required this.autoOpen});

  final int? selectedId;
  final AsyncValue<List<Sale>> list;

  /// Layar lebar: buka penjualan pertama supaya sisi kanan tidak kosong.
  final bool autoOpen;

  @override
  ConsumerState<_SaleList> createState() => _SaleListState();
}

class _SaleListState extends ConsumerState<_SaleList> {
  late final _search = TextEditingController(text: ref.read(saleQueryProvider));

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(saleListProvider);
    try {
      await ref.read(saleListProvider.future);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.list;
    final filter = ref.watch(saleFilterProvider);
    final query = ref.watch(saleQueryProvider);
    final matched = (list.value ?? const <Sale>[]).where((s) => s.matches(query)).toList();
    final shown = matched.where((s) => s.accepts(filter)).toList();

    if (widget.autoOpen && widget.selectedId == null && shown.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.selectedId == null) context.go('/sales/${shown.first.id}');
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchBox(
          fieldKey: const Key('sale-search'),
          hint: 'Pelanggan atau invoice',
          width: null,
          controller: _search,
          onChanged: ref.read(saleQueryProvider.notifier).set,
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: TabStrip<SaleFilter>(
            items: [
              for (final f in SaleFilter.values)
                TabItem(
                  f,
                  f.label,
                  count: matched.where((s) => s.accepts(f)).length,
                  key: Key('sale-filter-${f.name}'),
                ),
            ],
            value: filter,
            onChanged: ref.read(saleFilterProvider.notifier).set,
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
                            icon: HeroiconsOutline.shoppingCart,
                            title: list.value!.isEmpty
                                ? 'Belum ada penjualan di bulan ini'
                                : 'Tidak ada penjualan yang cocok',
                          )
                        : Column(
                            children: [for (final s in shown) _SaleRow(s: s, selected: s.id == widget.selectedId)],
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

class _SaleRow extends StatelessWidget {
  const _SaleRow({required this.s, required this.selected});

  final Sale s;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SelectableTile(
      key: ValueKey('sale-row-${s.id}'),
      selected: selected,
      onTap: () => context.go('/sales/${s.id}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.customerName ?? s.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(size: 15, weight: FontWeight.w600, color: t.text),
                ),
                Text(
                  [if (s.customerName != null) s.title, formatDayMonth(s.date)].join(', '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(size: 13, color: t.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatIDR(s.net),
                style: AppFonts.sans(weight: FontWeight.w600, color: t.text),
              ),
              const SizedBox(height: 4),
              StatusBadge(s.statusLabel, tone: s.tone),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Detail

class _DetailPanel extends ConsumerWidget {
  const _DetailPanel({super.key, required this.id, required this.wide});

  final int id;
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(saleListProvider);
    final sale = (list.value ?? const <Sale>[]).where((s) => s.id == id).firstOrNull;
    final invoice = ref.watch(invoiceProvider(id));
    return switch ((sale, invoice)) {
      (final s?, AsyncValue(value: final inv?)) => _Detail(s: s, inv: inv, wide: wide),
      (_, AsyncValue(:final error?)) => ErrorView(error: error, onRetry: () => ref.invalidate(invoiceProvider(id))),
      (null, _) when list.hasValue => Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: EdgeInsets.all(wide ? 0 : 32),
          child: Panel(
            child: EmptyState(
              icon: HeroiconsOutline.shoppingCart,
              title: 'Penjualan ini ada di bulan lain',
              text: 'Pindah ke bulannya lewat panah di samping nama bulan.',
              action: OutlinedButton(onPressed: () => context.go('/sales'), child: const Text('Kembali ke daftar')),
            ),
          ),
        ),
      ),
      _ => const LoadingView(),
    };
  }
}

class _Detail extends ConsumerWidget {
  const _Detail({required this.s, required this.inv, required this.wide});

  final Sale s;
  final Invoice inv;
  final bool wide;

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
                    'Hapus catatan penjualan ${s.invoiceNumber ?? ''} untuk "${s.title}"? Invoice dan tautannya ikut hilang. '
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

    final subtitle = [
      if (s.customerName != null && s.customerName != s.title) s.customerName!,
      inv.invoiceNumber,
      formatDate(s.date),
      if (!s.paid && s.dueDate != null) 'jatuh tempo ${formatDayMonth(s.dueDate!)}',
    ].join(', ');
    final actions = <Widget>[
      PopupMenuButton<String>(
        key: const Key('sale-menu'),
        tooltip: 'Aksi lain',
        onSelected: (v) => v == 'share' ? share() : menu(v),
        itemBuilder: (_) => [
          const PopupMenuItem(key: Key('sale-share'), value: 'share', child: Text('Bagikan invoice')),
          if (s.paid) const PopupMenuItem(key: Key('menu-unpaid'), value: 'unpaid', child: Text('Tandai belum bayar')),
          if (isAdmin)
            PopupMenuItem(
              key: const Key('menu-delete'),
              value: 'delete',
              child: Text('Hapus penjualan', style: AppFonts.sans(color: Palette.red600)),
            ),
        ],
        icon: const Icon(HeroiconsOutline.ellipsisHorizontal),
      ),
      OutlinedButton.icon(
        key: const Key('sale-invoice'),
        onPressed: () => context.push('/sales/${s.id}/invoice'),
        icon: const Icon(HeroiconsOutline.documentText),
        label: const Text('Lihat invoice'),
      ),
      if (!s.paid)
        FilledButton.icon(
          key: const Key('sale-pay'),
          onPressed: pay,
          icon: const Icon(HeroiconsOutline.banknotes),
          label: const Text('Catat pembayaran'),
        ),
    ];

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (inv.outOfSync) _OutOfSync(s: s, inv: inv, isAdmin: isAdmin, act: act),
        NightPanel(
          key: const Key('sale-due'),
          title: 'Pembayaran',
          trailing: s.paid ? LinkAction('Ubah', key: const Key('sale-pay'), night: true, onTap: pay) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SumRow('Nilai invoice', formatIDR(s.net), night: true),
              if (s.downPayment > 0) SumRow('DP', formatIDR(s.downPayment), night: true),
              if (s.paid)
                SumRow(
                  [
                    if (s.paidAt == null) 'Lunas' else 'Lunas ${formatDate(s.paidAt!)}',
                    if (s.paymentMethod != null) s.paymentMethod!.label.toLowerCase(),
                  ].join(', '),
                  formatIDR(s.net - s.downPayment),
                  night: true,
                ),
              SumRow('Sisa', formatIDR(s.remaining), night: true, strong: true, valueKey: const Key('sale-remaining')),
              if (s.paymentNotes != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(plainText(s.paymentNotes!), style: AppFonts.sans(size: 13, color: NightPanel.muted)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Panel(
          title: 'Ringkasan',
          child: Column(
            children: [
              SumRow('Barang', formatIDR(inv.goods)),
              SumRow('Jasa', formatIDR(inv.services)),
              if (s.discount > 0) SumRow('Diskon', '- ${formatIDR(s.discount)}'),
              if (s.goodsCost > 0) SumRow('Modal barang', formatIDR(s.goodsCost)),
              SumRow('Laba sebelum upah', formatIDR(s.margin), color: s.margin < 0 ? Palette.red600 : null),
            ],
          ),
        ),
        if (inv.receipts.isNotEmpty || inv.settlementReceipt != null) ...[
          const SizedBox(height: 16),
          ReceiptPanel(inv: inv),
        ],
      ],
    );

    final heading = wide
        ? Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.title,
                        key: const Key('sale-title'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.sans(size: 22, weight: FontWeight.w600, color: t.textTitle),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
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
          )
        : PageHeader(
            title: s.title,
            titleKey: const Key('sale-title'),
            subtitle: subtitle,
            badge: StatusBadge(s.statusLabel, tone: s.tone),
            back: 'Penjualan',
            onBack: () => context.go('/sales'),
            actions: actions,
          );
    if (wide) {
      return ListView(padding: const EdgeInsets.only(bottom: 24), children: [heading, body]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading,
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(32, 0, 32, 24), children: [body]),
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
