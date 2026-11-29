import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import 'rab_detail_data.dart';
import 'rab_dialogs.dart';

// ---------------------------------------------------------------------------
// Pilih item dari katalog supplier, stok gudang, atau master jasa (dipakai T1 & item tambahan proyek).

enum _Source { catalog, stock, service }

class ItemPicker extends ConsumerStatefulWidget {
  const ItemPicker({super.key, required this.lines, required this.onChanged});

  /// Baris saat ini: item yang sudah ada tampil dengan stepper qty.
  final List<RabLine> lines;

  /// Dipanggil dengan daftar baris baru setiap kali item ditambah / qty diubah.
  final ValueChanged<List<RabLine>> onChanged;

  @override
  ConsumerState<ItemPicker> createState() => _ItemPickerState();
}

class _ItemPickerState extends ConsumerState<ItemPicker> {
  _Source _source = _Source.catalog;
  String _query = '';

  /// Query katalog yang sudah di-debounce (server dicari setelah berhenti mengetik).
  String _catalogQuery = '';
  String _sheetKey = '';
  Timer? _debounce;
  final _search = TextEditingController();

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onQuery(String q) {
    setState(() => _query = q);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _catalogQuery = q);
    });
  }

  List<RabLine> get _l => widget.lines;
  void _emit(List<RabLine> next) => widget.onChanged(next);
  PricingSettings get _pricing => ref.read(pricingProvider).value ?? const PricingSettings();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    ref.watch(pricingProvider); // muat lebih awal untuk harga jual otomatis
    return ColoredBox(
      color: t.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('pick-search'),
              controller: _search,
              onChanged: _onQuery,
              decoration: InputDecoration(
                hintText: switch (_source) {
                  _Source.catalog => 'Cari katalog supplier (kode / nama)…',
                  _Source.stock => 'Cari stok gudang…',
                  _Source.service => 'Cari jasa…',
                },
                prefixIcon: const Icon(Icons.search, size: 18),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Hapus pencarian',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () {
                          _search.clear();
                          _onQuery('');
                        },
                      ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (src, label) in [
                  (_Source.catalog, 'Katalog'),
                  (_Source.stock, 'Stok gudang'),
                  (_Source.service, 'Jasa'),
                ])
                  PillChip(
                    key: Key('pick-src-${src.name}'),
                    label: label,
                    selected: _source == src,
                    onTap: () => setState(() => _source = src),
                  ),
              ],
            ),
            if (_source == _Source.catalog) ...[
              const SizedBox(height: 12),
              _SheetDropdown(value: _sheetKey, onChanged: (v) => setState(() => _sheetKey = v)),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: switch (_source) {
                _Source.catalog => _catalogResults(),
                _Source.stock => _stockResults(),
                _Source.service => _serviceResults(),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _catalogResults() {
    if (_sheetKey.isEmpty && _catalogQuery.trim().length < 2) {
      return const _Hint(
        icon: Icons.manage_search,
        text: 'Ketik minimal 2 huruf atau pilih merek untuk mencari di katalog supplier.',
      );
    }
    final async = ref.watch(catalogSearchProvider((q: _catalogQuery, sheetKey: _sheetKey)));
    return _results<CatalogItem>(
      async,
      empty: 'Tidak ada item katalog yang cocok.',
      build: (item) {
        final i = indexOfCatalog(widget.lines, item);
        final line = i >= 0 ? widget.lines[i] : null;
        final sale = item.isCable
            ? _pricing.salePriceFor(item.pricePerMeter!)
            : _pricing.salePriceFor(item.supplierPrice);
        return _PickCard(
          keyName: 'cat-${item.id ?? item.code}',
          icon: item.isCable ? Icons.cable_outlined : LineType.catalog.icon,
          title: item.name,
          subtitle: [
            if (item.brand.isNotEmpty) item.brand,
            if (item.code.isNotEmpty) item.code,
            if (item.isCable) '1 roll = ${item.metersPerRoll} m',
          ].join(' · '),
          price: item.isCable ? '${formatIDR(sale)} /m' : formatIDR(sale),
          line: line,
          onAdd: () => _emit(addOrBump(_l, i, catalogLine(item, _pricing))),
          onQty: (q) => _emit(setQuantity(_l, i, q)),
        );
      },
    );
  }

  bool _match(String name) => _query.trim().isEmpty || name.toLowerCase().contains(_query.trim().toLowerCase());

  Widget _stockResults() {
    final async = ref.watch(stockItemsProvider).whenData((l) => l.where((s) => _match(s.name)).toList());
    return _results<StockItem>(
      async,
      empty: 'Tidak ada produk stok yang cocok.',
      build: (item) {
        final i = indexOfStock(widget.lines, item);
        return _PickCard(
          keyName: 'stock-${item.id}',
          icon: LineType.product.icon,
          title: item.name,
          subtitle: item.stock > 0 ? 'stok ${formatNumber(item.stock)} ${item.unit}' : 'stok habis',
          subtitleColor: item.stock > 0 ? null : Palette.red600,
          price: formatIDR(_pricing.salePriceFor(item.price)),
          line: i >= 0 ? widget.lines[i] : null,
          onAdd: () => _emit(addOrBump(_l, i, stockLine(item, _pricing))),
          onQty: (q) => _emit(setQuantity(_l, i, q)),
        );
      },
    );
  }

  Widget _serviceResults() {
    final async = ref.watch(servicesProvider).whenData((l) => l.where((s) => _match(s.name)).toList());
    return _results<ServiceItem>(
      async,
      empty: 'Belum ada jasa yang cocok.',
      footer: Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 16),
        child: OutlinedButton.icon(
          key: const Key('pick-custom-service'),
          onPressed: () async {
            final r = await showLineDialog(context);
            if (r?.line != null) _emit([..._l, r!.line!]);
          },
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: const Text('Ketik jasa lain…'),
        ),
      ),
      build: (item) {
        final i = indexOfService(widget.lines, item);
        return _PickCard(
          keyName: 'svc-${item.id}',
          icon: LineType.service.icon,
          title: item.name,
          subtitle: 'per ${item.unit}',
          price: formatIDR(item.salePrice),
          line: i >= 0 ? widget.lines[i] : null,
          onAdd: () => _emit(addOrBump(_l, i, serviceLine(item))),
          onQty: (q) => _emit(setQuantity(_l, i, q)),
        );
      },
    );
  }

  Widget _results<T>(
    AsyncValue<List<T>> async, {
    required String empty,
    required Widget Function(T) build,
    Widget? footer,
  }) {
    return switch (async) {
      AsyncValue(:final value?) => ListView(
        padding: EdgeInsets.only(bottom: footer == null ? 16 : 0),
        children: [
          if (value.isEmpty) _Hint(icon: Icons.search_off, text: empty),
          for (final item in value) Padding(padding: const EdgeInsets.only(bottom: 8), child: build(item)),
          ?footer,
        ],
      ),
      AsyncValue(:final error?) => ErrorView(error: error),
      _ => const LoadingView(),
    };
  }
}

