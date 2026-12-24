import 'package:flutter/material.dart' show IconData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/providers.dart';
import '../../widgets/common.dart' show Tone;
import 'rab_data.dart';

/// Jenis baris RAB — sama dengan `rabLineTypeLabel` di web.
enum LineType {
  catalog('Barang', Tone.sky, HeroiconsOutline.videoCamera),
  product('Stok', Tone.teal, HeroiconsOutline.cube),
  service('Jasa', Tone.accent, HeroiconsOutline.wrenchScrewdriver);

  const LineType(this.label, this.tone, this.icon);

  final String label;
  final Tone tone;
  final IconData icon;

  static LineType parse(Object? raw) => switch ('$raw') {
    'service' => LineType.service,
    'product' => LineType.product,
    _ => LineType.catalog,
  };
}

int _int(Object? v) => (v is num) ? v.round() : (num.tryParse('${v ?? ''}')?.round() ?? 0);
int? _intOrNull(Object? v) {
  final n = v is num ? v.round() : num.tryParse('${v ?? ''}')?.round();
  return (n == null || n <= 0) ? null : n;
}

/// Satu baris penawaran. Field-nya mengikuti `parseRabLines` di server.
class RabLine {
  const RabLine({
    required this.lineType,
    required this.name,
    required this.unit,
    required this.quantity,
    required this.costPrice,
    required this.salePrice,
    this.catalogItemId,
    this.serviceId,
    this.packagingId,
    this.code = '',
    this.stockQuantity,
    this.step = 1,
  });

  factory RabLine.fromJson(Map<String, dynamic> j) {
    final type = LineType.parse(j['lineType']);
    final unit = '${j['unit'] ?? ''}'.trim();
    return RabLine(
      lineType: type,
      catalogItemId: _intOrNull(j['catalogItemId']),
      serviceId: _intOrNull(j['serviceId']),
      packagingId: _intOrNull(j['packagingId']),
      name: '${j['name'] ?? ''}',
      code: '${j['code'] ?? ''}',
      unit: unit.isEmpty ? (type == LineType.service ? 'titik' : 'pcs') : unit,
      quantity: _int(j['quantity']),
      costPrice: _int(j['costPrice']),
      salePrice: _int(j['salePrice']),
      stockQuantity: j['stockQuantity'] == null ? null : _int(j['stockQuantity']),
    );
  }

  final LineType lineType;
  final int? catalogItemId;
  final int? serviceId;
  final int? packagingId;
  final String name;
  final String code;
  final String unit;
  final int quantity;
  final int costPrice;
  final int salePrice;
  final int? stockQuantity;

  /// Langkah tombol +/− (kabel per meter naik per roll). Hanya di klien.
  final int step;

  int get amount => quantity * salePrice;
  int get cost => lineType == LineType.service ? 0 : quantity * costPrice;

  RabLine copyWith({String? name, String? unit, int? quantity, int? costPrice, int? salePrice}) => RabLine(
    lineType: lineType,
    catalogItemId: catalogItemId,
    serviceId: serviceId,
    packagingId: packagingId,
    name: name ?? this.name,
    code: code,
    unit: unit ?? this.unit,
    quantity: quantity ?? this.quantity,
    costPrice: costPrice ?? this.costPrice,
    salePrice: salePrice ?? this.salePrice,
    stockQuantity: stockQuantity,
    step: step,
  );

  Map<String, dynamic> toJson() => {
    'lineType': lineType.name,
    'catalogItemId': catalogItemId,
    'serviceId': serviceId,
    'packagingId': packagingId,
    'name': name,
    'code': code,
    'unit': unit,
    'quantity': quantity,
    'costPrice': lineType == LineType.service ? 0 : costPrice,
    'salePrice': salePrice,
  };
}

/// Harga lot "Consumable & Material" — `utils/consumableLot.js`.
const lotDefault = 50000;
const lotPresets = [50000, 100000, 150000];
const lotName = 'Consumable & Material';

int parseLotSale(Object? value, [int fallback = lotDefault]) {
  if (value == null || '$value'.isEmpty) return fallback;
  final n = value is num ? value : num.tryParse('$value');
  return n == null ? 0 : (n.round() < 0 ? 0 : n.round());
}

