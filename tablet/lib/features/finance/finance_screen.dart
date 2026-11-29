import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../auth/auth.dart';
import '../projects/project_data.dart';
import '../rab/rab_detail_data.dart' show errorText;
import 'finance_data.dart';
import 'report_tab.dart';

enum _Tab {
  summary('Ringkasan'),
  report('Laporan'),
  expenses('Pengeluaran'),
  capital('Modal');

  const _Tab(this.label);

  final String label;
}

/// F1–F4 · Keuangan: laba rugi bulanan, pengeluaran, dan posisi modal/kas.
class FinanceScreen extends ConsumerStatefulWidget {
  const FinanceScreen({super.key});

  @override
  ConsumerState<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends ConsumerState<FinanceScreen> {
  _Tab _tab = _Tab.summary;

  Future<void> _addExpense() async {
    final ok = await showDialog<bool>(context: context, builder: (_) => const _ExpenseDialog());
    if (ok == true) {
      ref.invalidate(expensesProvider);
      ref.invalidate(profitLossProvider);
      ref.invalidate(capitalProvider);
      if (mounted) showMessage(context, 'Pengeluaran dicatat');
    }
  }

  Future<void> _addCapital() async {
    final ok = await showDialog<bool>(context: context, builder: (_) => const _CapitalDialog());
    if (ok == true) {
      ref.invalidate(capitalProvider);
      if (mounted) showMessage(context, 'Transaksi modal dicatat');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final month = ref.watch(financeMonthProvider);
    final isAdmin = ref.watch(authControllerProvider).value?.isAdmin ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Keuangan',
          subtitle: switch (_tab) {
            _Tab.capital => 'Posisi modal & kas sepanjang waktu',
            _Tab.report => 'Laporan per rentang tanggal',
            _ => 'Laba rugi & pengeluaran per bulan',
          },
          actions: [
            if (_tab == _Tab.summary || _tab == _Tab.expenses) ...[
              IconButton.outlined(
                key: const Key('finance-prev'),
                onPressed: () => ref.read(financeMonthProvider.notifier).shift(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              SizedBox(
                width: 150,
                child: Text(
                  '${monthNamesLong[month.month - 1]} ${month.year}',
                  key: const Key('finance-month'),
                  textAlign: TextAlign.center,
                  style: AppFonts.sans(size: 15, weight: FontWeight.w600, color: t.text),
                ),
              ),
              IconButton.outlined(
                key: const Key('finance-next'),
                onPressed: () => ref.read(financeMonthProvider.notifier).shift(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
            if (_tab == _Tab.capital && isAdmin)
              FilledButton.icon(
                key: const Key('capital-add'),
                onPressed: _addCapital,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Catat modal'),
              )
            else if (_tab == _Tab.summary || _tab == _Tab.expenses)
              FilledButton.icon(
                key: const Key('expense-add'),
                onPressed: _addExpense,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Catat pengeluaran'),
              ),
          ],
          bottom: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                for (final tab in _Tab.values)
                  InkWell(
                    key: Key('finance-tab-${tab.name}'),
                    onTap: () => setState(() => _tab = tab),
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: _tab == tab ? t.primary : Colors.transparent, width: 2),
                        ),
                      ),
                      child: Text(
                        tab.label,
                        style: AppFonts.sans(
                          size: 14,
                          weight: _tab == tab ? FontWeight.w600 : FontWeight.w400,
                          color: _tab == tab ? t.primaryText : t.textMuted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: switch (_tab) {
            _Tab.summary => const _SummaryTab(),
            _Tab.report => const ReportTab(),
            _Tab.expenses => const _ExpensesTab(),
            _Tab.capital => const _CapitalTab(),
          },
        ),
      ],
    );
  }
}

Widget _async<T>(AsyncValue<T> v, VoidCallback retry, Widget Function(T) build) => switch (v) {
  AsyncValue(:final error?) when !v.hasValue => ErrorView(error: error, onRetry: retry),
  AsyncValue(:final value?) => build(value),
  _ => const LoadingView(),
};

class _SummaryTab extends ConsumerWidget {
  const _SummaryTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pl = ref.watch(profitLossProvider);
    final cats = ref.watch(expenseCategoriesProvider).value ?? const [];
    final cap = ref.watch(capitalProvider).value;
    return _async(pl, () => ref.invalidate(profitLossProvider), (p) {
      final wide = MediaQuery.sizeOf(context).width >= 1000;
      final kpis = [
        StatTile(
          label: 'Penjualan bersih',
          value: formatIDR(p.netRevenue),
          note: '${p.orderCount} penjualan',
          icon: Icons.trending_up,
        ),
        StatTile(
          label: 'Laba kotor',
          value: formatIDR(p.grossProfit),
          note: 'margin ${formatPercent(p.grossProfitPercent)}',
          icon: Icons.stacked_line_chart,
        ),
        StatTile(
          label: 'Biaya operasional',
          value: formatIDR(p.operatingExpenses),
          note: 'tanpa beli stok & aset',
          color: Palette.amber800,
          icon: Icons.receipt_long_outlined,
        ),
        StatTile(
          label: 'Laba bersih',
          value: formatIDR(p.netProfit),
          note: 'margin ${formatPercent(p.netProfitPercent)}',
          color: p.netProfit < 0 ? Palette.red700 : Palette.green700,
          icon: Icons.savings_outlined,
        ),
      ];
      final statement = PlStatement(p: p);
      final byCat = _CategoryBars(p: p, categories: cats);
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        children: [
          if (wide)
            EqualRow(children: kpis)
          else ...[
            EqualRow(children: kpis.sublist(0, 2)),
            const SizedBox(height: 16),
            EqualRow(children: kpis.sublist(2)),
          ],
          const SizedBox(height: 16),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: statement),
                const SizedBox(width: 16),
                Expanded(child: byCat),
              ],
            )
          else ...[
            statement,
            const SizedBox(height: 16),
            byCat,
          ],
          if (cap != null) ...[
            const SizedBox(height: 16),
            EqualRow(
              children: [
                StatTile(
                  label: 'Estimasi kas',
                  value: formatIDR(cap.estimatedCash),
                  note: 'modal + penjualan − pengeluaran',
                  icon: Icons.account_balance_wallet_outlined,
                ),
                StatTile(
                  label: 'Piutang',
                  value: formatIDR(cap.salesReceivable),
                  note: 'invoice belum lunas',
                  color: Palette.amber800,
                  icon: Icons.schedule,
                ),
              ],
            ),
          ],
        ],
      );
    });
  }
}

