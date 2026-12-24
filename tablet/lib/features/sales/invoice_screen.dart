import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../projects/project_data.dart' show projectDetailProvider;
import '../rab/rab_detail_data.dart' show ShareLink, errorText;
import '../rab/rab_share.dart';
import '../receipts/receipt_data.dart' show ReceiptRef;
import '../receipts/receipt_widgets.dart';
import 'doc_model.dart';
import 'doc_paper.dart';
import 'sale_dialogs.dart';
import 'sales_data.dart';
import 'sales_screen.dart' show refreshSales;

enum _Style {
  ringkas('Ringkas'),
  resmi('Resmi');

  const _Style(this.label);

  final String label;
}

/// Invoice: lembar dokumen di kiri, pembayaran dan pengiriman di kanan.
class InvoiceScreen extends ConsumerStatefulWidget {
  const InvoiceScreen({super.key, required this.id});

  final int id;

  @override
  ConsumerState<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends ConsumerState<InvoiceScreen> {
  _Style _style = _Style.ringkas;
  ShareLink? _link;
  bool _busy = false;

  Future<ShareUrls?> _urls() async {
    try {
      _link ??= await ref.read(saleRepositoryProvider).share(widget.id);
      if (mounted) setState(() {});
      return shareUrls(ref, _link!, kind: ShareKind.invoice);
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
      return null;
    }
  }

  Future<void> _run(Future<void> Function(ShareUrls u) f) async {
    setState(() => _busy = true);
    final u = await _urls();
    if (u != null && mounted) await f(u);
    if (mounted) setState(() => _busy = false);
  }

  void _back() => context.canPop() ? context.pop() : context.go('/sales/${widget.id}');

  Future<void> _pay(Sale sale) async {
    if (await showPaymentSheet(context, sale) != true || !mounted) return;
    refreshSales(ref, widget.id);
    if (sale.productId != null) {
      ref.invalidate(saleForProjectProvider(sale.productId!));
      ref.invalidate(projectDetailProvider(sale.productId!));
    }
    showMessage(context, 'Pembayaran disimpan');
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(invoiceProvider(widget.id));
    final inv = async.value;
    final sale = (ref.watch(saleListProvider).value ?? const <Sale>[]).where((s) => s.id == widget.id).firstOrNull;
    final resmi = _style == _Style.resmi;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: inv?.invoiceNumber ?? 'Invoice',
          subtitle: inv?.customerName,
          badge: inv == null
              ? null
              : sale != null
              ? StatusBadge(sale.statusLabel, tone: sale.tone)
              : StatusBadge(inv.paid ? 'Lunas' : 'Belum lunas', tone: inv.paid ? Tone.green : Tone.amber),
          back: context.canPop() ? 'Kembali' : 'Penjualan',
          onBack: _back,
          actions: [
            FilledButton.icon(
              key: const Key('invoice-pdf'),
              onPressed: _busy || inv == null
                  ? null
                  : () => _run((u) => openOrWarn(context, ref, resmi ? u.officialPdf : u.pdf, 'PDF')),
              icon: const Icon(HeroiconsOutline.documentArrowDown),
              label: const Text('Unduh PDF'),
            ),
          ],
        ),
        Expanded(
          child: switch (async) {
            AsyncValue(:final value?) => LayoutBuilder(
              builder: (context, c) {
                final paper = FittedBox(
                  fit: BoxFit.fitWidth,
                  alignment: Alignment.topCenter,
                  child: DocPaper(d: InvoiceDoc.from(value), official: resmi),
                );
                final side = _side(value, sale);
                final wide = c.maxWidth >= 1000;
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: paper),
                            const SizedBox(width: 20),
                            SizedBox(width: 360, child: side),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [side, const SizedBox(height: 16), paper],
                        ),
                );
              },
            ),
            AsyncValue(:final error?) => ErrorView(
              error: error,
              onRetry: () => ref.invalidate(invoiceProvider(widget.id)),
            ),
            _ => const LoadingView(),
          },
        ),
      ],
    );
  }

  Widget _side(Invoice inv, Sale? sale) {
    final t = context.tokens;
    final url = _link == null ? null : shareUrls(ref, _link!, kind: ShareKind.invoice);
    final value = inv.subtotal - inv.discount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NightPanel(
          title: 'Pembayaran',
          trailing: sale != null && inv.paid
              ? LinkAction('Ubah', key: const Key('invoice-pay-edit'), night: true, onTap: () => _pay(sale))
              : null,
          child: Column(
            children: [
              SumRow('Nilai invoice', formatIDR(value), night: true),
              if (inv.downPayment > 0) SumRow('DP', formatIDR(inv.downPayment), night: true),
              if (inv.paid)
                SumRow(
                  inv.paidAt == null ? 'Lunas' : 'Lunas ${formatDate(inv.paidAt!)}',
                  formatIDR(inv.total),
                  night: true,
                ),
              SumRow('Sisa', formatIDR(inv.paid ? 0 : inv.total), night: true),
            ],
          ),
        ),
        if (sale != null && !inv.paid) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('invoice-pay'),
            onPressed: () => _pay(sale),
            icon: const Icon(HeroiconsOutline.banknotes),
            label: const Text('Catat pembayaran'),
          ),
        ],
        const SizedBox(height: 16),
        Panel(
          key: const Key('invoice-link'),
          title: 'Bagikan ke pelanggan',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (url == null) ...[
                Text(
                  'Pelanggan bisa membuka invoice tanpa login lewat tautan.',
                  style: AppFonts.sans(color: t.textMuted),
                ),
                const SizedBox(height: 14),
                OutlinedButton(
                  key: const Key('invoice-link-create'),
                  onPressed: _busy ? null : () => _run((_) async {}),
                  child: const Text('Buat tautan'),
                ),
              ] else ...[
                Labeled(
                  'Tautan publik',
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    decoration: BoxDecoration(
                      border: Border.all(color: t.borderInput),
                      borderRadius: BorderRadius.circular(t.radiusControl),
                    ),
                    child: SelectableText(url.page.toString(), maxLines: 1, style: AppFonts.sans(color: t.text)),
                  ),
                ),
                if (_link!.expiresAt != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Berlaku sampai ${formatDate(_link!.expiresAt!)}.',
                    style: AppFonts.sans(size: 13, color: t.textMuted),
                  ),
                ],
                const SizedBox(height: 12),
                FieldPair(
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      key: const Key('invoice-link-copy'),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: url.page.toString()));
                        if (mounted) showMessage(context, 'Tautan disalin', info: true);
                      },
                      child: const Text('Salin tautan'),
                    ),
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      key: const Key('invoice-link-wa'),
                      onPressed: () => openOrWarn(
                        context,
                        ref,
                        url.whatsapp(customer: inv.customerName, title: inv.invoiceNumber, business: inv.businessName),
                        'WhatsApp',
                      ),
                      child: const Text('WhatsApp'),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (inv.receipts.isNotEmpty || inv.settlementReceipt != null) ...[
          const SizedBox(height: 16),
          ReceiptPanel(inv: inv),
        ],
        const SizedBox(height: 16),
        Panel(
          title: 'Tampilan dokumen',
          child: Align(
            alignment: Alignment.centerLeft,
            child: SegmentedTabs<_Style>(
              values: _Style.values,
              value: _style,
              label: (s) => s.label,
              onChanged: (s) => setState(() => _style = s),
              keyPrefix: 'invoice-style',
            ),
          ),
        ),
      ],
    );
  }
}