class RabDetail {
  const RabDetail({
    required this.id,
    required this.date,
    required this.customerName,
    required this.title,
    required this.notes,
    required this.status,
    required this.jobType,
    required this.lotSale,
    required this.lines,
    this.projectId,
    this.projectName,
  });

  factory RabDetail.fromJson(Map<String, dynamic> j) {
    final project = j['project'];
    return RabDetail(
      id: _int(j['id']),
      date: parseYmd(j['date']) ?? DateTime.now(),
      customerName: '${j['customerName'] ?? ''}',
      title: '${j['title'] ?? ''}',
      notes: '${j['notes'] ?? ''}',
      status: RabStatus.parse(j['status']),
      jobType: JobType.parse(j['jobType']),
      lotSale: parseLotSale(j['consumableLotSale']),
      lines: [for (final l in (j['lines'] as List? ?? const []).whereType<Map<String, dynamic>>()) RabLine.fromJson(l)],
      projectId: _intOrNull(j['projectId']) ?? (project is Map ? _intOrNull(project['id']) : null),
      projectName: project is Map ? '${project['name'] ?? ''}' : null,
    );
  }

  final int id;
  final DateTime date;
  final String customerName;
  final String title;
  final String notes;
  final RabStatus status;
  final JobType? jobType;
  final int lotSale;
  final List<RabLine> lines;
  final int? projectId;
  final String? projectName;

  /// Deal / Tidak deal tidak bisa diubah lagi (`rabIsLocked`).
  bool get locked => status == RabStatus.deal || status == RabStatus.lost;

  RabTotals get totals => RabTotals.of(lines, lotSale);

  RabDetail copyWith({
    DateTime? date,
    String? customerName,
    String? title,
    String? notes,
    RabStatus? status,
    JobType? jobType,
    int? lotSale,
    List<RabLine>? lines,
    int? projectId,
    String? projectName,
  }) => RabDetail(
    id: id,
    date: date ?? this.date,
    customerName: customerName ?? this.customerName,
    title: title ?? this.title,
    notes: notes ?? this.notes,
    status: status ?? this.status,
    jobType: jobType ?? this.jobType,
    lotSale: lotSale ?? this.lotSale,
    lines: lines ?? this.lines,
    projectId: projectId ?? this.projectId,
    projectName: projectName ?? this.projectName,
  );

  /// Body `PUT /api/custom-orders/:id` (header + baris sekaligus, seperti web).
  Map<String, dynamic> toSaveJson() => {
    'date': toYmd(date),
    'customerName': customerName,
    'title': title,
    'notes': notes,
    'jobType': jobType?.name,
    'consumableLotSale': lotSale,
    'lines': [for (final l in lines) l.toJson()],
  };
}

class RabTotals {
  const RabTotals({required this.goods, required this.lot, required this.cost});

  factory RabTotals.of(List<RabLine> lines, int lotSale) =>
      RabTotals(goods: lines.fold(0, (s, l) => s + l.amount), lot: lotSale, cost: lines.fold(0, (s, l) => s + l.cost));

  /// Jumlah baris barang + jasa (tanpa lot).
  final int goods;
  final int lot;
  final int cost;

  int get sale => goods + lot;
  int get margin => sale - cost;
  double get marginPercent => sale == 0 ? 0 : margin / sale * 100;
}

// ---------------------------------------------------------------------------
// Sumber item: katalog supplier, stok gudang, master jasa.

class PricingSettings {
  const PricingSettings({this.marginPercent = 40, this.rounding = 500});

  factory PricingSettings.fromJson(Map<String, dynamic> j) => PricingSettings(
    marginPercent: (j['defaultMarginPercent'] as num?)?.toDouble() ?? 40,
    rounding: (j['salePriceRounding'] as num?)?.round() ?? 500,
  );

  final double marginPercent;
  final int rounding;

  /// `suggestedSalePrice` di web: modal / (1 − margin), dibulatkan ke atas per langkah.
  int salePriceFor(int cost) {
    if (cost <= 0) return 0;
    final m = marginPercent.clamp(0, 95) / 100;
    final raw = (cost / (1 - m)).round();
    if (rounding <= 0) return raw;
    return (raw / rounding).ceil() * rounding;
  }
}

class CatalogSheet {
  const CatalogSheet(this.key, this.label);

  final String key;
  final String label;
}

