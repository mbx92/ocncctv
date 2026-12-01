import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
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
    final t = context.tokens;
    final meta = ref.watch(catalogMetaProvider);
    final isAdmin = ref.watch(authControllerProvider).value?.isAdmin ?? false;
    final sheets = meta.value?.sheets ?? const [];
    final sheet = _sheet ?? (sheets.isEmpty ? null : sheets.first.key);
    final synced = meta.value?.lastSyncedAt;
    final page = sheet == null ? null : ref.watch(catalogPageProvider((sheet: sheet, q: _query)));
    final compact = MediaQuery.sizeOf(context).width < 1000;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Katalog Supplier',
          subtitle: [
            meta.value?.supplierName ?? 'Harga beli supplier',
            synced == null ? 'belum pernah sync' : 'sync ${formatDateTime(synced)}',
          ].join(' · '),
          actions: [
            if (!compact)
              SizedBox(
                width: 280,
                child: TextField(
                  key: const Key('catalog-search'),
                  onChanged: _onSearch,
                  decoration: const InputDecoration(
                    hintText: 'Kode, nama, jenis…',
                    prefixIcon: Icon(Icons.search, size: 18),
                  ),
                ),
              ),
            IconButton(
              key: const Key('catalog-refresh'),
              tooltip: 'Muat ulang',
              onPressed: () {
                ref.invalidate(catalogMetaProvider);
                ref.invalidate(catalogPageProvider);
              },
              icon: const Icon(Icons.refresh),
            ),
            if (isAdmin)
              FilledButton.icon(
                key: const Key('catalog-sync'),
                onPressed: _syncing ? null : _sync,
                icon: _syncing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Palette.white),
                      )
                    : const Icon(Icons.cloud_download_outlined, size: 18),
                label: Text(_syncing ? 'Sync…' : 'Sync'),
              ),
          ],
        ),
        if (compact)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
            child: TextField(
              key: const Key('catalog-search'),
              onChanged: _onSearch,
              decoration: const InputDecoration(
                hintText: 'Kode, nama, jenis…',
                prefixIcon: Icon(Icons.search, size: 18),
              ),
            ),
          ),
        if (sheets.isNotEmpty)
          SizedBox(
            height: 64,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 14),
              children: [
                for (final s in sheets) ...[
                  PillChip(
                    key: Key('catalog-sheet-${s.key}'),
                    label: s.label,
                    selected: s.key == sheet,
                    onTap: () => setState(() => _sheet = s.key),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            child: switch (meta) {
              AsyncValue(:final error?) when meta.value == null => ErrorView(
                error: error,
                onRetry: () => ref.invalidate(catalogMetaProvider),
              ),
              AsyncValue(hasValue: true) when sheets.isEmpty => Center(
                child: Text(
                  'Belum ada brand katalog. Atur SUPPLIER_CATALOG_SPREADSHEET_ID di server.',
                  style: AppFonts.sans(size: 14, color: t.textMuted),
                ),
              ),
              AsyncValue(hasValue: true) => switch (page) {
                AsyncValue(:final error?) when page.value == null => ErrorView(
                  error: error,
                  onRetry: () => ref.invalidate(catalogPageProvider),
                ),
                AsyncValue(:final value?) => _CatalogTable(
                  page: value,
                  label: sheets.firstWhere((s) => s.key == sheet).label,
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
  const _CatalogTable({
    required this.page,
    required this.label,
    required this.compact,
    required this.isAdmin,
    required this.searching,
  });

  final CatalogPage page;
  final String label;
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
    final head = AppFonts.sans(size: 12, weight: FontWeight.w600, color: t.textMuted);

    return Panel(
      padding: EdgeInsets.zero,
      fill: true,
      title: 'Daftar harga — $label',
      trailing: Text(
        '${items.length} item${page.fromSheets ? ' · langsung dari Sheets' : ''}',
        style: AppFonts.sans(size: 12, color: t.textMuted),
      ),
      child: items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  searching
                      ? 'Tidak ada item yang cocok.'
                      : isAdmin
                      ? 'Belum ada item. Tekan Sync untuk mengisi dari Google Sheets.'
                      : 'Belum ada item. Minta admin menjalankan sync katalog.',
                  textAlign: TextAlign.center,
                  style: AppFonts.sans(size: 14, color: t.textMuted),
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: t.surfaceMuted,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
                      SizedBox(width: 150, child: Text(t.label('Kode'), style: head)),
                      Expanded(child: Text(t.label('Nama item'), style: head)),
                      if (!compact) SizedBox(width: 170, child: Text(t.label('Jenis'), style: head)),
                      if (!compact)
                        SizedBox(
                          width: 140,
                          child: Text(t.label('Sebelumnya'), textAlign: TextAlign.right, style: head),
                        ),
                      SizedBox(
                        width: 150,
                        child: Text(t.label('Harga supplier'), textAlign: TextAlign.right, style: head),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                Expanded(
                  child: ListView.separated(
                    key: const Key('catalog-list'),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (context, i) {
                      final e = items[i];
                      return InkWell(
                        key: ValueKey('catalog-${e.ref}'),
                        onTap: () => _copy(context, e),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 150,
                                child: Text(e.code, maxLines: 2, style: AppFonts.mono(size: 12, color: t.primaryText)),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(e.name, style: AppFonts.sans(size: 14, color: t.text)),
                                    if (compact && e.category.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      StatusBadge(e.category, tone: Tone.gray),
                                    ],
                                  ],
                                ),
                              ),
                              if (!compact)
                                SizedBox(
                                  width: 170,
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: e.category.isEmpty
                                        ? const SizedBox.shrink()
                                        : StatusBadge(e.category, tone: Tone.gray),
                                  ),
                                ),
                              if (!compact)
                                SizedBox(
                                  width: 140,
                                  child: Text(
                                    e.lastPrice == null ? '—' : formatIDR(e.lastPrice),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.right,
                                    style: AppFonts.mono(size: 13, color: t.textMuted),
                                  ),
                                ),
                              SizedBox(
                                width: 150,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerRight,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (e.priceUp || e.priceDown)
                                            Padding(
                                              padding: const EdgeInsets.only(right: 4),
                                              child: Icon(
                                                e.priceUp ? Icons.arrow_upward : Icons.arrow_downward,
                                                size: 14,
                                                color: e.priceUp ? Palette.red600 : Palette.teal600,
                                              ),
                                            ),
                                          Text(
                                            formatIDR(e.supplierPrice),
                                            style: AppFonts.mono(size: 14, weight: FontWeight.w600, color: t.text),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (e.metersPerRoll != null)
                                      Text(
                                        '/roll · ${e.metersPerRoll} m',
                                        style: AppFonts.sans(size: 11, color: t.textMuted),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Text(
                    'Ketuk item untuk menyalin nama. Harga dipakai otomatis saat menambah item katalog ke RAB.',
                    style: AppFonts.sans(size: 12, color: t.textMuted),
                  ),
                ),
              ],
            ),
    );
  }
}
