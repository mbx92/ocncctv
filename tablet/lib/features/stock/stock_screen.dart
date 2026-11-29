import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../rab/rab_detail_data.dart' show errorText;
import 'stock_data.dart';

enum _Tab {
  warehouse('Stok gudang'),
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
          subtitle: 'Barang gudang & perlengkapan kerja',
          actions: [
            SizedBox(
              width: 260,
              child: TextField(
                key: const Key('stock-search'),
                onChanged: (q) => setState(() => _query = q),
                decoration: const InputDecoration(
                  hintText: 'Cari nama / supplier',
                  prefixIcon: Icon(Icons.search, size: 18),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Muat ulang',
              onPressed: () {
                ref.invalidate(warehouseProvider);
                ref.invalidate(materialsProvider);
              },
              icon: const Icon(Icons.refresh),
            ),
          ],
          bottom: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                for (final tab in _Tab.values)
                  _HeaderTab(
                    key: Key('stock-tab-${tab.name}'),
                    label: tab.label,
                    selected: _tab == tab,
                    onTap: () => setState(() => _tab = tab),
                  ),
              ],
            ),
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

class _HeaderTab extends StatelessWidget {
  const _HeaderTab({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: selected ? t.primary : Colors.transparent, width: 2)),
        ),
        child: Text(
          label,
          style: AppFonts.sans(
            size: 14,
            weight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? t.primaryText : t.textMuted,
          ),
        ),
      ),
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      children: [
        EqualRow(
          children: [
            StatTile(label: 'Jenis barang', value: '${items.length}', icon: Icons.inventory_2_outlined),
            StatTile(
              label: 'Nilai stok',
              value: formatIDR(value),
              note: 'harga beli × stok',
              icon: Icons.account_balance_wallet_outlined,
            ),
            StatTile(
              label: 'Perlu restok',
              value: '${items.where((i) => i.level != StockLevel.ok).length}',
              note: 'menipis atau habis',
              color: Palette.amber800,
              icon: Icons.warning_amber_rounded,
            ),
          ],
        ),
        const SizedBox(height: 16),
        _levelChips(searched.map((i) => i.level).toList(), level, onLevel),
        const SizedBox(height: 12),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TableHead(cols: const ['Barang', 'Supplier', 'Harga beli', 'Stok', 'Status']),
              if (shown.isEmpty)
                _Empty(text: items.isEmpty ? 'Belum ada barang di gudang.' : 'Tidak ada barang yang cocok.')
              else
                for (final i in shown) ...[
                  const Divider(),
                  _Row(
                    key: ValueKey('warehouse-${i.id}'),
                    name: i.name,
                    sub: i.purchaseUnit != null && i.unitsPerPurchase > 1
                        ? '1 ${i.purchaseUnit} = ${i.unitsPerPurchase} ${i.unit}'
                        : null,
                    supplier: i.supplier,
                    price: '${formatIDR(i.price)}/${i.unit}',
                    stock: '${formatNumber(i.stock)} ${i.unit}',
                    level: i.level,
                  ),
                ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Tambah barang & pembelian dicatat di versi web (Persediaan → Produk / Pembelian).',
          style: AppFonts.sans(size: 12, color: t.textMuted),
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      children: [
        EqualRow(
          children: [
            StatTile(label: 'Jenis perlengkapan', value: '${items.length}', icon: Icons.handyman_outlined),
            StatTile(
              label: 'Menipis',
              value: '${items.where((i) => i.level == StockLevel.low).length}',
              color: Palette.amber800,
              icon: Icons.trending_down,
            ),
            StatTile(
              label: 'Habis',
              value: '${items.where((i) => i.level == StockLevel.empty).length}',
              color: Palette.red700,
              icon: Icons.remove_shopping_cart_outlined,
            ),
          ],
        ),
        const SizedBox(height: 16),
        _levelChips(searched.map((i) => i.level).toList(), level, onLevel),
        const SizedBox(height: 12),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TableHead(cols: const ['Perlengkapan', 'Jenis', 'Harga', 'Stok', 'Status'], action: true),
              if (shown.isEmpty)
                _Empty(text: items.isEmpty ? 'Belum ada perlengkapan.' : 'Tidak ada perlengkapan yang cocok.')
              else
                for (final i in shown) ...[
                  const Divider(),
                  _Row(
                    key: ValueKey('supply-${i.id}'),
                    name: i.name,
                    sub: 'menipis bila ≤ ${i.lowAt} ${i.unit}',
                    supplier: i.typeLabel,
                    price: '${formatIDR(i.price)}/${i.unit}',
                    stock: '${formatNumber(i.stock)} ${i.unit}',
                    level: i.level,
                    action: IconButton(
                      key: Key('supply-adjust-${i.id}'),
                      tooltip: 'Pakai / koreksi stok',
                      onPressed: () => _adjust(context, ref, i),
                      icon: const Icon(Icons.exposure_outlined, size: 20),
                    ),
                  ),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

const _colW = (supplier: 200.0, price: 150.0, stock: 120.0, status: 100.0, action: 52.0);

class _TableHead extends StatelessWidget {
  const _TableHead({required this.cols, this.action = false});

  final List<String> cols;
  final bool action;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = AppFonts.sans(size: 12, weight: FontWeight.w600, color: t.textMuted);
    final compact = MediaQuery.sizeOf(context).width < 1000;
    return Container(
      color: t.surfaceMuted,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(child: Text(t.label(cols[0]), style: style)),
          if (!compact)
            SizedBox(
              width: _colW.supplier,
              child: Text(t.label(cols[1]), style: style),
            ),
          SizedBox(
            width: _colW.price,
            child: Text(t.label(cols[2]), textAlign: TextAlign.right, style: style),
          ),
          SizedBox(
            width: _colW.stock,
            child: Text(t.label(cols[3]), textAlign: TextAlign.right, style: style),
          ),
          SizedBox(
            width: _colW.status,
            child: Text(t.label(cols[4]), textAlign: TextAlign.center, style: style),
          ),
          if (action) SizedBox(width: _colW.action),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.name,
    required this.supplier,
    required this.price,
    required this.stock,
    required this.level,
    this.sub,
    this.action,
  });

  final String name;
  final String? sub;
  final String? supplier;
  final String price;
  final String stock;
  final StockLevel level;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final compact = MediaQuery.sizeOf(context).width < 1000;
    final subLine = [?sub, if (compact) ?supplier].join(' · ');
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 10, action == null ? 16 : 8, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: AppFonts.sans(size: 14, weight: FontWeight.w500, color: t.text),
                ),
                if (subLine.isNotEmpty) Text(subLine, style: AppFonts.sans(size: 12, color: t.textMuted)),
              ],
            ),
          ),
          if (!compact)
            SizedBox(
              width: _colW.supplier,
              child: Text(supplier ?? '—', maxLines: 2, style: AppFonts.sans(size: 13, color: t.textMuted)),
            ),
          SizedBox(
            width: _colW.price,
            child: Text(
              price,
              textAlign: TextAlign.right,
              style: AppFonts.mono(size: 13, color: t.text),
            ),
          ),
          SizedBox(
            width: _colW.stock,
            child: Text(
              stock,
              textAlign: TextAlign.right,
              style: AppFonts.mono(
                size: 14,
                weight: FontWeight.w600,
                color: level == StockLevel.empty ? Palette.red700 : t.text,
              ),
            ),
          ),
          SizedBox(
            width: _colW.status,
            child: Center(child: StatusBadge(level.label, tone: level.tone)),
          ),
          if (action != null) SizedBox(width: _colW.action, child: action),
        ],
      ),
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
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Pakai'), icon: Icon(Icons.remove)),
                ButtonSegment(value: false, label: Text('Tambah'), icon: Icon(Icons.add)),
              ],
              selected: {_use},
              onSelectionChanged: (v) => setState(() => _use = v.first),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('adjust-qty'),
              controller: _qty,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: 'Jumlah', suffixText: s.unit),
            ),
            const SizedBox(height: 10),
            Text(
              'Setelah disimpan: ${formatNumber(after)} ${s.unit}'
              '${_use ? '' : ' · tambah tanpa mencatat kas (pembelian dicatat di web)'}',
              style: AppFonts.sans(size: 12, color: after < 0 ? Palette.red700 : t.textMuted),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          key: const Key('adjust-save'),
          onPressed: _delta == 0 || after < 0 ? null : () => Navigator.pop(context, _delta),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