/// Laporan laba rugi (dipakai di Ringkasan bulanan & tab Laporan).
class PlStatement extends StatelessWidget {
  const PlStatement({super.key, required this.p, this.period = 'bulan ini'});

  final ProfitLoss p;
  final String period;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget line(String label, int value, {bool strong = false, bool minus = false, Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: AppFonts.sans(size: 14, weight: strong ? FontWeight.w600 : FontWeight.w400, color: t.text),
            ),
          ),
          Text(
            '${minus && value != 0 ? '− ' : ''}${formatIDR(value)}',
            style: AppFonts.mono(
              size: strong ? 15 : 14,
              weight: strong ? FontWeight.w600 : FontWeight.w400,
              color: color ?? t.text,
            ),
          ),
        ],
      ),
    );
    return Panel(
      title: 'Laba rugi',
      child: Column(
        children: [
          line('Penjualan kotor', p.grossRevenue),
          if (p.discounts > 0) line('Diskon', p.discounts, minus: true),
          line('Penjualan bersih', p.netRevenue, strong: true),
          line('Biaya barang (HPP)', p.cogs, minus: true),
          const Divider(),
          line('Laba kotor', p.grossProfit, strong: true),
          line('Biaya operasional', p.operatingExpenses, minus: true),
          const Divider(),
          line('Laba bersih', p.netProfit, strong: true, color: p.netProfit < 0 ? Palette.red700 : Palette.green700),
          const SizedBox(height: 6),
          Text(
            'Total kas keluar $period ${formatIDR(p.totalCashOut)} (termasuk beli stok & peralatan).',
            style: AppFonts.sans(size: 12, color: t.textMuted),
          ),
        ],
      ),
    );
  }
}