class CatalogItem {
  const CatalogItem({
    required this.id,
    required this.code,
    required this.name,
    required this.unit,
    required this.supplierPrice,
    required this.brand,
    this.metersPerRoll,
    this.pricePerMeter,
  });

  factory CatalogItem.fromJson(Map<String, dynamic> j) {
    final label = '${j['sheetLabel'] ?? ''}'.trim();
    final per = _intOrNull(j['metersPerRoll']);
    return CatalogItem(
      id: _intOrNull(j['id']),
      code: '${j['code'] ?? ''}',
      name: '${j['name'] ?? ''}',
      unit: '${j['unit'] ?? 'pcs'}',
      supplierPrice: _int(j['supplierPrice']),
      brand: label.isEmpty ? '' : label.split(RegExp(r'[\s&/,]+')).first,
      metersPerRoll: per != null && per > 1 ? per : null,
      pricePerMeter: per != null && per > 1 ? _int(j['pricePerMeter']) : null,
    );
  }

  final int? id;
  final String code;
  final String name;
  final String unit;
  final int supplierPrice;
  final String brand;

  /// Kabel roll: dijual per meter (server sudah menghitung `metersPerRoll` & `pricePerMeter`).
  final int? metersPerRoll;
  final int? pricePerMeter;

  bool get isCable => metersPerRoll != null;
}

class StockItem {
  const StockItem({required this.id, required this.name, required this.unit, required this.price, required this.stock});

  factory StockItem.fromJson(Map<String, dynamic> j) => StockItem(
    id: _int(j['id']),
    name: '${j['name'] ?? ''}',
    unit: '${j['unit'] ?? 'pcs'}',
    price: _int(j['pricePerUnit']),
    stock: _int(j['stockQuantity']),
  );

  final int id;
  final String name;
  final String unit;
  final int price;
  final int stock;
}

class ServiceItem {
  const ServiceItem({required this.id, required this.name, required this.unit, required this.salePrice});

  factory ServiceItem.fromJson(Map<String, dynamic> j) => ServiceItem(
    id: _int(j['id']),
    name: '${j['name'] ?? ''}',
    unit: '${j['unit'] ?? 'titik'}',
    salePrice: _int(j['salePrice']),
  );

  final int id;
  final String name;
  final String unit;
  final int salePrice;
}

// ---------------------------------------------------------------------------
// Operasi baris (murni, mudah dites). Item yang sama digabung → qty bertambah.

int indexOfCatalog(List<RabLine> lines, CatalogItem item) => lines.indexWhere(
  (l) =>
      l.lineType == LineType.catalog &&
      ((item.id != null && l.catalogItemId == item.id) ||
          (item.id == null && item.code.isNotEmpty && l.code == item.code)),
);

int indexOfStock(List<RabLine> lines, StockItem item) =>
    lines.indexWhere((l) => l.lineType == LineType.product && l.packagingId == item.id);

int indexOfService(List<RabLine> lines, ServiceItem item) =>
    lines.indexWhere((l) => l.lineType == LineType.service && l.serviceId == item.id);

/// Baris baru dari katalog. Kabel roll masuk sebagai meter (1 roll), harga modal per meter.
RabLine catalogLine(CatalogItem item, PricingSettings pricing) {
  if (item.isCable) {
    return RabLine(
      lineType: LineType.catalog,
      catalogItemId: item.id,
      name: item.name,
      code: item.code,
      unit: 'meter',
      quantity: item.metersPerRoll!,
      costPrice: item.pricePerMeter!,
      salePrice: pricing.salePriceFor(item.pricePerMeter!),
      step: item.metersPerRoll!,
    );
  }
  return RabLine(
    lineType: LineType.catalog,
    catalogItemId: item.id,
    name: item.name,
    code: item.code,
    unit: item.unit.isEmpty ? 'pcs' : item.unit,
    quantity: 1,
    costPrice: item.supplierPrice,
    salePrice: pricing.salePriceFor(item.supplierPrice),
  );
}

RabLine stockLine(StockItem item, PricingSettings pricing) => RabLine(
  lineType: LineType.product,
  packagingId: item.id,
  name: item.name,
  unit: item.unit.isEmpty ? 'pcs' : item.unit,
  quantity: 1,
  costPrice: item.price,
  salePrice: pricing.salePriceFor(item.price),
  stockQuantity: item.stock,
);