class _SheetDropdown extends ConsumerWidget {
  const _SheetDropdown({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sheets = ref.watch(catalogSheetsProvider).value ?? const <CatalogSheet>[];
    return DropdownButtonFormField<String>(
      key: const Key('pick-sheet'),
      initialValue: value,
      isExpanded: true,
      decoration: const InputDecoration(prefixIcon: Icon(Icons.sell_outlined, size: 18)),
      items: [
        const DropdownMenuItem(value: '', child: Text('Semua merek')),
        for (final s in sheets)
          DropdownMenuItem(
            value: s.key,
            child: Text(s.label, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => onChanged(v ?? ''),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Column(
        children: [
          Icon(icon, size: 32, color: t.textMuted),
          const SizedBox(height: 10),
          Text(
            text,
            textAlign: TextAlign.center,
            style: AppFonts.sans(size: 13, color: t.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Kartu item di panel kiri: "+ Tambah", atau stepper qty bila sudah ada di RAB.
class _PickCard extends StatelessWidget {
  const _PickCard({
    required this.keyName,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.price,
    required this.line,
    required this.onAdd,
    required this.onQty,
    this.subtitleColor,
  });

  final String keyName;
  final IconData icon;
  final String title;
  final String subtitle;
  final String price;
  final RabLine? line;
  final VoidCallback onAdd;
  final ValueChanged<int> onQty;
  final Color? subtitleColor;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = line;
    return Container(
      key: Key('pick-$keyName'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(t.radiusPanel),
        border: Border.all(color: l != null ? t.primary : t.border, width: l != null ? 1.5 : 1),
      ),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: t.surfaceMuted, borderRadius: BorderRadius.circular(t.radiusControl)),
            child: Icon(icon, size: 24, color: t.textMuted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(size: 15, weight: FontWeight.w600, color: t.text),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.sans(size: 12, color: subtitleColor ?? t.textMuted),
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        price,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.mono(size: 15, weight: FontWeight.w600, color: t.text),
                      ),
                    ),
                    if (l == null)
                      FilledButton.tonalIcon(
                        key: Key('add-$keyName'),
                        onPressed: onAdd,
                        style: FilledButton.styleFrom(
                          backgroundColor: t.primarySoft,
                          foregroundColor: t.primaryText,
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.radiusControl)),
                        ),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Tambah'),
                      )
                    else
                      _Stepper(keyName: keyName, line: l, onQty: onQty),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.keyName, required this.line, required this.onQty});

  final String keyName;
  final RabLine line;
  final ValueChanged<int> onQty;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final step = line.unit == 'meter' && line.step > 1 ? line.step : 1;
    return Container(
      height: 40,
      decoration: BoxDecoration(color: t.surfaceMuted, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: Key('minus-$keyName'),
            tooltip: 'Kurangi',
            visualDensity: VisualDensity.compact,
            onPressed: () => onQty(line.quantity - step),
            icon: Icon(line.quantity <= step ? Icons.delete_outline : Icons.remove, size: 18, color: t.primaryText),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 36),
            child: Text(
              formatNumber(line.quantity),
              textAlign: TextAlign.center,
              style: AppFonts.mono(size: 15, weight: FontWeight.w600, color: t.text),
            ),
          ),
          IconButton(
            key: Key('plus-$keyName'),
            tooltip: 'Tambah',
            visualDensity: VisualDensity.compact,
            onPressed: () => onQty(line.quantity + step),
            icon: Icon(Icons.add, size: 18, color: t.primaryText),
          ),
        ],
      ),
    );
  }
}
