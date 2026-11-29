import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/providers.dart';
import '../rab/rab_detail_data.dart' show CatalogSheet;

int _int(Object? v) => (v is num) ? v.round() : (num.tryParse('${v ?? ''}')?.round() ?? 0);
int? _intOrNull(Object? v) => v == null ? null : (v is num ? v.round() : num.tryParse('$v')?.round());

/// `GET /api/catalog`
class CatalogMeta {
  const CatalogMeta({required this.supplierName, required this.sheets, required this.lastSyncedAt});

  factory CatalogMeta.fromJson(Map<String, dynamic> j) => CatalogMeta(
    supplierName: '${j['supplierName'] ?? 'Supplier'}',
    sheets: [
      for (final s in (j['sheets'] as List? ?? const []).whereType<Map<String, dynamic>>())
        CatalogSheet('${s['key']}', '${s['label']}'),
    ],
    lastSyncedAt: DateTime.tryParse('${j['lastSyncedAt'] ?? ''}'),
  );

  final String supplierName;
  final List<CatalogSheet> sheets;
  final DateTime? lastSyncedAt;
}

/// Satu baris daftar harga (`GET /api/catalog/:sheetKey/items`).
class CatalogEntry {
  const CatalogEntry({
    required this.ref,
    required this.code,
    required this.name,
    required this.category,
    required this.unit,
    required this.supplierPrice,
    this.lastPrice,
    this.metersPerRoll,
    this.lastSyncedAt,
  });

  factory CatalogEntry.fromJson(Map<String, dynamic> j) {
    final per = _intOrNull(j['metersPerRoll']);
    return CatalogEntry(
      ref: '${j['ref'] ?? j['id'] ?? j['code'] ?? ''}',
      code: '${j['code'] ?? ''}',
      name: '${j['name'] ?? ''}',
      category: '${j['category'] ?? ''}'.trim(),
      unit: '${j['unit'] ?? 'pcs'}',
      supplierPrice: _int(j['supplierPrice']),
      lastPrice: _intOrNull(j['lastPrice']),
      metersPerRoll: per != null && per > 1 ? per : null,
      lastSyncedAt: DateTime.tryParse('${j['lastSyncedAt'] ?? ''}'),
    );
  }

  final String ref;
  final String code;
  final String name;
  final String category;
  final String unit;
  final int supplierPrice;
  final int? lastPrice;
  final int? metersPerRoll;
  final DateTime? lastSyncedAt;

  bool get priceUp => lastPrice != null && supplierPrice > lastPrice!;
  bool get priceDown => lastPrice != null && supplierPrice < lastPrice!;
}

class CatalogPage {
  const CatalogPage({required this.items, required this.fromSheets});

  final List<CatalogEntry> items;

  /// true = data langsung dari Google Sheets (belum disimpan di database).
  final bool fromSheets;
}

class CatalogRepository {
  CatalogRepository(this.api);

  final ApiClient api;

  Future<CatalogMeta> meta() async => CatalogMeta.fromJson(await api.get<Map<String, dynamic>>('/api/catalog'));

  Future<CatalogPage> items(String sheetKey, String q) async {
    final j = await api.get<Map<String, dynamic>>('/api/catalog/$sheetKey/items', query: {'q': q.trim()});
    return CatalogPage(
      items: [
        for (final r in (j['items'] as List? ?? const []).whereType<Map<String, dynamic>>()) CatalogEntry.fromJson(r),
      ],
      fromSheets: j['source'] == 'remote',
    );
  }

  /// Admin: tarik semua brand dari Google Sheets. Mengembalikan pesan server.
  Future<String> sync() async {
    try {
      // Sync semua brand bisa beberapa menit.
      final res = await api.dio.post<Map<String, dynamic>>(
        '/api/catalog/sync',
        options: Options(receiveTimeout: const Duration(minutes: 6)),
      );
      return '${res.data?['message'] ?? 'Sync selesai.'}';
    } on DioException catch (e) {
      throw ApiClient.toApiException(e);
    }
  }
}

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) => CatalogRepository(ref.watch(apiClientProvider)));

final catalogMetaProvider = FutureProvider.autoDispose<CatalogMeta>(
  (ref) => ref.watch(catalogRepositoryProvider).meta(),
);

final catalogPageProvider = FutureProvider.autoDispose.family<CatalogPage, ({String sheet, String q})>(
  (ref, a) => ref.watch(catalogRepositoryProvider).items(a.sheet, a.q),
);