class _CategoryBars extends StatelessWidget {
  const _CategoryBars({required this.p, required this.categories});

  final ProfitLoss p;
  final List<ExpenseCategory> categories;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final rows = p.byCategory.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
    final max = rows.isEmpty ? 1 : rows.first.value;
    ExpenseCategory? cat(String key) => categories.where((c) => c.key == key).firstOrNull;
    return Panel(
      title: 'Pengeluaran per kategori',
      child: rows.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text('Belum ada pengeluaran bulan ini.', style: AppFonts.sans(size: 13, color: t.textMuted)),
              ),
            )
          : Column(
              children: [
                for (final e in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(cat(e.key)?.name ?? e.key, style: AppFonts.sans(size: 13, color: t.text)),
                            ),
                            Text(formatIDR(e.value), style: AppFonts.mono(size: 13, color: t.text)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: e.value / max,
                            minHeight: 6,
                            backgroundColor: t.surfaceMuted,
                            color: cat(e.key)?.color ?? t.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _ExpensesTab extends ConsumerStatefulWidget {
  const _ExpensesTab();

  @override
  ConsumerState<_ExpensesTab> createState() => _ExpensesTabState();
}

class _ExpensesTabState extends ConsumerState<_ExpensesTab> {
  String? _category;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final list = ref.watch(expensesProvider);
    return _async(list, () => ref.invalidate(expensesProvider), (all) {
      final cats = <String, String>{for (final e in all) e.category: e.categoryName};
      final shown = _category == null ? all : all.where((e) => e.category == _category).toList();
      final total = shown.fold<int>(0, (s, e) => s + e.amount);
      final byDay = <DateTime, List<Expense>>{};
      for (final e in shown) {
        (byDay[e.date] ??= []).add(e);
      }
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    PillChip(
                      label: 'Semua',
                      count: all.length,
                      selected: _category == null,
                      onTap: () => setState(() => _category = null),
                    ),
                    for (final c in cats.entries)
                      PillChip(
                        label: c.value,
                        count: all.where((e) => e.category == c.key).length,
                        selected: _category == c.key,
                        onTap: () => setState(() => _category = c.key),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const SmallLabel('Total'),
                  Text(
                    formatIDR(total),
                    key: const Key('expense-total'),
                    style: AppFonts.mono(size: 18, weight: FontWeight.w600, color: t.text),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (shown.isEmpty)
            Panel(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text('Belum ada pengeluaran bulan ini.', style: AppFonts.sans(size: 14, color: t.textMuted)),
                ),
              ),
            )
          else
            Panel(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, day) in byDay.entries.indexed) ...[
                    if (i > 0) const Divider(),
                    Container(
                      color: t.surfaceMuted,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              formatLongDate(day.key),
                              style: AppFonts.sans(size: 12, weight: FontWeight.w600, color: t.textMuted),
                            ),
                          ),
                          Text(
                            formatIDR(day.value.fold<int>(0, (s, e) => s + e.amount)),
                            style: AppFonts.mono(size: 12, color: t.textMuted),
                          ),
                        ],
                      ),
                    ),
                    for (final e in day.value) ...[const Divider(), _ExpenseRow(e: e)],
                  ],
                ],
              ),
            ),
        ],
      );
    });
  }
}

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({required this.e});

  final Expense e;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final sub = [?e.projectName, ?e.technicianName].join(' · ');
    return Padding(
      key: ValueKey('expense-${e.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: e.color ?? t.textMuted, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 160,
            child: Text(e.categoryName, style: AppFonts.sans(size: 13, color: t.textMuted)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.description, style: AppFonts.sans(size: 14, color: t.text)),
                if (sub.isNotEmpty) Text(sub, style: AppFonts.sans(size: 12, color: t.textMuted)),
              ],
            ),
          ),
          Text(
            formatIDR(e.amount),
            style: AppFonts.mono(size: 14, weight: FontWeight.w600, color: t.text),
          ),
        ],
      ),
    );
  }
}