/// Kwitansi yang menempel di invoice, masing-masing bisa dikirim.
class ReceiptPanel extends ConsumerWidget {
  const ReceiptPanel({super.key, required this.inv});

  final Invoice inv;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settlement = inv.settlementReceipt;
    final rows = [
      for (final r in inv.receipts)
        (
          number: r.number,
          note: r.dp ? 'DP' : 'pelunasan',
          amount: r.amount,
          ref: r.id == null ? null : ReceiptRef(id: r.id!, number: r.number),
          settlement: !r.dp,
        ),
      if (settlement != null && !inv.receipts.any((r) => r.number == settlement.number))
        (number: settlement.number, note: 'pelunasan', amount: inv.total, ref: settlement, settlement: true),
    ];
    return Panel(
      title: 'Kwitansi',
      child: Column(
        children: [
          for (final (i, r) in rows.indexed)
            ListLine(
              title: '${r.number}, ${r.note}',
              subtitle: formatIDR(r.amount),
              last: i == rows.length - 1,
              trailing: r.ref == null
                  ? null
                  : LinkAction(
                      'Bagikan',
                      key: Key(r.settlement ? 'invoice-receipt' : 'invoice-receipt-$i'),
                      onTap: () =>
                          shareReceipt(context, ref, r.ref!, customer: inv.customerName, business: inv.businessName),
                    ),
            ),
        ],
      ),
    );
  }
}
