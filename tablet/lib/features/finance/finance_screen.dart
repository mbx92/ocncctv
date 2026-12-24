import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart';
import '../../widgets/common.dart';
import '../auth/auth.dart';
import '../projects/project_data.dart';
import '../rab/rab_detail_data.dart' show errorText;
import 'finance_data.dart';
import 'report_tab.dart';

enum _Tab {
  summary('Ringkasan'),
  expenses('Pengeluaran'),
  capital('Modal'),
  report('Laporan');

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
    final month = ref.watch(financeMonthProvider);
    final isAdmin = ref.watch(authControllerProvider).value?.isAdmin ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Keuangan',
          subtitle: _tab == _Tab.capital ? 'Setoran, penarikan, dan posisi kas' : 'Laporan per rentang tanggal',
          subtitleWidget: _tab == _Tab.summary || _tab == _Tab.expenses
              ? MonthStepper(
                  label: formatMonth(month),
                  prevKey: const Key('finance-prev'),
                  nextKey: const Key('finance-next'),
                  onPrev: () => ref.read(financeMonthProvider.notifier).shift(-1),
                  onNext: () => ref.read(financeMonthProvider.notifier).shift(1),
                )
              : null,
          actions: [
            if (_tab == _Tab.capital && isAdmin)
              FilledButton.icon(
                key: const Key('capital-add'),
                onPressed: _addCapital,
                icon: const Icon(HeroiconsOutline.plus, size: 18),
                label: const Text('Catat modal'),
              )
            else if (_tab == _Tab.summary || _tab == _Tab.expenses)
              FilledButton.icon(
                key: const Key('expense-add'),
                onPressed: _addExpense,
                icon: const Icon(HeroiconsOutline.plus, size: 18),
                label: const Text('Catat pengeluaran'),
              ),
          ],
          bottom: SegmentedTabs<_Tab>(
            values: _Tab.values,
            value: _tab,
            label: (v) => v.label,
            keyPrefix: 'finance-tab',
            onChanged: (v) => setState(() => _tab = v),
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

const _pad = EdgeInsets.fromLTRB(32, 0, 32, 32);
const _gap = SizedBox(height: 20);

/// Kolom utama dan kolom samping; bertumpuk di potret.
class _Split extends StatelessWidget {
  const _Split({required this.main, required this.side, this.sideWidth = 360});

  final List<Widget> main;
  final List<Widget> side;
  final double sideWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      Widget col(List<Widget> w) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: w);
      if (c.maxWidth < 900) return col([...side, _gap, ...main]);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: col(main)),
          const SizedBox(width: 20),
          SizedBox(width: sideWidth, child: col(side)),
        ],
      );
    },
  );
}

class _SummaryTab extends ConsumerWidget {
  const _SummaryTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pl = ref.watch(profitLossProvider);
    final cats = ref.watch(expenseCategoriesProvider).value ?? const [];
    final cap = ref.watch(capitalProvider).value;
    return _async(pl, () => ref.invalidate(profitLossProvider), (p) {
      return ListView(
        padding: _pad,
        children: [
          _Split(
            main: [
              PlStatement(p: p),
              if (cap != null) ...[
                _gap,
                StatStrip([
                  Stat('Perkiraan kas', formatIDR(cap.estimatedCash), note: 'modal, penjualan, dan pengeluaran'),
                  Stat('Piutang', formatIDR(cap.salesReceivable), note: 'invoice belum lunas'),
                ]),
              ],
            ],
            side: [
              _MarginPanel(p: p),
              _gap,
              _CategoryBars(p: p, categories: cats),
            ],
          ),
        ],
      );
    });
  }
}

/// Panel gelap: margin bersih dan margin kotor sebagai cincin.
class _MarginPanel extends StatelessWidget {
  const _MarginPanel({required this.p});

  final ProfitLoss p;

  @override
  Widget build(BuildContext context) => NightPanel(
    title: 'Margin',
    child: Column(
      children: [
        RingGauge(
          outer: p.grossProfitPercent / 100,
          inner: p.netProfitPercent / 100,
          value: formatPercent(p.netProfitPercent),
          caption: 'laba bersih',
        ),
        const SizedBox(height: 16),
        SumRow('Laba kotor', '${formatIDR(p.grossProfit)}, ${formatPercent(p.grossProfitPercent)}', night: true),
        SumRow(
          'Laba bersih',
          formatIDR(p.netProfit),
          night: true,
          color: p.netProfit < 0 ? Palette.red300 : Palette.green400,
        ),
        SumRow('Jumlah penjualan', '${p.orderCount}', night: true),
      ],
    ),
  );
}

/// Laporan laba rugi (dipakai di Ringkasan bulanan dan tab Laporan).
class PlStatement extends StatelessWidget {
  const PlStatement({super.key, required this.p, this.period = 'bulan ini'});

