import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart';
import '../../widgets/common.dart';
import 'rab_data.dart';
import 'rab_detail_data.dart';
import 'rab_dialogs.dart';

/// Daftar RAB dan penawaran.
class RabListScreen extends ConsumerWidget {
  const RabListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final list = ref.watch(rabListProvider);
    final status = ref.watch(rabStatusFilterProvider);
    final type = ref.watch(rabTypeFilterProvider);
    final query = ref.watch(rabQueryProvider);
    final all = list.value ?? const <RabOrder>[];
    final searched = all.where((o) => o.matches(query) && (type == null || o.jobType == type)).toList();
    final shown = status == null ? searched : searched.where((o) => o.status == status).toList();
    final sum = RabSummary(all);
    final compact = MediaQuery.sizeOf(context).width < 1000;

    Future<void> refresh() async {
      ref.invalidate(rabListProvider);
      try {
        await ref.read(rabListProvider.future);
      } catch (_) {
        // Ditampilkan oleh ErrorView.
      }
    }

    final filters = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 150,
          child: AppSelect<JobType?>(
            key: const Key('rab-type'),
            value: type,
            options: [const SelectOption(null, 'Semua tipe'), for (final j in JobType.values) SelectOption(j, j.label)],
            onChanged: ref.read(rabTypeFilterProvider.notifier).set,
          ),
        ),
        const SizedBox(width: 8),
        const _RangePicker(),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'RAB dan penawaran',
          subtitle: 'Belum deal berarti belum jadi proyek. Kas dan stok tidak bergerak.',
          actions: [
            if (!compact)
              SearchBox(
                fieldKey: const Key('rab-search'),
                hint: 'Judul atau pelanggan',
                onChanged: ref.read(rabQueryProvider.notifier).set,
              ),
            FilledButton.icon(
              key: const Key('rab-add'),
              onPressed: () => createRab(context, ref),
              icon: const Icon(HeroiconsOutline.plus),
              label: const Text('Buat RAB'),
            ),
          ],
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StatStrip([
                  Stat('Menunggu jawaban', formatIDR(sum.waiting), note: '${sum.waitingCount} penawaran dikirim'),
                  Stat(
                    'Deal bulan ini',
                    formatIDR(sum.dealMonth),
                    note: '${sum.dealMonthCount} penawaran',
                    noteTone: sum.dealMonthCount > 0 ? Tone.green : null,
                  ),
                  Stat(
                    'Tingkat deal',
                    sum.dealPercent == null ? 'Belum ada' : '${sum.dealPercent}%',
                    note: sum.answered == 0
                        ? 'belum ada jawaban'
                        : '${sum.dealCount} dari ${sum.answered} yang dijawab',
                  ),
                  Stat(
                    'Belum dibalas',
                    '${sum.stale} penawaran',
                    note: sum.stale == 0 ? 'tidak ada yang terlambat' : '$rabFollowUpDays hari atau lebih',
                    noteTone: sum.stale == 0 ? null : Tone.red,
                  ),
                ]),
                const SizedBox(height: 16),
                if (compact) ...[
                  SearchBox(
                    fieldKey: const Key('rab-search'),
                    width: null,
                    hint: 'Judul atau pelanggan',
                    onChanged: ref.read(rabQueryProvider.notifier).set,
                  ),
                  const SizedBox(height: 12),
                ],
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  runSpacing: 12,
                  spacing: 12,
                  children: [
                    TabStrip<RabStatus?>(
                      items: [
                        TabItem(null, 'Semua', count: searched.length, key: const Key('rab-status-all')),
                        for (final s in RabStatus.values)
                          TabItem(
                            s,
                            s.label,
                            count: searched.where((o) => o.status == s).length,
                            key: Key('rab-status-${s.name}'),
                          ),
                      ],
                      value: status,
                      onChanged: ref.read(rabStatusFilterProvider.notifier).set,
                    ),
                    filters,
                  ],
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: switch (list) {
                    AsyncValue(:final error?) when list.value == null => ErrorView(error: error, onRetry: refresh),
                    AsyncValue(hasValue: true) => AppTable(
                      fill: true,
                      onRefresh: refresh,
                      cols: [
                        const Col('Judul', flex: 3),
                        const Col('Tanggal', width: 130),
                        if (!compact) const Col('Tipe', width: 140),
                        const Col('Status', width: 116),
                        const Col('Harga jual', width: 150, right: true),
                        if (!compact) const Col('', width: 92, right: true),
                      ],
                      rows: [
                        for (final o in shown)
                          TableLine(key: ValueKey('rab-${o.id}'), onTap: () => context.go('/rab/${o.id}'), [
                            CellTitle(o.title, subtitle: o.customerName),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  formatDayMonth(o.date),
                                  style: AppFonts.sans(weight: FontWeight.w500, color: t.text),
                                ),
                                Text(switch (o.status) {
                                  RabStatus.deal => 'jadi proyek',
                                  RabStatus.lost => 'ditutup',
                                  _ => relativeDay(o.date),
                                }, style: AppFonts.sans(size: 12, color: o.isStale() ? Palette.red600 : t.textMuted)),
                              ],
                            ),
                            if (!compact) o.jobType?.label ?? 'Belum diisi',
                            StatusBadge(o.status.label, tone: o.status.tone),
                            CellMoney(formatIDR(o.totalSale)),
                            if (!compact)
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                                onPressed: () => context.go('/rab/${o.id}'),
                                child: const Text('Buka'),
                              ),
                          ]),
                      ],
                      empty: EmptyState(
                        icon: HeroiconsOutline.documentText,
                        title: all.isNotEmpty
                            ? 'Tidak ada RAB yang cocok dengan filter.'
                            : ref.watch(rabRangeProvider) != null
                            ? 'Belum ada RAB di rentang tanggal ini.'
                            : 'Belum ada RAB.',
                      ),
                    ),
                    _ => const LoadingView(),
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Tambah RAB: isi data dasar, lalu langsung masuk editor.
Future<void> createRab(BuildContext context, WidgetRef ref) async {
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
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime(DateTime.now().year + 1, 12, 31),
        initialDateRange: range,
        helpText: 'Rentang tanggal RAB',
        saveText: 'Terapkan',
      );
      if (picked != null) ref.read(rabRangeProvider.notifier).set(picked);
    }

    return SizedBox(
      width: range == null ? 176 : 256,
      child: PickerField(
        key: const Key('rab-range'),
        text: range == null ? 'Semua tanggal' : formatRange(range.start, range.end),
        icon: HeroiconsOutline.calendar,
        onTap: pick,
        clearKey: const Key('rab-range-clear'),
        onClear: range == null ? null : () => ref.read(rabRangeProvider.notifier).set(null),
      ),
    );
  }
}
