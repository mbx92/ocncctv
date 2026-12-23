import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart';
import '../../widgets/common.dart';
import '../rab/rab_detail_data.dart' show errorText;
import 'stock_data.dart';

enum _Tab {
  warehouse('Barang'),
  supplies('Perlengkapan');

  const _Tab(this.label);

  final String label;
}

enum _Level {
  all('Semua'),
  low('Menipis'),
  empty('Habis');

  const _Level(this.label);

  final String label;

  bool accepts(StockLevel l) => switch (this) {
    _Level.all => true,
    _Level.low => l == StockLevel.low,
    _Level.empty => l == StockLevel.empty,
  };
}

/// S1–S8 · Stok: barang dagang di gudang & perlengkapan kerja.
class StockScreen extends ConsumerStatefulWidget {
  const StockScreen({super.key});

  @override
  ConsumerState<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends ConsumerState<StockScreen> {
  _Tab _tab = _Tab.warehouse;
  _Level _level = _Level.all;
  String _query = '';

  bool _match(String name, String? extra) {
    final q = _query.trim().toLowerCase();
    return q.isEmpty || name.toLowerCase().contains(q) || (extra?.toLowerCase().contains(q) ?? false);
  }

  @override
  Widget build(BuildContext context) {
    final warehouse = ref.watch(warehouseProvider);
    final supplies = ref.watch(materialsProvider);
    final async = _tab == _Tab.warehouse ? warehouse : supplies;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Stok',
          subtitle: 'Barang di gudang dan perlengkapan kerja',
          actions: [
            SearchBox(
              fieldKey: const Key('stock-search'),
              hint: 'Nama atau supplier',
              onChanged: (q) => setState(() => _query = q),
            ),
            RefreshButton(
              onPressed: () {
                ref.invalidate(warehouseProvider);
                ref.invalidate(materialsProvider);
              },
            ),
          ],
          bottom: SegmentedTabs<_Tab>(
            values: _Tab.values,
            value: _tab,
            label: (v) => v.label,
            count: (v) => v == _Tab.warehouse ? warehouse.value?.length : supplies.value?.length,
            keyPrefix: 'stock-tab',
            onChanged: (v) => setState(() => _tab = v),
          ),
        ),
        Expanded(
          child: switch (async) {
            AsyncValue(:final error?) when !async.hasValue => ErrorView(
              error: error,
              onRetry: () => ref.invalidate(_tab == _Tab.warehouse ? warehouseProvider : materialsProvider),
            ),
            AsyncValue(hasValue: true) =>
              _tab == _Tab.warehouse
                  ? _WarehouseView(
                      items: warehouse.value!,
                      level: _level,
                      onLevel: (l) => setState(() => _level = l),
                      match: _match,
                    )
                  : _SuppliesView(
                      items: supplies.value!,
                      level: _level,
                      onLevel: (l) => setState(() => _level = l),
                      match: _match,
                    ),
            _ => const LoadingView(),
          },
        ),
      ],
    );
  }
}

Widget _levelChips(List<StockLevel> levels, _Level current, ValueChanged<_Level> onTap) => Wrap(
  spacing: 8,
  children: [
    for (final l in _Level.values)
      PillChip(
        key: Key('stock-level-${l.name}'),
        label: l.label,
        count: levels.where(l.accepts).length,
        selected: current == l,
        onTap: () => onTap(l),
      ),
  ],
);

class _WarehouseView extends StatelessWidget {
  const _WarehouseView({required this.items, required this.level, required this.onLevel, required this.match});

  final List<WarehouseItem> items;
  final _Level level;
  final ValueChanged<_Level> onLevel;
  final bool Function(String, String?) match;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final searched = items.where((i) => match(i.name, i.supplier)).toList();
    final shown = searched.where((i) => level.accepts(i.level)).toList();
    final value = items.fold<int>(0, (s, i) => s + i.value);
    final low = items.where((i) => i.level == StockLevel.low).length;
    final empty = items.where((i) => i.level == StockLevel.empty).length;
    final compact = MediaQuery.sizeOf(context).width < 1000;
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
      children: [
        StatStrip([
          Stat('Nilai stok', formatIDR(value), note: '${items.length} jenis barang'),
          Stat('Menipis', '$low', note: 'perlu dipesan'),
          Stat('Habis', '$empty', note: 'stok kosong', valueColor: empty > 0 ? Palette.red600 : null),
        ]),
        const SizedBox(height: 20),
        _levelChips(searched.map((i) => i.level).toList(), level, onLevel),
        const SizedBox(height: 12),
        AppTable(
          cols: [
            const Col('Barang', flex: 3),
            if (!compact) const Col('Supplier', flex: 2),
            const Col('Status', width: 110),
            const Col('Harga beli', width: 140, right: true),
            const Col('Stok', width: 100, right: true),
            if (!compact) const Col('Nilai', width: 140, right: true),
          ],
          empty: _Empty(text: items.isEmpty ? 'Belum ada barang di gudang.' : 'Tidak ada barang yang cocok.'),
          footer: Text(
            'Tambah barang dan catat pembelian lewat versi web, di menu Pembelian.',
            style: AppFonts.sans(size: 12, color: t.textMuted),
          ),
          rows: [
            for (final i in shown)
              TableLine(key: ValueKey('warehouse-${i.id}'), [
                CellTitle(
                  i.name,
                  subtitle: i.purchaseUnit != null && i.unitsPerPurchase > 1
                      ? '1 ${i.purchaseUnit} berisi ${i.unitsPerPurchase} ${i.unit}'
                      : null,
                ),
                if (!compact) i.supplier ?? '-',
                StatusBadge(i.level.label, tone: i.level.tone),
                CellMoney('${formatIDR(i.price)}/${i.unit}', strong: false),
                CellMoney('${formatNumber(i.stock)} ${i.unit}'),
                if (!compact) CellMoney(formatIDR(i.value), strong: false),
              ]),
          ],
        ),
      ],
    );
  }
}

