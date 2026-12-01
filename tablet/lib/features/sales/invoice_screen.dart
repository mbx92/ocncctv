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
import 'doc_model.dart';
import 'doc_paper.dart';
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
                  final doc = InvoiceDoc.from(value);
                  final Widget paper = resmi ? ResmiPaper(d: doc) : RingkasPaper(d: doc);
                  const paperWidth = 794.0;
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
                if (context.mounted) showMessage(context, 'Tautan disalin', info: true);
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
