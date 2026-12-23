import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart';
import '../../widgets/common.dart';
import '../auth/auth.dart';
import '../rab/rab_detail_data.dart' show errorText;
import 'catalog_data.dart';

/// Katalog supplier: harga beli per brand (sumber Google Sheets, sync tiap hari 06.00 WIB).
class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key});

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  String? _sheet;
  String _query = '';
  Timer? _debounce;
  bool _syncing = false;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearch(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _query = q.trim());
    });
  }

  Future<void> _sync() async {
    setState(() => _syncing = true);
    try {
      final msg = await ref.read(catalogRepositoryProvider).sync();
      ref.invalidate(catalogMetaProvider);
      ref.invalidate(catalogPageProvider);
      if (mounted) showMessage(context, msg);
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final meta = ref.watch(catalogMetaProvider);
    final isAdmin = ref.watch(authControllerProvider).value?.isAdmin ?? false;
    final sheets = meta.value?.sheets ?? const [];
    final sheet = _sheet ?? (sheets.isEmpty ? null : sheets.first.key);
    final synced = meta.value?.lastSyncedAt;
    final page = sheet == null ? null : ref.watch(catalogPageProvider((sheet: sheet, q: _query)));
    final compact = MediaQuery.sizeOf(context).width < 1000;

    final search = SearchBox(
      fieldKey: const Key('catalog-search'),
      width: compact ? null : 280,
      hint: 'Kode, nama, atau jenis',
      onChanged: _onSearch,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Katalog',
          subtitle: [
            meta.value?.supplierName ?? 'Harga beli supplier',
            synced == null ? 'belum pernah disinkronkan' : 'sinkron ${formatDateTime(synced)}',
          ].join(', '),
          actions: [
            RefreshButton(
              key: const Key('catalog-refresh'),
              onPressed: () {
                ref.invalidate(catalogMetaProvider);
                ref.invalidate(catalogPageProvider);
              },
            ),
            if (isAdmin)
              FilledButton.icon(
                key: const Key('catalog-sync'),
                onPressed: _syncing ? null : _sync,
                icon: const Icon(HeroiconsOutline.cloudArrowDown),
                label: Text(_syncing ? 'Menyinkronkan' : 'Sinkronkan'),
              ),
          ],
          bottom: sheets.isEmpty
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (compact) ...[search, const SizedBox(height: 12)],
                    Row(
                      children: [
                        Expanded(
                          child: TabStrip<String?>(
                            value: sheet,
                            onChanged: (v) => setState(() => _sheet = v),
                            items: [
                              for (final s in sheets)
                                TabItem(
                                  s.key,
                                  s.label,
                                  key: Key('catalog-sheet-${s.key}'),
                                  count: s.key == sheet ? page?.value?.items.length : null,
                                ),
                            ],
                          ),
                        ),
                        if (!compact) ...[const SizedBox(width: 16), search],
                      ],
                    ),
                  ],
                ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
            child: switch (meta) {
              AsyncValue(:final error?) when meta.value == null => ErrorView(
                error: error,
                onRetry: () => ref.invalidate(catalogMetaProvider),
              ),
              AsyncValue(hasValue: true) when sheets.isEmpty => const EmptyState(
                icon: HeroiconsOutline.listBullet,
                title: 'Belum ada merek di katalog',
                text: 'Sumber katalog diatur di server aplikasi.',
              ),
              AsyncValue(hasValue: true) => switch (page) {
                AsyncValue(:final error?) when page.value == null => ErrorView(
                  error: error,
                  onRetry: () => ref.invalidate(catalogPageProvider),
                ),
                AsyncValue(:final value?) => _CatalogTable(
                  page: value,
                  compact: compact,
                  isAdmin: isAdmin,
                  searching: _query.isNotEmpty,
                ),
                _ => const LoadingView(),
              },
              _ => const LoadingView(),
            },
          ),
        ),
      ],
    );
  }
}

class _CatalogTable extends StatelessWidget {
  const _CatalogTable({required this.page, required this.compact, required this.isAdmin, required this.searching});

  final CatalogPage page;
  final bool compact;
  final bool isAdmin;
  final bool searching;

  Future<void> _copy(BuildContext context, CatalogEntry e) async {
    await Clipboard.setData(ClipboardData(text: e.name));
    if (context.mounted) showMessage(context, 'Nama item disalin', info: true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final items = page.items;
    return AppTable(
      fill: true,
      cols: [
        const Col('Barang', flex: 3),
        const Col('Kode', flex: 1),
        if (!compact) const Col('Jenis', width: 170),
        if (!compact) const Col('Sebelumnya', width: 140, right: true),
        const Col('Harga beli', width: 170, right: true),
      ],
      empty: EmptyState(
        icon: HeroiconsOutline.magnifyingGlass,
        title: searching ? 'Tidak ada item yang cocok' : 'Belum ada item',
        text: searching
            ? 'Coba kata lain atau pilih merek lain.'
            : isAdmin
            ? 'Tekan Sinkronkan untuk mengisi dari Google Sheets.'
            : 'Minta admin menyinkronkan katalog.',
      ),
      footer: Text(
        '${items.length} item${page.fromSheets ? ', langsung dari Google Sheets' : ''}. Ketuk item untuk menyalin namanya.',
        style: AppFonts.sans(size: 12, color: t.textMuted),
      ),
      rows: [
        for (final e in items)
          TableLine(key: ValueKey('catalog-${e.ref}'), onTap: () => _copy(context, e), [
            CellTitle(
              e.name,
              subtitle: [
                if (compact && e.category.isNotEmpty) e.category,
                if (e.metersPerRoll != null) '1 roll berisi ${e.metersPerRoll} meter',
              ].join(', '),
            ),
            e.code,
            if (!compact) e.category,
            if (!compact) CellMoney(e.lastPrice == null ? '-' : formatIDR(e.lastPrice), strong: false),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                CellMoney('${formatIDR(e.supplierPrice)}${e.metersPerRoll == null ? '' : '/roll'}'),
                if (e.priceUp || e.priceDown)
                  Text(
                    '${e.priceUp ? 'Naik' : 'Turun'} '
                    '${formatPercent((e.supplierPrice - e.lastPrice!).abs() / (e.lastPrice == 0 ? 1 : e.lastPrice!) * 100)}',
                    style: AppFonts.sans(size: 12, color: e.priceUp ? Palette.red600 : Palette.green700),
                  ),
              ],
            ),
          ]),
      ],
    );
  }
}
