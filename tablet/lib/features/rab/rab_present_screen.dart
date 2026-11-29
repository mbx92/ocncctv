import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import 'rab_detail_data.dart';
import 'rab_share.dart';

/// T2 · Mode presentasi: tampilan bersih untuk ditunjukkan ke pelanggan (tanpa modal/margin).
class RabPresentScreen extends ConsumerStatefulWidget {
  const RabPresentScreen({super.key, required this.id});

  final int id;

  @override
  ConsumerState<RabPresentScreen> createState() => _RabPresentScreenState();
}

class _RabPresentScreenState extends ConsumerState<RabPresentScreen> {
  String? _busy;

  void _exit() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/rab/${widget.id}');
    }
  }

  Future<void> _withLink(String what, Future<void> Function(ShareUrls urls) run) async {
    setState(() => _busy = what);
    try {
      final link = await ref.read(rabRepositoryProvider).share(widget.id);
      if (mounted) await run(shareUrls(ref, link));
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final async = ref.watch(rabQuoteProvider(widget.id));
    return Scaffold(
      backgroundColor: t.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TopBar(quote: async.value, onExit: _exit),
            const Divider(),
            Expanded(
              child: switch (async) {
                AsyncValue(:final value?) => _Body(
                  q: value,
                  busy: _busy,
                  onPdf: () => _withLink('pdf', (u) => openOrWarn(context, ref, u.pdf, 'PDF')),
                  onWhatsApp: () => _withLink(
                    'wa',
                    (u) => openOrWarn(
                      context,
                      ref,
                      u.whatsapp(customer: value.customerName, title: value.title, business: value.businessName),
                      'WhatsApp',
                    ),
                  ),
                ),
                AsyncValue(:final error?) => ErrorView(
                  error: error,
                  onRetry: () => ref.invalidate(rabQuoteProvider(widget.id)),
                ),
                _ => const LoadingView(),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.quote, required this.onExit});

  final RabQuote? quote;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final q = quote;
    return SizedBox(
      height: 72,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(color: t.navBg, borderRadius: BorderRadius.circular(8)),
              child: Image.asset('assets/logo-mark.png'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    q?.businessName ?? 'OCN',
                    style: AppFonts.sans(size: 16, weight: FontWeight.w600, color: t.textTitle),
                  ),
                  if (q != null)
                    Text(
                      ['Penawaran', if (q.jobTypeLabel != null) q.jobTypeLabel!, q.customerName].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.sans(size: 12, color: t.textMuted),
                    ),
                ],
              ),
            ),
            OutlinedButton.icon(
              key: const Key('present-exit'),
              onPressed: onExit,
              icon: const Icon(Icons.close, size: 18),
              label: const Text('Keluar presentasi'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.q, required this.busy, required this.onPdf, required this.onWhatsApp});

  final RabQuote q;
  final String? busy;
  final VoidCallback onPdf;
  final VoidCallback onWhatsApp;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final units = q.items
        .where((i) => !i.isLot && i.lineType != LineType.service)
        .fold(0, (s, i) => s + (i.unit == 'meter' ? 0 : i.quantity));
    final hasService = q.items.any((i) => i.lineType == LineType.service);
    final facts = <(IconData, String)>[
      (Icons.description_outlined, q.quoteNumber),
      (Icons.event_outlined, formatDate(q.date)),
      if (units > 0) (Icons.videocam_outlined, '${formatNumber(units)} unit perangkat'),
      if (hasService) (Icons.handyman_outlined, 'Termasuk pemasangan'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(48, 32, 48, 24),
            children: [
              Text(
                q.title,
                style: AppFonts.sans(size: 34, weight: FontWeight.w700, color: t.textTitle, height: 1.15),
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Text(
                  q.notes.isNotEmpty ? q.notes : 'Untuk ${q.customerName}',
                  style: AppFonts.sans(size: 17, color: t.textMuted, height: 1.45),
                ),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (icon, text) in facts)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(color: t.surfaceMuted, borderRadius: BorderRadius.circular(20)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 16, color: t.primary),
                          const SizedBox(width: 8),
                          Text(
                            text,
                            style: AppFonts.sans(size: 14, weight: FontWeight.w600, color: t.text),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 32),
              LayoutBuilder(
                builder: (context, c) {
                  final cols = (c.maxWidth / 220).floor().clamp(2, 5);
                  const gap = 14.0;
                  final w = (c.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final item in q.items)
                        SizedBox(
                          width: w,
                          child: _ItemCard(item: item),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(48, 0, 48, 32),
          child: Container(
            key: const Key('present-total'),
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 26),
            decoration: BoxDecoration(color: t.navBg, borderRadius: BorderRadius.circular(t.radiusPanel)),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.label('Total penawaran'),
                        style: AppFonts.sans(
                          size: 12,
                          weight: FontWeight.w600,
                          color: onDarkMuted,
                          letterSpacing: t.uppercaseLabels ? 0.8 : 0,
                        ),
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          formatIDR(q.total),
                          style: AppFonts.mono(size: 44, weight: FontWeight.w700, color: Palette.white),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        q.footer?.isNotEmpty == true
                            ? q.footer!
                            : '${q.quoteNumber} · harga sudah termasuk semua baris di atas',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.sans(size: 13, color: onDarkFaint),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                OutlinedButton.icon(
                  key: const Key('present-pdf'),
                  onPressed: busy == null ? onPdf : null,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    side: BorderSide.none,
                    backgroundColor: Palette.white,
                  ),
                  icon: busy == 'pdf'
                      ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.download_outlined, size: 20),
                  label: const Text('Unduh PDF'),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  key: const Key('present-wa'),
                  onPressed: busy == null ? onWhatsApp : null,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                  ),
                  icon: busy == 'wa'
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Palette.white),
                        )
                      : const Icon(Icons.chat_outlined, size: 20),
                  label: const Text('Kirim via WhatsApp'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item});

  final QuoteItem item;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final icon = item.isLot
        ? Icons.inventory_outlined
        : item.unit == 'meter'
        ? Icons.cable_outlined
        : item.lineType.icon;
    return Container(
      height: 264,
      decoration: BoxDecoration(
        color: t.surface,
        border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(t.radiusPanel),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 112,
            color: item.lineType == LineType.service || item.isLot
                ? t.surfaceMuted.withValues(alpha: 0.6)
                : t.surfaceMuted,
            child: Icon(icon, size: 34, color: t.textMuted),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.sans(size: 15, weight: FontWeight.w600, color: t.text),
                  ),
                  const Spacer(),
                  Text(item.qtyLabel, style: AppFonts.sans(size: 13, color: t.textMuted)),
                  const SizedBox(height: 6),
                  Text(
                    formatIDR(item.amount),
                    style: AppFonts.mono(size: 16, weight: FontWeight.w700, color: t.text),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
