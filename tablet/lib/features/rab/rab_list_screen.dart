import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import 'rab_data.dart';
import 'rab_detail_data.dart';
import 'rab_dialogs.dart';

/// K1 · RAB — daftar.
class RabListScreen extends ConsumerWidget {
  const RabListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(rabListProvider);
    final status = ref.watch(rabStatusFilterProvider);
    final query = ref.watch(rabQueryProvider);
    final all = list.value ?? const <RabOrder>[];
    final searched = all.where((o) => o.matches(query)).toList();
    final shown = status == null ? searched : searched.where((o) => o.status == status).toList();

    Future<void> refresh() async {
      ref.invalidate(rabListProvider);
      try {
        await ref.read(rabListProvider.future);
      } catch (_) {
        // Ditampilkan oleh ErrorView.
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'RAB',
          subtitle: 'Penawaran ke pelanggan',
          actions: [
            SizedBox(
              width: 280,
              child: TextField(
                key: const Key('rab-search'),
                onChanged: ref.read(rabQueryProvider.notifier).set,
                decoration: const InputDecoration(
                  hintText: 'Cari judul / pelanggan',
                  prefixIcon: Icon(Icons.search, size: 18),
                ),
              ),
            ),
            FilledButton.icon(
              key: const Key('rab-add'),
              onPressed: () => _create(context, ref),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Tambah RAB'),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    PillChip(
                      label: 'Semua',
                      count: searched.length,
                      selected: status == null,
                      onTap: () => ref.read(rabStatusFilterProvider.notifier).set(null),
                    ),
                    for (final s in RabStatus.values)
                      PillChip(
                        label: s.label,
                        count: searched.where((o) => o.status == s).length,
                        selected: status == s,
                        onTap: () => ref.read(rabStatusFilterProvider.notifier).set(s),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              const _RangePicker(),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            child: switch (list) {
              AsyncValue(:final error?) when list.value == null => ErrorView(error: error, onRetry: refresh),
              AsyncValue(hasValue: true) => _RabTable(
                orders: shown,
                onRefresh: refresh,
                filtered: all.isNotEmpty,
                dated: ref.watch(rabRangeProvider) != null,
              ),
              _ => const LoadingView(),
            },
          ),
        ),
      ],
    );
  }
}

/// K2 · tambah RAB: isi data dasar, lalu langsung masuk editor T1.
Future<void> _create(BuildContext context, WidgetRef ref) async {
  final input = await showRabHeaderDialog(context);
  if (input == null || !context.mounted) return;
  try {
    final id = await ref
        .read(rabRepositoryProvider)
        .create(
          date: input.date,
          customerName: input.customerName,
          title: input.title,
          jobType: input.jobType,
          notes: input.notes,
        );
    ref.invalidate(rabListProvider);
    if (context.mounted) context.go('/rab/$id');
  } catch (e) {
    if (context.mounted) showMessage(context, errorText(e), error: true);
  }
}

class _RangePicker extends ConsumerWidget {
  const _RangePicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = ref.watch(rabRangeProvider);

    Future<void> pick() async {
      final now = DateTime.now();
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime(now.year + 1, 12, 31),
        initialDateRange: range,
        helpText: 'Rentang tanggal RAB',
        saveText: 'Terapkan',
      );
      if (picked != null) ref.read(rabRangeProvider.notifier).set(picked);
    }

    final t = context.tokens;
    Widget box(DateTime? d, String hint, String key) => SizedBox(
      width: 160,
      child: OutlinedButton(
        key: Key(key),
        onPressed: pick,
        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12)),
        child: Row(
          children: [
            Expanded(
              child: Text(
                d == null ? hint : formatDate(d),
                style: AppFonts.sans(size: 14, color: d == null ? t.textMuted : t.text),
              ),
            ),
            Icon(Icons.calendar_today_outlined, size: 16, color: context.tokens.textMuted),
          ],
        ),
      ),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        box(range?.start, 'Dari tanggal', 'rab-range-start'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text('–', style: AppFonts.sans(size: 14, color: context.tokens.textMuted)),
        ),
        box(range?.end, 'Sampai tanggal', 'rab-range-end'),
        if (range != null)
          IconButton(
            key: const Key('rab-range-clear'),
            tooltip: 'Hapus filter tanggal',
            onPressed: () => ref.read(rabRangeProvider.notifier).set(null),
            icon: Icon(Icons.close_rounded, size: 18, color: t.textMuted),
          ),
      ],
    );
  }
}