class _CapitalTab extends ConsumerWidget {
  const _CapitalTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final cap = ref.watch(capitalProvider);
    return _async(cap, () => ref.invalidate(capitalProvider), (c) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        children: [
          EqualRow(
            children: [
              StatTile(
                label: 'Estimasi kas',
                value: formatIDR(c.estimatedCash),
                icon: Icons.account_balance_wallet_outlined,
              ),
              StatTile(
                label: 'Modal bersih',
                value: formatIDR(c.netCapital),
                note: 'setoran − penarikan',
                icon: Icons.savings_outlined,
              ),
              StatTile(
                label: 'Aset peralatan',
                value: formatIDR(c.equipmentAssets),
                note: 'alat yang sudah dimiliki',
                icon: Icons.construction_outlined,
              ),
            ],
          ),
          const SizedBox(height: 16),
          EqualRow(
            children: [
              StatTile(label: 'Total setoran', value: formatIDR(c.totalDeposit), color: Palette.green700),
              StatTile(label: 'Total penarikan', value: formatIDR(c.totalWithdrawal), color: Palette.red700),
              StatTile(label: 'Penjualan masuk', value: formatIDR(c.salesRevenue), note: 'lunas + DP'),
              StatTile(label: 'Total pengeluaran', value: formatIDR(c.totalExpenses)),
            ],
          ),
          const SizedBox(height: 16),
          Panel(
            title: 'Riwayat modal',
            padding: EdgeInsets.zero,
            child: c.transactions.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: Text('Belum ada transaksi modal.', style: AppFonts.sans(size: 14, color: t.textMuted)),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, tx) in c.transactions.indexed) ...[
                        if (i > 0) const Divider(),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 120,
                                child: Text(formatDate(tx.date), style: AppFonts.sans(size: 13, color: t.textMuted)),
                              ),
                              StatusBadge(
                                tx.deposit ? 'Setoran' : 'Penarikan',
                                tone: tx.deposit ? Tone.green : Tone.red,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(tx.notes ?? '—', style: AppFonts.sans(size: 14, color: t.text)),
                              ),
                              Text(
                                '${tx.deposit ? '+' : '−'} ${formatIDR(tx.amount)}',
                                style: AppFonts.mono(
                                  size: 14,
                                  weight: FontWeight.w600,
                                  color: tx.deposit ? Palette.green700 : Palette.red700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      );
    });
  }
}

// ---------------------------------------------------------------------------

class _ExpenseDialog extends ConsumerStatefulWidget {
  const _ExpenseDialog();