  final ProfitLoss p;
  final String period;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    String minus(int v) => v == 0 ? formatIDR(0) : '- ${formatIDR(v)}';
    return Panel(
      title: 'Laba rugi',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SumRow('Penjualan kotor', formatIDR(p.grossRevenue)),
          if (p.discounts > 0) SumRow('Diskon', minus(p.discounts)),
          SumRow('Penjualan bersih', formatIDR(p.netRevenue), strong: true),
          const Divider(height: 20),
          SumRow('Biaya barang', minus(p.cogs)),
          SumRow('Laba kotor', formatIDR(p.grossProfit), strong: true),
          const Divider(height: 20),
          SumRow('Biaya operasional', minus(p.operatingExpenses)),
          SumRow(
            'Laba bersih',
            formatIDR(p.netProfit),
            strong: true,
            color: p.netProfit < 0 ? Palette.red600 : Palette.green700,
          ),
          const SizedBox(height: 10),
          Text(
            'Kas keluar $period ${formatIDR(p.totalCashOut)}, termasuk beli stok dan peralatan.',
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
    final rows = p.byCategory.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
    final max = rows.isEmpty ? 1 : rows.first.value;
    String name(String key) => categories.where((c) => c.key == key).firstOrNull?.name ?? key;
    return Panel(
      title: 'Kas keluar',
      trailing: rows.isEmpty
          ? null
          : Text(
              formatIDR(p.totalCashOut),
              style: AppFonts.sans(weight: FontWeight.w600, color: context.tokens.text),
            ),
      child: rows.isEmpty
          ? Text('Belum ada pengeluaran bulan ini.', style: AppFonts.sans(color: context.tokens.textMuted))
          : Column(children: [for (final e in rows) BarLine(name(e.key), formatIDR(e.value), e.value / max)]),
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
      final compact = MediaQuery.sizeOf(context).width < 1000;
      return ListView(
        padding: _pad,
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
                    style: AppFonts.sans(size: 22, weight: FontWeight.w600, color: t.text),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          AppTable(
            cols: [
              const Col('Tanggal', width: 116),
              const Col('Keterangan', flex: 3),
              if (!compact) const Col('Kategori', flex: 2),
              const Col('Jumlah', width: 140, right: true),
            ],
            empty: const EmptyState(icon: HeroiconsOutline.banknotes, title: 'Belum ada pengeluaran bulan ini'),
            rows: [
              for (final e in shown)
                TableLine(key: ValueKey('expense-${e.id}'), [
                  formatDate(e.date),
                  CellTitle(
                    e.description,
                    subtitle: [if (compact) e.categoryName, ?e.projectName, ?e.technicianName].join(', '),
                  ),
                  if (!compact) e.categoryName,
                  CellMoney(formatIDR(e.amount)),
                ]),
            ],
          ),
        ],
      );
    });
  }
}

class _CapitalTab extends ConsumerWidget {
  const _CapitalTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cap = ref.watch(capitalProvider);
    return _async(cap, () => ref.invalidate(capitalProvider), (c) {
      return ListView(
        padding: _pad,
        children: [
          StatStrip([
            Stat('Modal bersih', formatIDR(c.netCapital), note: 'setoran dikurangi penarikan'),
            Stat('Piutang', formatIDR(c.salesReceivable), note: 'invoice belum lunas'),
            Stat('Aset peralatan', formatIDR(c.equipmentAssets), note: 'alat yang sudah dimiliki'),
          ]),
          _gap,
          _Split(
            main: [
              AppTable(
                title: 'Mutasi modal',
                cols: const [
                  Col('Tanggal', width: 116),
                  Col('Jenis', width: 116),
                  Col('Catatan'),
                  Col('Jumlah', width: 150, right: true),
                ],
                empty: const EmptyState(icon: HeroiconsOutline.banknotes, title: 'Belum ada transaksi modal'),
                rows: [
                  for (final tx in c.transactions)
                    TableLine([
                      formatDate(tx.date),
                      StatusBadge(tx.deposit ? 'Setoran' : 'Penarikan', tone: tx.deposit ? Tone.green : Tone.gray),
                      tx.notes ?? '-',
                      CellMoney('${tx.deposit ? '' : '- '}${formatIDR(tx.amount)}'),
                    ]),
                ],
              ),
            ],
            side: [
              NightPanel(
                title: 'Dari mana angka kas',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SmallLabel('Perkiraan kas', color: NightPanel.muted),
                    Text(
                      formatIDR(c.estimatedCash),
                      style: AppFonts.sans(size: 28, weight: FontWeight.w600, color: NightPanel.text),
                    ),
                    const SizedBox(height: 14),
                    SumRow('Setoran modal', formatIDR(c.totalDeposit), night: true),
                    SumRow('Penarikan', '- ${formatIDR(c.totalWithdrawal)}', night: true),
                    SumRow('Pembayaran masuk', formatIDR(c.salesRevenue), night: true),
                    SumRow('Pengeluaran', '- ${formatIDR(c.totalExpenses)}', night: true),
                  ],
                ),
              ),
            ],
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
                          Icon(HeroiconsOutline.calendar, size: 16, color: t.textMuted),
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
              Labeled(
                'Deskripsi',
                TextField(
                  key: const Key('expense-desc'),
                  controller: _desc,
                  decoration: const InputDecoration(hintText: 'mis. Bensin ke lokasi'),
                ),
              ),
              const SizedBox(height: 12),
              Labeled(
                'Jumlah',
                TextField(
                  key: const Key('expense-amount'),
                  controller: _amount,
                  keyboardType: TextInputType.number,
                  inputFormatters: [ThousandsFormatter()],
                  decoration: const InputDecoration(prefixText: 'Rp '),
                ),
              ),
              const SizedBox(height: 12),
              AppSelect<int?>(
                value: _projectId,
                label: 'Proyek terkait (opsional)',
                options: [
                  const SelectOption<int?>(null, 'Tidak ada'),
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
        OutlinedButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          key: const Key('expense-save'),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Menyimpan' : 'Simpan'),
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
                  Icon(HeroiconsOutline.calendar, size: 16, color: t.textMuted),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Labeled(
              'Jumlah',
              TextField(
                controller: _amount,
                keyboardType: TextInputType.number,
                inputFormatters: [ThousandsFormatter()],
                decoration: const InputDecoration(prefixText: 'Rp '),
              ),
            ),
            const SizedBox(height: 12),
            Labeled('Catatan', TextField(controller: _notes, decoration: const InputDecoration())),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: AppFonts.sans(size: 13, color: Palette.red700)),
            ],
          ],
        ),
      ),
      actions: [
        OutlinedButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Menyimpan' : 'Simpan')),
      ],
    );
  }
}
