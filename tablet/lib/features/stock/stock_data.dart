import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/providers.dart';
import '../../widgets/common.dart' show Tone;

int _int(Object? v) => (v is num) ? v.round() : (num.tryParse('${v ?? ''}')?.round() ?? 0);
String? _str(Object? v) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? null : s;
}

enum StockLevel {
  ok('Ada', Tone.green),
  low('Menipis', Tone.amber),
  empty('Habis', Tone.red);

  const StockLevel(this.label, this.tone);

  final String label;
  final Tone tone;

  static StockLevel parse(Object? raw) => switch ('$raw') {
    'low' => StockLevel.low,
    'empty' => StockLevel.empty,
    _ => StockLevel.ok,
  };

  /// Status dari jumlah (sama seperti `stockStatusFromQuantity` di server).
  static StockLevel of(int qty, int lowAt) => qty <= 0
      ? StockLevel.empty
      : qty <= lowAt
      ? StockLevel.low
      : StockLevel.ok;
}

/// Barang dagang di gudang (`GET /api/packaging`) — dijual ke pelanggan / dipakai di RAB.
class WarehouseItem {
  const WarehouseItem({
    required this.id,
    required this.name,
    required this.unit,
    required this.price,
    required this.stock,
    this.supplier,
    this.purchaseUnit,
    this.unitsPerPurchase = 1,
  });

  factory WarehouseItem.fromJson(Map<String, dynamic> j) => WarehouseItem(
    id: _int(j['id']),
    name: '${j['name'] ?? ''}',
    unit: '${j['unit'] ?? 'pcs'}',
    price: _int(j['pricePerUnit']),
    stock: _int(j['stockQuantity']),
    supplier: _str(j['supplier']),
    purchaseUnit: _str(j['purchaseUnit']),
    unitsPerPurchase: _int(j['unitsPerPurchase']).clamp(1, 1 << 30),
  );

  final int id;
  final String name;
  final String unit;
  final int price;
  final int stock;
  final String? supplier;
  final String? purchaseUnit;
  final int unitsPerPurchase;

  int get value => price * stock;

  /// Barang dagang tanpa ambang: habis = 0, menipis = ≤ 2.
  StockLevel get level => StockLevel.of(stock, 2);
}

/// Perlengkapan kerja (`GET /api/materials`) — habis pakai & konektor/suku cadang.
class Supply {
  const Supply({
    required this.id,
    required this.name,
    required this.type,
    required this.unit,
    required this.price,
    required this.stock,
    required this.lowAt,
    required this.level,
    this.supplier,
  });

  factory Supply.fromJson(Map<String, dynamic> j) => Supply(
    id: _int(j['id']),
    name: '${j['name'] ?? ''}',
    type: '${j['type'] ?? 'consumable'}',
    unit: '${j['unit'] ?? 'pcs'}',
    price: _int(j['pricePerUnit']),
    stock: _int(j['stockQuantity']),
    lowAt: _int(j['lowStockQuantity']),
    level: StockLevel.parse(j['stockStatus']),
    supplier: _str(j['supplier']),
  );

  final int id;
  final String name;
  final String type;
  final String unit;
  final int price;
  final int stock;
  final int lowAt;
  final StockLevel level;
  final String? supplier;

  String get typeLabel => switch (type) {
    'consumable' => 'Habis pakai',
    'part' => 'Konektor / suku cadang',
    'filament' => 'Filament',
    'resin' => 'Resin',
    _ => type,
  };

  int get value => price * stock;
}

class StockRepository {
  StockRepository(this.api);

  final ApiClient api;

  Future<List<WarehouseItem>> warehouse() async {
    final j = await api.get<List<dynamic>>('/api/packaging');
    return [for (final r in j.whereType<Map<String, dynamic>>()) WarehouseItem.fromJson(r)];
  }

  Future<List<Supply>> materials() async {
    final j = await api.get<List<dynamic>>('/api/materials');
    return [for (final r in j.whereType<Map<String, dynamic>>()) Supply.fromJson(r)];
  }

  /// Pakai (negatif) / tambah tanpa kas (positif).
  Future<void> adjustMaterial(int id, int delta) =>
      api.post<Object?>('/api/materials/$id/adjust-stock', body: {'delta': delta});
}

final stockRepositoryProvider = Provider<StockRepository>((ref) => StockRepository(ref.watch(apiClientProvider)));

final warehouseProvider = FutureProvider.autoDispose<List<WarehouseItem>>(
  (ref) => ref.watch(stockRepositoryProvider).warehouse(),
);

final materialsProvider = FutureProvider.autoDispose<List<Supply>>(
  (ref) => ref.watch(stockRepositoryProvider).materials(),
);
