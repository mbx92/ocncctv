import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/providers.dart';
import '../rab/rab_detail_data.dart' show ShareLink;
import '../sales/sales_data.dart' show PayMethod;

int _int(Object? v) => (v is num) ? v.round() : (num.tryParse('${v ?? ''}')?.round() ?? 0);

String? _str(Object? v) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? null : s;
}

/// Kwitansi aktif yang menempel di DP atau penjualan: `{id, number}`.
class ReceiptRef {
  const ReceiptRef({required this.id, required this.number});

  static ReceiptRef? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = _int(j['id']);
    final number = _str(j['number']);
    return id > 0 && number != null ? ReceiptRef(id: id, number: number) : null;
  }

  final int id;
  final String number;
}

/// Satu catatan uang muka proyek (`downPayments` di `GET /api/products/:id`).
class DownPayment {
  const DownPayment({
    this.id,
    required this.date,
    required this.amount,
    required this.method,
    this.notes,
    this.receipt,
  });

  factory DownPayment.fromJson(Map<String, dynamic> j) => DownPayment(
    id: _int(j['id']) > 0 ? _int(j['id']) : null,
    date: parseYmd(j['date']) ?? DateTime.now(),
    amount: _int(j['amount']),
    method: PayMethod.parse(j['method']) ?? PayMethod.transfer,
    notes: _str(j['notes']),
    receipt: ReceiptRef.fromJson(j['receipt']),
  );

  /// Kosong untuk DP yang belum disimpan.
  final int? id;
  final DateTime date;
  final int amount;
  final PayMethod method;
  final String? notes;
  final ReceiptRef? receipt;

  Map<String, dynamic> toJson() => {
    'id': ?id,
    'date': toYmd(date),
    'amount': amount,
    'method': method.name,
    'notes': notes ?? '',
  };
}

/// Body `PUT /api/products/:id/down-payments`. `matchById` membuat server mencocokkan per id,
/// jadi kwitansi DP lama tidak bergeser ke DP lain.
Map<String, dynamic> downPaymentsBody(List<DownPayment> list) => {
  'matchById': true,
  'downPayments': [for (final dp in list) dp.toJson()],
};

class ReceiptRepository {
  ReceiptRepository(this.api);

  final ApiClient api;

  /// Simpan seluruh daftar DP. DP baru otomatis mendapat kwitansi; DP yang hilang dibatalkan kwitansinya.
  Future<List<DownPayment>> saveDownPayments(int productId, List<DownPayment> list) async {
    final j = await api.put<Map<String, dynamic>>(
      '/api/products/$productId/down-payments',
      body: downPaymentsBody(list),
    );
    return [
      for (final r in (j['downPayments'] as List? ?? const []).whereType<Map<String, dynamic>>())
        DownPayment.fromJson(r),
    ];
  }

  /// Terbitkan kwitansi untuk DP lama yang belum punya.
  Future<ReceiptRef?> issueForDownPayment(int productId, int downPaymentId) async {
    final j = await api.post<Map<String, dynamic>>('/api/products/$productId/down-payments/$downPaymentId/receipt');
    return ReceiptRef.fromJson(j['receipt'] ?? j);
  }

  Future<ShareLink> share(int receiptId) async {
    final j = await api.post<Map<String, dynamic>>('/api/receipts/$receiptId/share', body: const {});
    return ShareLink(path: '${j['path']}', expiresAt: DateTime.tryParse('${j['expiresAt'] ?? ''}')?.toLocal());
  }
}

final receiptRepositoryProvider = Provider<ReceiptRepository>((ref) => ReceiptRepository(ref.watch(apiClientProvider)));
