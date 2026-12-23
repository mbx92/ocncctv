import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import 'rab_detail_data.dart';
import 'rab_dialogs.dart';

// ---------------------------------------------------------------------------
// Pilih item dari katalog supplier, stok gudang, atau master jasa (dipakai T1 & item tambahan proyek).

/// Dialog pilih item; mengembalikan daftar baris baru, atau null bila batal.
Future<List<RabLine>?> pickItems(BuildContext context, {required String title, required List<RabLine> lines}) {
  var draft = lines;
  return showDialog<List<RabLine>>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setLocal) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 520,
          height: 560,
          child: ItemPicker(lines: draft, onChanged: (l) => setLocal(() => draft = l)),
        ),
        actions: [
          OutlinedButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Batal')),
          FilledButton(
            key: const Key('pick-done'),
            onPressed: () => Navigator.pop(dialogContext, draft),
            child: const Text('Selesai'),
          ),
        ],
      ),
    ),
  );
}

enum _Source {
  catalog('Katalog'),
  stock('Stok'),
  service('Jasa');

  const _Source(this.label);

  final String label;
}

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
    ref.watch(pricingProvider); // muat lebih awal untuk harga jual otomatis
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedTabs<_Source>(
            values: _Source.values,
            value: _source,
            label: (s) => s.label,
            keyPrefix: 'pick-src',
            onChanged: (s) => setState(() => _source = s),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('pick-search'),
          controller: _search,
          onChanged: _onQuery,
          decoration: InputDecoration(
            hintText: switch (_source) {
              _Source.catalog => 'Kode atau nama barang',
              _Source.stock => 'Nama barang stok',
              _Source.service => 'Nama jasa',
            },
            prefixIcon: const Icon(HeroiconsOutline.magnifyingGlass, size: 18),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Hapus pencarian',
                    icon: const Icon(HeroiconsOutline.xMark, size: 18),
                    onPressed: () {
                      _search.clear();
                      _onQuery('');
                    },
                  ),
          ),
        ),
        if (_source == _Source.catalog) ...[
          const SizedBox(height: 12),
          _SheetDropdown(value: _sheetKey, onChanged: (v) => setState(() => _sheetKey = v)),
        ],
        const SizedBox(height: 4),
        switch (_source) {
          _Source.catalog => _catalogResults(),
          _Source.stock => _stockResults(),
          _Source.service => _serviceResults(),
        },
      ],
    );
  }

  Widget _catalogResults() {
    if (_sheetKey.isEmpty && _catalogQuery.trim().length < 2) {
      return const _Hint(
        icon: HeroiconsOutline.documentMagnifyingGlass,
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
          title: item.name,
          subtitle: [
            if (item.brand.isNotEmpty) item.brand,
            if (item.code.isNotEmpty) item.code,
            if (item.isCable) '1 roll ${item.metersPerRoll} m',
          ].join(', '),
          price: item.isCable ? '${formatIDR(sale)} per meter' : formatIDR(sale),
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
          title: item.name,
          subtitle: item.stock > 0 ? 'Stok ${formatNumber(item.stock)} ${item.unit}' : 'Stok habis',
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
        padding: const EdgeInsets.only(top: 12),
        child: OutlinedButton.icon(
          key: const Key('pick-custom-service'),
          onPressed: () async {
            final r = await showLineDialog(context);
            if (r?.line != null) _emit([..._l, r!.line!]);
          },
          icon: const Icon(HeroiconsOutline.pencilSquare, size: 18),
          label: const Text('Ketik jasa lain'),
        ),
      ),
      build: (item) {
        final i = indexOfService(widget.lines, item);
        return _PickCard(
          keyName: 'svc-${item.id}',
          title: item.name,
          subtitle: 'Per ${item.unit}',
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
      AsyncValue(:final value?) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (value.isEmpty) _Hint(icon: HeroiconsOutline.magnifyingGlass, text: empty),
          for (final item in value) build(item),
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
    return AppSelect<String>(
      key: const Key('pick-sheet'),
      value: value,
      prefixIcon: HeroiconsOutline.tag,
      options: [const SelectOption('', 'Semua merek'), for (final s in sheets) SelectOption(s.key, s.label)],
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

/// Baris item: tombol tambah, atau stepper qty bila sudah ada di daftar.
class _PickCard extends StatelessWidget {
  const _PickCard({
    required this.keyName,
    required this.title,
    required this.subtitle,
    required this.price,
    required this.line,
    required this.onAdd,
    required this.onQty,
    this.subtitleColor,
  });

  final String keyName;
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
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(weight: FontWeight.w600, color: t.text),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.sans(size: 12, color: subtitleColor ?? t.textMuted, height: 1.4),
                  ),
                Text(
                  price,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(size: 12, weight: FontWeight.w600, color: t.text, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (l == null)
            OutlinedButton(
              key: Key('add-$keyName'),
              onPressed: onAdd,
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48), padding: EdgeInsets.zero),
              child: Icon(HeroiconsOutline.plus, size: 18, semanticLabel: 'Tambah $title'),
            )
          else
            QtyStepper(
              width: 136,
              minusKey: Key('minus-$keyName'),
              plusKey: Key('plus-$keyName'),
              removes: l.quantity <= lineStep(l),
              onMinus: () => onQty(l.quantity - lineStep(l)),
              onPlus: () => onQty(l.quantity + lineStep(l)),
              child: Text(
                formatNumber(l.quantity),
                style: AppFonts.sans(weight: FontWeight.w600, color: t.text),
              ),
            ),
        ],
      ),
    );
  }
}

/// Kabel per meter bertambah satu roll sekali ketuk, lainnya satu.
int lineStep(RabLine l) => l.unit == 'meter' && l.step > 1 ? l.step : 1;