class _SuppliesView extends ConsumerWidget {
  const _SuppliesView({required this.items, required this.level, required this.onLevel, required this.match});

  final List<Supply> items;
  final _Level level;
  final ValueChanged<_Level> onLevel;
  final bool Function(String, String?) match;

  Future<void> _adjust(BuildContext context, WidgetRef ref, Supply s) async {
    final delta = await showDialog<int>(
      context: context,
      builder: (_) => _AdjustDialog(item: s),
    );
    if (delta == null || delta == 0 || !context.mounted) return;
    try {
      await ref.read(stockRepositoryProvider).adjustMaterial(s.id, delta);
      ref.invalidate(materialsProvider);
      if (context.mounted) {
        showMessage(context, '${s.name}: ${delta > 0 ? '+' : ''}$delta ${s.unit}');
      }
    } catch (e) {
      if (context.mounted) showMessage(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final searched = items.where((i) => match(i.name, '${i.supplier ?? ''} ${i.typeLabel}')).toList();
    final shown = searched.where((i) => level.accepts(i.level)).toList();
    final empty = items.where((i) => i.level == StockLevel.empty).length;
    final compact = MediaQuery.sizeOf(context).width < 1000;
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
      children: [
        StatStrip([
          Stat(
            'Nilai perlengkapan',
            formatIDR(items.fold<int>(0, (s, i) => s + i.value)),
            note: '${items.length} jenis',
          ),
          Stat('Menipis', '${items.where((i) => i.level == StockLevel.low).length}', note: 'perlu dipesan'),
          Stat('Habis', '$empty', note: 'stok kosong', valueColor: empty > 0 ? Palette.red600 : null),
        ]),
        const SizedBox(height: 20),
        _levelChips(searched.map((i) => i.level).toList(), level, onLevel),
        const SizedBox(height: 12),
        AppTable(
          cols: [
            const Col('Perlengkapan', flex: 3),
            if (!compact) const Col('Jenis', flex: 2),
            const Col('Status', width: 110),
            if (!compact) const Col('Harga', width: 140, right: true),
            const Col('Stok', width: 100, right: true),
            const Col('', width: 130, right: true),
          ],
          empty: _Empty(text: items.isEmpty ? 'Belum ada perlengkapan.' : 'Tidak ada perlengkapan yang cocok.'),
          rows: [
            for (final i in shown)
              TableLine(key: ValueKey('supply-${i.id}'), [
                CellTitle(i.name, subtitle: 'Batas menipis ${i.lowAt} ${i.unit}'),
                if (!compact) i.typeLabel,
                StatusBadge(i.level.label, tone: i.level.tone),
                if (!compact) CellMoney('${formatIDR(i.price)}/${i.unit}', strong: false),
                CellMoney('${formatNumber(i.stock)} ${i.unit}'),
                OutlinedButton(
                  key: Key('supply-adjust-${i.id}'),
                  onPressed: () => _adjust(context, ref, i),
                  child: const Text('Ubah stok'),
                ),
              ]),
          ],
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Center(
      child: Text(text, style: AppFonts.sans(size: 14, color: context.tokens.textMuted)),
    ),
  );
}

class _AdjustDialog extends StatefulWidget {
  const _AdjustDialog({required this.item});

  final Supply item;

  @override
  State<_AdjustDialog> createState() => _AdjustDialogState();
}

class _AdjustDialogState extends State<_AdjustDialog> {
  bool _use = true;
  final _qty = TextEditingController();

  @override
  void dispose() {
    _qty.dispose();
    super.dispose();
  }

  int get _delta => (_use ? -1 : 1) * (int.tryParse(_qty.text) ?? 0);

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final s = widget.item;
    final after = s.stock + _delta;
    return AlertDialog(
      title: Text(s.name),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Stok sekarang ${formatNumber(s.stock)} ${s.unit}',
              style: AppFonts.sans(size: 13, color: t.textMuted),
            ),
            const SizedBox(height: 14),
            TabStrip<bool>(
              expand: true,
              value: _use,
              onChanged: (v) => setState(() => _use = v),
              items: const [TabItem(true, 'Pakai'), TabItem(false, 'Tambah')],
            ),
            const SizedBox(height: 14),
            Labeled(
              'Jumlah',
              TextField(
                key: const Key('adjust-qty'),
                controller: _qty,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(suffixText: s.unit),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Setelah disimpan: ${formatNumber(after)} ${s.unit}'
              '${_use ? '' : '. Penambahan ini tidak mencatat kas; catat pembelian di web.'}',
              style: AppFonts.sans(size: 12, color: after < 0 ? Palette.red700 : t.textMuted),
            ),
          ],
        ),
      ),
      actions: [
        OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          key: const Key('adjust-save'),
          onPressed: _delta == 0 || after < 0 ? null : () => Navigator.pop(context, _delta),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