class _RabTable extends StatelessWidget {
  const _RabTable({required this.orders, required this.onRefresh, required this.filtered, required this.dated});

  /// true = filter tanggal sedang dipakai.
  final bool dated;

  final List<RabOrder> orders;
  final Future<void> Function() onRefresh;

  /// true = ada data di rentang ini tetapi tersaring habis oleh status/cari.
  final bool filtered;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    const cols = [100.0, 0.0, 0.0, 140.0, 130.0, 0.0];
    Widget cell(int i, Widget child, {int flex = 1}) =>
        cols[i] > 0 ? SizedBox(width: cols[i], child: child) : Expanded(flex: flex, child: child);

    return Panel(
      padding: EdgeInsets.zero,
      fill: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 38,
            color: t.surfaceMuted,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                cell(0, const SmallLabel('Tanggal')),
                cell(1, const SmallLabel('Judul pekerjaan'), flex: 33),
                cell(2, const SmallLabel('Pelanggan'), flex: 25),
                cell(3, const SmallLabel('Tipe')),
                cell(4, const SmallLabel('Status')),
                cell(5, const SmallLabel('Harga jual', textAlign: TextAlign.right), flex: 16),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: onRefresh,
              child: orders.isEmpty
                  ? ListView(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(40),
                          child: Text(
                            filtered
                                ? 'Tidak ada RAB yang cocok dengan filter.'
                                : dated
                                ? 'Belum ada RAB di rentang tanggal ini.'
                                : 'Belum ada RAB.',
                            textAlign: TextAlign.center,
                            style: AppFonts.sans(size: 14, color: t.textMuted),
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      itemCount: orders.length,
                      separatorBuilder: (_, _) => Divider(color: InkColor.c100),
                      itemBuilder: (context, i) {
                        final o = orders[i];
                        return InkWell(
                          key: ValueKey('rab-${o.id}'),
                          onTap: () => context.go('/rab/${o.id}'),
                          child: SizedBox(
                            height: 64,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: Row(
                                children: [
                                  cell(0, Text(formatDayMonth(o.date), style: AppFonts.sans(size: 14, color: t.text))),
                                  cell(
                                    1,
                                    Padding(
                                      padding: const EdgeInsets.only(right: 16),
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            o.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppFonts.sans(size: 14, color: t.text),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            o.summary,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppFonts.sans(size: 12, color: t.textMuted),
                                          ),
                                        ],
                                      ),
                                    ),
                                    flex: 33,
                                  ),
                                  cell(
                                    2,
                                    Text(
                                      o.customerName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppFonts.sans(size: 14, color: t.text),
                                    ),
                                    flex: 25,
                                  ),
                                  cell(
                                    3,
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: o.jobType == null
                                          ? Text('—', style: AppFonts.sans(size: 14, color: t.textMuted))
                                          : StatusBadge(o.jobType!.label, tone: o.jobType!.tone),
                                    ),
                                  ),
                                  cell(
                                    4,
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: StatusBadge(o.status.label, tone: o.status.tone),
                                    ),
                                  ),
                                  cell(
                                    5,
                                    Text(
                                      formatNumber(o.totalSale),
                                      textAlign: TextAlign.right,
                                      style: AppFonts.mono(size: 14, weight: FontWeight.w600, color: t.text),
                                    ),
                                    flex: 16,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
