import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../rab/rab_detail_data.dart' show ShareLink, errorText;
import '../rab/rab_share.dart';
import '../receipts/receipt_widgets.dart';
import 'invoice_official.dart';
import 'sales_data.dart';

enum _Style { ringkas, resmi }

/// K10 · Invoice — pratinjau (tampil penuh, bar atas gelap).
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

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final async = ref.watch(invoiceProvider(widget.id));
    final inv = async.value;
    final onDark = TextButton.styleFrom(foregroundColor: Palette.white);
    return Scaffold(
      backgroundColor: t.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: t.navBg,
            child: SafeArea(
              bottom: false,
              child: SizedBox(
                height: 72,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      TextButton.icon(
                        key: const Key('invoice-back'),
                        style: onDark,
                        onPressed: _back,
                        icon: const Icon(Icons.chevron_left),
                        label: const Text('Penjualan'),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Text(
                          inv?.invoiceNumber ?? '',
                          style: AppFonts.mono(size: 16, weight: FontWeight.w600, color: Palette.white),
                        ),
                      ),
                      Container(
                        height: 40,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: InkColor.c700,
                          borderRadius: BorderRadius.circular(t.radiusControl),
                        ),
                        child: Row(
                          children: [
                            for (final s in _Style.values)
                              InkWell(
                                key: Key('invoice-style-${s.name}'),
                                onTap: () => setState(() => _style = s),
                                child: Container(
                                  width: 92,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: _style == s ? Palette.white : null,
                                    borderRadius: BorderRadius.circular(t.radiusControl - 2),
                                  ),
                                  child: Text(
                                    s == _Style.ringkas ? 'Ringkas' : 'Resmi',
                                    style: AppFonts.sans(
                                      size: 14,
                                      weight: FontWeight.w600,
                                      color: _style == s ? t.text : const Color(0xFFBCECEB),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      if (inv?.settlementReceipt != null) ...[
                        ReceiptButton(
                          key: const Key('invoice-receipt'),
                          receipt: inv!.settlementReceipt!,
                          customer: inv.customerName,
                          iconOnly: true,
                        ),
                        const SizedBox(width: 8),
                      ],
                      OutlinedButton.icon(
                        key: const Key('invoice-pdf'),
                        onPressed: _busy || inv == null
                            ? null
                            : () => _run(
                                (u) => openOrWarn(context, ref, _style == _Style.resmi ? u.officialPdf : u.pdf, 'PDF'),
                              ),
                        icon: const Icon(Icons.download_outlined, size: 18),
                        label: const Text('PDF'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        key: const Key('invoice-share'),
                        onPressed: _busy || inv == null
                            ? null
                            : () => _run(
                                (u) => showShareDialog(
                                  context,
                                  ref,
                                  link: u.link,
                                  customer: inv.customerName,
                                  title: inv.invoiceNumber,
                                  business: inv.businessName,
                                  kind: ShareKind.invoice,
                                ),
                              ),
                        icon: const Icon(Icons.share_outlined, size: 18),
                        label: const Text('Bagikan'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: switch (async) {
              AsyncValue(:final value?) => LayoutBuilder(
                builder: (context, c) {
                  final wide = c.maxWidth >= 1100;
                  final resmi = _style == _Style.resmi;
                  final Widget paper = resmi ? OfficialPaper(inv: value) : _Paper(inv: value);
                  final paperWidth = resmi ? 760.0 : 680.0;
                  final linkCard = _LinkCard(link: _link, onCreate: () => _run((_) async {}), busy: _busy);
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
                    children: [
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Spacer(),
                            SizedBox(width: paperWidth, child: paper),
                            const SizedBox(width: 20),
                            SizedBox(width: 256, child: linkCard),
                          ],
                        )
                      else ...[
                        Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: paperWidth),
                            child: paper,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Center(
                          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: linkCard),
                        ),
                      ],
                    ],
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
      ),
    );
  }
}

class _LinkCard extends ConsumerWidget {
  const _LinkCard({required this.link, required this.onCreate, required this.busy});

  final ShareLink? link;
  final VoidCallback onCreate;
  final bool busy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final url = link == null ? null : shareUrls(ref, link!, kind: ShareKind.invoice).page.toString();
    return Panel(
      key: const Key('invoice-link'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SmallLabel('Tautan publik'),
          const SizedBox(height: 8),
          if (url == null) ...[
            Text(
              'Belum dibuat. Pelanggan bisa membuka invoice tanpa login.',
              style: AppFonts.sans(size: 13, color: t.textMuted),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('invoice-link-create'),
              onPressed: busy ? null : onCreate,
              icon: const Icon(Icons.link, size: 18),
              label: const Text('Buat tautan'),
            ),
          ] else ...[
            SelectableText(url, style: AppFonts.mono(size: 13, color: t.text)),
            const SizedBox(height: 6),
            Text(
              link!.expiresAt == null
                  ? 'Pelanggan membuka invoice tanpa login.'
                  : 'Berlaku sampai ${formatDate(link!.expiresAt!)}.',
              style: AppFonts.sans(size: 12, color: t.textMuted),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('invoice-link-copy'),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: url));
                if (context.mounted) showMessage(context, 'Tautan disalin');
              },
              icon: const Icon(Icons.copy_outlined, size: 18),
              label: const Text('Salin'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Lembar invoice gaya ringkas (mirip `InvoiceSheet.vue`).
class _Paper extends StatelessWidget {
  const _Paper({required this.inv});

  final Invoice inv;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF1F2429);
    const muted = Color(0xFF5B6672);
    TextStyle sans(double size, {FontWeight w = FontWeight.w400, Color c = ink}) =>
        AppFonts.sans(size: size, weight: w, color: c);
    TextStyle mono(double size, {FontWeight w = FontWeight.w400, Color c = ink}) =>
        AppFonts.mono(size: size, weight: w, color: c);

    Widget kv(String k, String v, {bool strong = false, Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(k, style: sans(13, w: strong ? FontWeight.w700 : FontWeight.w400)),
          ),
          // Flexible: "Lunas · 27 Nov 2026" lebih lebar dari kolom meta yang sempit.
          Flexible(
            child: Text(
              v,
              textAlign: TextAlign.right,
              style: mono(strong ? 16 : 13, w: strong ? FontWeight.w700 : FontWeight.w400, c: color ?? ink),
            ),
          ),
        ],
      ),
    );

    const cols = (qty: 90.0, price: 110.0, amount: 120.0);
    Widget itemRow(InvoiceItem i) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: InkColor.c100)),
      ),
      child: Row(
        children: [
          Expanded(child: Text(i.name, style: sans(13))),
          SizedBox(
            width: cols.qty,
            child: Text(i.qtyLabel, style: sans(13)),
          ),
          SizedBox(
            width: cols.price,
            child: Text(formatNumber(i.unitPrice), style: mono(13)),
          ),
          SizedBox(
            width: cols.amount,
            child: Text(formatNumber(i.amount), textAlign: TextAlign.right, style: mono(13)),
          ),
        ],
      ),
    );

    return Container(
      key: const Key('invoice-paper'),
      padding: const EdgeInsets.fromLTRB(48, 44, 48, 48),
      decoration: const BoxDecoration(
        color: Palette.white,
        boxShadow: [BoxShadow(color: Color(0x1A000000), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(color: InkColor.c900, borderRadius: BorderRadius.circular(8)),
                child: Image.asset('assets/logo-mark.png'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(inv.businessName, style: sans(16, w: FontWeight.w700)),
                    if (inv.businessAddress != null || inv.businessPhone != null)
                      Text(
                        [?inv.businessAddress?.replaceAll('\n', ', '), ?inv.businessPhone].join(' · '),
                        style: sans(11, c: muted),
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('INVOICE', style: sans(24, w: FontWeight.w700).copyWith(letterSpacing: 2)),
                  Text(inv.invoiceNumber, style: mono(12, c: muted)),
                ],
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Divider(color: ink, thickness: 1.5),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'KEPADA',
                      style: sans(10, w: FontWeight.w700, c: muted).copyWith(letterSpacing: 1),
                    ),
                    const SizedBox(height: 4),
                    Text(inv.customerName, style: sans(15, w: FontWeight.w700)),
                    if (inv.title != null) Text(inv.title!, style: sans(12, c: muted)),
                  ],
                ),
              ),
              SizedBox(
                width: 240,
                child: Column(
                  children: [
                    kv('Tanggal', formatDate(inv.date)),
                    if (inv.paid)
                      kv('Status', ['Lunas', if (inv.paidAt != null) formatDate(inv.paidAt!)].join(' · '))
                    else if (inv.dueDate != null)
                      kv('Jatuh tempo', formatDate(inv.dueDate!)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Container(
            color: InkColor.c50,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'URAIAN',
                    style: sans(10, w: FontWeight.w700, c: muted),
                  ),
                ),
                SizedBox(
                  width: cols.qty,
                  child: Text(
                    'QTY',
                    style: sans(10, w: FontWeight.w700, c: muted),
                  ),
                ),
                SizedBox(
                  width: cols.price,
                  child: Text(
                    'HARGA',
                    style: sans(10, w: FontWeight.w700, c: muted),
                  ),
                ),
                SizedBox(
                  width: cols.amount,
                  child: Text(
                    'JUMLAH',
                    textAlign: TextAlign.right,
                    style: sans(10, w: FontWeight.w700, c: muted),
                  ),
                ),
              ],
            ),
          ),
          for (final sec in inv.sections) ...[
            if (sec.title != null && inv.sections.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 2),
                child: Text(
                  sec.title!,
                  style: sans(11, w: FontWeight.w700, c: muted),
                ),
              ),
            for (final i in sec.items) itemRow(i),
          ],
          const SizedBox(height: 18),
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: 280,
              child: Column(
                children: [
                  kv('Total', formatNumber(inv.subtotal)),
                  if (inv.discount > 0) kv(inv.discountLabel, '- ${formatNumber(inv.discount)}'),
                  if (inv.downPayment > 0) kv('Uang muka (DP)', '- ${formatNumber(inv.downPayment)}'),
                  kv(inv.paid ? 'Total dibayar' : 'Sisa tagihan', formatIDR(inv.total), strong: true),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Terbilang: ${terbilang(inv.total)}',
            key: const Key('invoice-terbilang'),
            style: sans(12, c: muted),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Divider(color: InkColor.c200),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(inv.footer ?? '', style: sans(12, c: muted)),
              ),
              const SizedBox(width: 24),
              Text('Hormat kami,', style: sans(12, c: muted)),
            ],
          ),
          const SizedBox(height: 40),
          Align(
            alignment: Alignment.centerRight,
            child: Text(inv.businessName, style: sans(13, w: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}