  @override
  ConsumerState<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends ConsumerState<_ExpenseDialog> {
  DateTime _date = DateTime.now();
  String? _category;
  int? _projectId;
  int? _technicianId;
  final _desc = TextEditingController();
  final _amount = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _desc.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = parseDigits(_amount.text);
    final needsTech = _category == 'technician';
    if (_category == null || amount <= 0 || (_desc.text.trim().isEmpty && !(needsTech && _technicianId != null))) {
      setState(() => _error = 'Isi kategori, deskripsi, dan jumlah.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(financeRepositoryProvider)
          .addExpense(
            date: _date,
            category: _category!,
            description: _desc.text,
            amount: amount,
            projectId: _projectId,
            technicianId: needsTech ? _technicianId : null,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() {
        _saving = false;
        _error = errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final cats = ref.watch(expenseCategoriesProvider).value ?? const [];
    final projects = ref.watch(projectListProvider).value ?? const [];
    final techs = _category == 'technician' ? (ref.watch(techniciansProvider).value ?? const []) : const <Technician>[];
    return AlertDialog(
      title: const Text('Catat pengeluaran'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: AppSelect<String>(
                      key: const Key('expense-category'),
                      value: _category,
                      label: 'Kategori',
                      options: [for (final c in cats) SelectOption(c.key, c.name)],
                      onChanged: (v) => setState(() => _category = v),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 170,
                    child: OutlinedButton(
                      onPressed: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: _date,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(const Duration(days: 30)),
                        );
                        if (d != null) setState(() => _date = d);
                      },
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(formatDate(_date), style: AppFonts.sans(size: 14, color: t.text)),
                          ),
                          Icon(Icons.calendar_today_outlined, size: 16, color: t.textMuted),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (_category == 'technician') ...[
                const SizedBox(height: 12),
                AppSelect<int>(
                  value: _technicianId,
                  label: 'Teknisi',
                  options: [for (final x in techs) SelectOption(x.id, x.name)],
                  onChanged: (v) => setState(() => _technicianId = v),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                key: const Key('expense-desc'),
                controller: _desc,
                decoration: const InputDecoration(labelText: 'Deskripsi', hintText: 'mis. Bensin ke lokasi'),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('expense-amount'),
                controller: _amount,
                keyboardType: TextInputType.number,
                inputFormatters: [ThousandsFormatter()],
                decoration: const InputDecoration(labelText: 'Jumlah', prefixText: 'Rp '),
              ),
              const SizedBox(height: 12),
              AppSelect<int?>(
                value: _projectId,
                label: 'Proyek terkait (opsional)',
                options: [
                  const SelectOption<int?>(null, '— Tidak ada —'),
                  for (final p in projects.where((p) => p.status != ProjectStatus.done || p.id == _projectId))
                    SelectOption<int?>(p.id, p.name, subtitle: p.customerName),
                ],
                onChanged: (v) => setState(() => _projectId = v),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: AppFonts.sans(size: 13, color: Palette.red700)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          key: const Key('expense-save'),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Menyimpan…' : 'Simpan'),
        ),
      ],
    );
  }
}

class _CapitalDialog extends ConsumerStatefulWidget {
  const _CapitalDialog();

  @override
  ConsumerState<_CapitalDialog> createState() => _CapitalDialogState();
}

class _CapitalDialogState extends ConsumerState<_CapitalDialog> {
  DateTime _date = DateTime.now();
  bool _deposit = true;
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = parseDigits(_amount.text);
    if (amount <= 0) {
      setState(() => _error = 'Jumlah harus lebih dari 0.');
      return;
    }
    setState(() => _saving = true);
    try {
      await ref
          .read(financeRepositoryProvider)
          .addCapital(date: _date, deposit: _deposit, amount: amount, notes: _notes.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() {
        _saving = false;
        _error = errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AlertDialog(
      title: const Text('Catat modal'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Setoran')),
                ButtonSegment(value: false, label: Text('Penarikan')),
              ],
              selected: {_deposit},
              onSelectionChanged: (v) => setState(() => _deposit = v.first),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 30)),
                );
                if (d != null) setState(() => _date = d);
              },
              child: Row(
                children: [
                  Expanded(
                    child: Text(formatDate(_date), style: AppFonts.sans(size: 14, color: t.text)),
                  ),
                  Icon(Icons.calendar_today_outlined, size: 16, color: t.textMuted),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsFormatter()],
              decoration: const InputDecoration(labelText: 'Jumlah', prefixText: 'Rp '),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Catatan'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: AppFonts.sans(size: 13, color: Palette.red700)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Menyimpan…' : 'Simpan')),
      ],
    );
  }
}
