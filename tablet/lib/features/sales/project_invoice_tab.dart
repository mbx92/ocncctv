import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../projects/project_data.dart';
import '../receipts/receipt_widgets.dart';
import 'sale_dialogs.dart';
import 'sales_data.dart';
import 'sales_screen.dart';

/// Tab "Invoice" di detail proyek: uang muka, lalu invoice proyek ini atau tombol untuk mencatatnya.
class ProjectInvoiceTab extends ConsumerWidget {
  const ProjectInvoiceTab({super.key, required this.p, required this.canEdit});

  final ProjectDetail p;
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      DownPaymentSection(p: p, canEdit: canEdit),
      const SizedBox(height: 16),
      _invoice(context, ref),
    ],
  );

  Widget _invoice(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final async = ref.watch(saleForProjectProvider(p.id));

    void reload(int id) {
      refreshSales(ref, id);
      ref.invalidate(saleForProjectProvider(p.id));
      ref.invalidate(projectDetailProvider(p.id));
    }

    Future<void> create() async {
      final id = await showCreateSaleSheet(context, projectId: p.id);
      if (id == null || !context.mounted) return;
      reload(id);
      showMessage(context, 'Penjualan dicatat');
    }

    Future<void> pay(Sale s) async {
      if (await showPaymentSheet(context, s) == true && context.mounted) {
        reload(s.id);
        showMessage(context, 'Pembayaran disimpan');
      }
    }

    /// Halaman Penjualan menampilkan satu bulan; pindahkan ke bulan penjualan ini.
    void showMonth(Sale s) {
      final m = ref.read(saleMonthProvider);
      ref.read(saleMonthProvider.notifier).shift((s.date.year - m.year) * 12 + s.date.month - m.month);
    }

    Widget figure(String label, int amount) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SmallLabel(label),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatIDR(amount),
              style: AppFonts.sans(size: 20, weight: FontWeight.w600, color: t.text),
            ),
          ),
        ],
      ),
    );

    return switch (async) {
      AsyncValue(:final error?) when !async.hasValue => ErrorView(
        error: error,
        onRetry: () => ref.invalidate(saleForProjectProvider(p.id)),
      ),
      AsyncValue(hasValue: false) => const LoadingView(),
      AsyncValue(value: null) => Panel(
        child: EmptyState(
          icon: HeroiconsOutline.documentText,
          title: 'Proyek ini belum dicatat sebagai penjualan',
          text:
              'Nilai proyek sekarang ${formatIDR(p.finance.grossRevenue)}. Invoice dibuat otomatis saat penjualan dicatat.',
          action: FilledButton.icon(
            key: const Key('project-sale-create'),
            onPressed: create,
            icon: const Icon(HeroiconsOutline.plus),
            label: const Text('Catat penjualan'),
          ),
        ),
      ),
      AsyncValue(value: final s?) => Panel(
        title: s.invoiceNumber ?? 'Invoice',
        trailing: StatusBadge(s.statusLabel, tone: s.tone),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              [
                formatDate(s.date),
                if (!s.paid && s.dueDate != null) 'jatuh tempo ${formatDate(s.dueDate!)}',
                if (s.paid && s.paidAt != null) 'lunas ${formatDate(s.paidAt!)}',
              ].join(', '),
              style: AppFonts.sans(size: 13, color: t.textMuted),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                figure('Nilai', s.net),
                const SizedBox(width: 16),
                figure('Sudah dibayar', s.received),
                const SizedBox(width: 16),
                figure('Sisa', s.remaining),
              ],
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!s.paid)
                  FilledButton.icon(
                    key: const Key('project-sale-pay'),
                    onPressed: () => pay(s),
                    icon: const Icon(HeroiconsOutline.check),
                    label: const Text('Catat pembayaran'),
                  ),
                OutlinedButton.icon(
                  key: const Key('project-sale-invoice'),
                  onPressed: () {
                    showMonth(s);
                    context.push('/sales/${s.id}/invoice');
                  },
                  icon: const Icon(HeroiconsOutline.documentText),
                  label: const Text('Lihat invoice'),
                ),
                OutlinedButton(
                  key: const Key('project-sale-open'),
                  onPressed: () {
                    showMonth(s);
                    context.go('/sales/${s.id}');
                  },
                  child: const Text('Buka penjualan'),
                ),
                if (s.paid && p.settlementReceipt != null)
                  ReceiptButton(
                    key: const Key('project-settlement-receipt'),
                    receipt: p.settlementReceipt!,
                    customer: p.customerName ?? s.customerName ?? p.name,
                    label: 'Kwitansi pelunasan',
                  ),
              ],
            ),
          ],
        ),
      ),
    };
  }
}