RabLine serviceLine(ServiceItem item) => RabLine(
  lineType: LineType.service,
  serviceId: item.id,
  name: item.name,
  unit: item.unit.isEmpty ? 'titik' : item.unit,
  quantity: 1,
  costPrice: 0,
  salePrice: item.salePrice,
);

/// Tambah baris, atau naikkan qty bila item sudah ada (sama dengan editor web).
List<RabLine> addOrBump(List<RabLine> lines, int existing, RabLine fresh) {
  if (existing < 0) return [...lines, fresh];
  final l = lines[existing];
  final bump = l.unit == 'meter' && fresh.unit == 'meter' ? fresh.step : 1;
  return [for (final (i, x) in lines.indexed) i == existing ? x.copyWith(quantity: x.quantity + bump) : x];
}

/// Qty ≤ 0 menghapus baris.
List<RabLine> setQuantity(List<RabLine> lines, int index, int qty) => qty <= 0
    ? [
        for (final (i, x) in lines.indexed)
          if (i != index) x,
      ]
    : [for (final (i, x) in lines.indexed) i == index ? x.copyWith(quantity: qty) : x];

// ---------------------------------------------------------------------------
// Repository

class ShareLink {
  const ShareLink({required this.path, required this.expiresAt});

  final String path;
  final DateTime? expiresAt;

  String get token => path.split('/').last;
}

class RabRepository {
  RabRepository(this.api);

  final ApiClient api;

  Future<RabDetail> fetch(int id) async =>
      RabDetail.fromJson(await api.get<Map<String, dynamic>>('/api/custom-orders/$id'));

  Future<void> save(RabDetail d) => api.put<Object?>('/api/custom-orders/${d.id}', body: d.toSaveJson());

  Future<RabDetail> markSent(int id) async =>
      RabDetail.fromJson(await api.post<Map<String, dynamic>>('/api/custom-orders/$id/send'));

  Future<RabDetail> markDeal(int id) async =>
      RabDetail.fromJson(await api.post<Map<String, dynamic>>('/api/custom-orders/$id/deal'));

  Future<RabDetail> markLost(int id) async =>
      RabDetail.fromJson(await api.post<Map<String, dynamic>>('/api/custom-orders/$id/lost'));

  Future<ShareLink> share(int id) async {
    final j = await api.post<Map<String, dynamic>>('/api/custom-orders/$id/share', body: const {});
    return ShareLink(path: '${j['path']}', expiresAt: DateTime.tryParse('${j['expiresAt'] ?? ''}')?.toLocal());
  }

  Future<int> create({
    required DateTime date,
    required String customerName,
    required String title,
    required JobType jobType,
    String notes = '',
  }) async {
    final j = await api.post<Map<String, dynamic>>(
      '/api/custom-orders',
      body: {
        'date': toYmd(date),
        'customerName': customerName,
        'title': title,
        'jobType': jobType.name,
        'notes': notes,
        'lines': const [],
      },
    );
    return _int(j['id']);
  }

  Future<RabQuote> quote(int id) async =>
      RabQuote.fromJson(await api.get<Map<String, dynamic>>('/api/custom-orders/$id/quote'));

  Future<List<CatalogItem>> searchCatalog(String q, {String sheetKey = ''}) async {
    final j = await api.get<Map<String, dynamic>>(
      '/api/catalog/search',
      query: {'q': q, 'sheetKey': sheetKey, 'pageSize': 40},
    );
    return [
      for (final r in (j['items'] as List? ?? const []).whereType<Map<String, dynamic>>()) CatalogItem.fromJson(r),
    ];
  }

  Future<List<CatalogSheet>> catalogSheets() async {
    final j = await api.get<Map<String, dynamic>>('/api/catalog');
    return [
      for (final s in (j['sheets'] as List? ?? const []).whereType<Map<String, dynamic>>())
        CatalogSheet('${s['key']}', '${s['label']}'),
    ];
  }

  Future<List<StockItem>> stockItems() async {
    final j = await api.get<List<dynamic>>('/api/packaging');
    return [for (final r in j.whereType<Map<String, dynamic>>()) StockItem.fromJson(r)];
  }

  Future<List<ServiceItem>> services() async {
    final j = await api.get<List<dynamic>>('/api/services');
    return [for (final r in j.whereType<Map<String, dynamic>>()) ServiceItem.fromJson(r)];
  }

