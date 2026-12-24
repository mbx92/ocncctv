import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import 'rab_detail_data.dart';
import 'rab_share.dart';

/// Mode presentasi: tampilan bersih untuk ditunjukkan ke pelanggan (tanpa modal dan margin).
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
    final q = async.value;
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    const spinner = SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2));

    final pdf = OutlinedButton.icon(
      key: const Key('present-pdf'),
      onPressed: _busy == null ? () => _withLink('pdf', (u) => openOrWarn(context, ref, u.pdf, 'PDF')) : null,
      icon: _busy == 'pdf' ? spinner : const Icon(HeroiconsOutline.arrowDownTray),
      label: const Text('Unduh PDF'),
    );
    final wa = FilledButton(
      key: const Key('present-wa'),
      onPressed: _busy == null && q != null
          ? () => _withLink(
              'wa',
              (u) => openOrWarn(
                context,
                ref,
                u.whatsapp(customer: q.customerName, title: q.title, business: q.businessName),
                'WhatsApp',
              ),
            )
          : null,
      child: _busy == 'wa' ? spinner : const Text('Kirim via WhatsApp'),
    );

    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: q?.title ?? 'Presentasi',
              subtitle: q == null ? null : 'Penawaran ${q.businessName} untuk ${q.customerName}',
              actions: [
                OutlinedButton(
                  key: const Key('present-exit'),
                  onPressed: _exit,
                  child: const Text('Keluar presentasi'),
                ),
                if (q != null && wide) ...[pdf, wa],
              ],
            ),
            Expanded(
              child: switch (async) {
                AsyncValue(:final value?) => _body(value, wide, [pdf, wa]),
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

  Widget _body(RabQuote q, bool wide, List<Widget> actions) {
    final t = context.tokens;
    final units = q.items
        .where((i) => !i.isLot && i.lineType != LineType.service)
        .fold(0, (s, i) => s + (i.unit == 'meter' ? 0 : i.quantity));
    final hasService = q.items.any((i) => i.lineType == LineType.service);
    final note = q.notes.isNotEmpty
        ? q.notes
        : hasService
        ? 'Sudah termasuk pemasangan.'
        : 'Harga sudah termasuk semua barang di daftar.';

    final total = NightPanel(
      key: const Key('present-total'),
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Total penawaran', style: AppFonts.sans(color: NightPanel.muted)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatIDR(q.total),
              style: AppFonts.sans(size: 34, weight: FontWeight.w600, color: Palette.white),
            ),
          ),
          const SizedBox(height: 8),
          Text(note, style: AppFonts.sans(color: NightPanel.muted, height: 1.5)),
          const SizedBox(height: 16),
          SumRow('Nomor', q.quoteNumber, night: true),
          SumRow('Tanggal', formatDate(q.date), night: true),
          if (units > 0) SumRow('Perangkat', '${formatNumber(units)} unit', night: true),
          if (!wide) ...[const SizedBox(height: 16), Wrap(spacing: 8, runSpacing: 8, children: actions)],
        ],
      ),
    );
    final items = Panel(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
      child: Column(
        children: [
          for (final (i, item) in q.items.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 18),
              decoration: BoxDecoration(
                border: i == q.items.length - 1 ? null : Border(bottom: BorderSide(color: t.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      item.name,
                      style: AppFonts.sans(size: 20, weight: FontWeight.w600, color: t.text, height: 1.3),
                    ),
                  ),
                  const SizedBox(width: 24),
                  Text(
                    item.qtyLabel,
                    style: AppFonts.sans(size: 20, weight: FontWeight.w500, color: t.textMuted),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    if (!wide) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
        children: [total, const SizedBox(height: 20), items],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(32, 0, 20, 32), children: [items]),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 32),
          child: SizedBox(width: 392, child: SingleChildScrollView(child: total)),
        ),
      ],
    );
  }
}
