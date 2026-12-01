import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../projects/project_data.dart';
import '../receipts/receipt_widgets.dart';
import 'sale_dialogs.dart';
import 'sales_data.dart';
import 'sales_screen.dart';

/// Tab "Invoice" di detail proyek: penjualan proyek ini, atau tombol untuk mencatatnya.
class ProjectInvoiceTab extends ConsumerWidget {
  const ProjectInvoiceTab({super.key, required this.p});

  final ProjectDetail p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final async = ref.watch(saleForProjectProvider(p.id));

    Future<void> create() async {
      final id = await showCreateSaleSheet(context, projectId: p.id);
      if (id == null || !context.mounted) return;
      refreshSales(ref, id);
      ref.invalidate(saleForProjectProvider(p.id));
      showMessage(context, 'Penjualan dicatat');
    }

    return switch (async) {
      AsyncValue(:final error?) when !async.hasValue => ErrorView(
        error: error,
        onRetry: () => ref.invalidate(saleForProjectProvider(p.id)),
      ),
      AsyncValue(hasValue: false) => const LoadingView(),
      AsyncValue(value: null) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.receipt_long_outlined, size: 36, color: t.textMuted),
              const SizedBox(height: 10),
              Text('Proyek ini belum dicatat sebagai penjualan.', style: AppFonts.sans(size: 15, color: t.text)),
              const SizedBox(height: 4),
              Text(
                'Nilai proyek sekarang ${formatIDR(p.finance.grossRevenue)}. Invoice dibuat otomatis saat penjualan dicatat.',
                textAlign: TextAlign.center,
                style: AppFonts.sans(size: 13, color: t.textMuted),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('project-sale-create'),
                onPressed: create,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Catat penjualan'),
              ),
            ],
          ),
        ),
      ),
      AsyncValue(value: final s?) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(color: t.border),
              borderRadius: BorderRadius.circular(t.radiusControl),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      s.invoiceNumber ?? 'Invoice',
                      style: AppFonts.mono(size: 15, weight: FontWeight.w600, color: t.text),
                    ),
                    StatusBadge(s.statusLabel, tone: s.tone),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  [
                    formatDate(s.date),
                    'nilai ${formatIDR(s.net)}',
                    if (s.remaining > 0) 'sisa ${formatIDR(s.remaining)}',
                  ].join(' · '),
                  style: AppFonts.sans(size: 13, color: t.textMuted),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      key: const Key('project-sale-open'),
                      onPressed: () {
                        // Tampilkan bulan penjualan ini di K8.
                        final m = ref.read(saleMonthProvider);
                        ref
                            .read(saleMonthProvider.notifier)
                            .shift((s.date.year - m.year) * 12 + s.date.month - m.month);
                        context.go('/sales/${s.id}');
                      },
                      child: const Text('Buka penjualan'),
                    ),
                    FilledButton.icon(
                      key: const Key('project-sale-invoice'),
                      onPressed: () => context.push('/sales/${s.id}/invoice'),
                      icon: const Icon(Icons.description_outlined, size: 18),
                      label: const Text('Lihat invoice'),
                    ),
                    if (s.paid && p.settlementReceipt != null)
                      ReceiptButton(
                        key: const Key('project-settlement-receipt'),
                        receipt: p.settlementReceipt!,
                        customer: p.customerName ?? s.customerName ?? p.name,
                        label: 'Kwitansi pelunasan ${p.settlementReceipt!.number}',
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    };
  }
}