  Future<PricingSettings> pricing() async =>
      PricingSettings.fromJson(await api.get<Map<String, dynamic>>('/api/settings'));
}

final rabRepositoryProvider = Provider<RabRepository>((ref) => RabRepository(ref.watch(apiClientProvider)));

final pricingProvider = FutureProvider.autoDispose<PricingSettings>(
  (ref) => ref.watch(rabRepositoryProvider).pricing(),
);
final catalogSheetsProvider = FutureProvider.autoDispose<List<CatalogSheet>>(
  (ref) => ref.watch(rabRepositoryProvider).catalogSheets(),
);
final stockItemsProvider = FutureProvider.autoDispose<List<StockItem>>(
  (ref) => ref.watch(rabRepositoryProvider).stockItems(),
);
final servicesProvider = FutureProvider.autoDispose<List<ServiceItem>>(
  (ref) => ref.watch(rabRepositoryProvider).services(),
);

/// Pencarian katalog: minimal 2 huruf atau pilih merek (aturan server).
final catalogSearchProvider = FutureProvider.autoDispose.family<List<CatalogItem>, ({String q, String sheetKey})>((
  ref,
  args,
) async {
  if (args.sheetKey.isEmpty && args.q.trim().length < 2) return const [];
  return ref.watch(rabRepositoryProvider).searchCatalog(args.q.trim(), sheetKey: args.sheetKey);
});

// ---------------------------------------------------------------------------
// Penawaran untuk mode presentasi (T2) — `GET /api/custom-orders/:id/quote`.

class QuoteItem {
  const QuoteItem({
    required this.name,
    required this.lineType,
    required this.quantity,
    required this.unit,
    required this.amount,
    this.isLot = false,
  });

  factory QuoteItem.fromJson(Map<String, dynamic> j) => QuoteItem(
    name: '${j['name'] ?? ''}',
    lineType: LineType.parse(j['lineType']),
    quantity: _int(j['quantity']),
    unit: '${j['unit'] ?? ''}',
    amount: _int(j['amount']),
    isLot: j['section'] == 'lot',
  );

  final String name;
  final LineType lineType;
  final int quantity;
  final String unit;
  final int amount;
  final bool isLot;

  String get qtyLabel => unit.isEmpty ? formatNumber(quantity) : '${formatNumber(quantity)} $unit';
}

class RabQuote {
  const RabQuote({
    required this.quoteNumber,
    required this.date,
    required this.customerName,
    required this.title,
    required this.notes,
    required this.items,
    required this.total,
    required this.jobTypeLabel,
    required this.businessName,
    required this.footer,
  });

  factory RabQuote.fromJson(Map<String, dynamic> j) {
    final business = j['business'] is Map ? j['business'] as Map : const {};
    return RabQuote(
      quoteNumber: '${j['quoteNumber'] ?? ''}',
      date: parseYmd(j['date']) ?? DateTime.now(),
      customerName: '${j['customerName'] ?? ''}',
      title: '${j['title'] ?? ''}',
      notes: '${j['notes'] ?? ''}',
      items: [
        for (final r in (j['items'] as List? ?? const []).whereType<Map<String, dynamic>>()) QuoteItem.fromJson(r),
      ],
      total: _int(j['total']),
      jobTypeLabel: j['jobTypeLabel'] == null ? null : '${j['jobTypeLabel']}',
      businessName: '${business['name'] ?? 'OCN'}',
      footer: business['footer'] == null ? null : '${business['footer']}',
    );
  }

  final String quoteNumber;
  final DateTime date;
  final String customerName;
  final String title;
  final String notes;
  final List<QuoteItem> items;
  final int total;
  final String? jobTypeLabel;
  final String businessName;
  final String? footer;
}

final rabQuoteProvider = FutureProvider.autoDispose.family<RabQuote, int>(
  (ref, id) => ref.watch(rabRepositoryProvider).quote(id),
);

/// Membuka URL di luar aplikasi (browser / WhatsApp). Di-override di test.
final urlOpenerProvider = Provider<Future<bool> Function(Uri)>(
  (ref) =>
      (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

/// Pesan galat ramah dari exception apa pun.
String errorText(Object e) => e is ApiException ? e.message : 'Terjadi kesalahan: $e';
