import 'package:flutter/material.dart' show DateTimeRange, DateUtils;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/providers.dart';
import '../../widgets/common.dart' show Tone;
import '../rab/rab_detail_data.dart' show ShareLink;
import '../receipts/receipt_data.dart' show ReceiptRef;

int _int(Object? v) => (v is num) ? v.round() : (num.tryParse('${v ?? ''}')?.round() ?? 0);

String? _str(Object? v) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? null : s;
}

enum PayMethod {
  transfer('Transfer'),
  cash('Tunai'),
  other('Lainnya');

  const PayMethod(this.label);

  final String label;

  static PayMethod? parse(Object? raw) => switch ('$raw') {
    'transfer' => PayMethod.transfer,
    'cash' => PayMethod.cash,
    'other' || 'marketplace' => PayMethod.other,
    _ => null,
  };
}

/// Filter daftar: Semua, Belum bayar, Lunas.
enum SaleFilter {
  all('Semua'),
  unpaid('Belum bayar'),
  paid('Lunas');

  const SaleFilter(this.label);

  final String label;
}

/// Satu baris `GET /api/sales` (sudah termasuk DP, sisa, dan HPP dari server).
class Sale {
  const Sale({
    required this.id,
    required this.date,
    required this.productId,
    required this.title,
    required this.customerName,
    required this.invoiceNumber,
    required this.paid,
    required this.paymentMethod,
    required this.paidAt,
    required this.gross,
    required this.discount,
    required this.net,
    required this.downPayment,
    required this.due,
    required this.dueDate,
    required this.goodsCost,
    required this.paymentNotes,
    int? margin,
  }) : margin = margin ?? net - goodsCost;

  factory Sale.fromJson(Map<String, dynamic> j) => Sale(
    id: _int(j['id']),
    date: parseYmd(j['date']) ?? DateTime.now(),
    productId: j['productId'] == null ? null : _int(j['productId']),
    title: _str(j['productName']) ?? 'Penjualan',
    customerName: _str(j['customerName']),
    invoiceNumber: _str(j['invoiceNumber']),
    paid: j['paymentStatus'] != 'unpaid',
    paymentMethod: PayMethod.parse(j['paymentMethod']),
    paidAt: parseYmd(j['paidAt']),
    gross: _int(j['grossRevenue']),
    discount: _int(j['discountAmount']),
    net: _int(j['netRevenue']),
    downPayment: _int(j['downPaymentAmount']),
    due: _int(j['dueAmount']),
    dueDate: parseYmd(j['dueDate']),
    goodsCost: _int(j['totalHpp']),
    margin: j['netMargin'] == null ? null : _int(j['netMargin']),
    paymentNotes: _str(j['paymentNotes']),
  );

  final int id;
  final DateTime date;
  final int? productId;
  final String title;
  final String? customerName;
  final String? invoiceNumber;
  final bool paid;
  final PayMethod? paymentMethod;
  final DateTime? paidAt;

  /// Nilai sebelum diskon.
  final int gross;
  final int discount;

  /// Nilai penjualan (setelah diskon).
  final int net;
  final int downPayment;

  /// Nilai − DP (yang ditagihkan di invoice).
  final int due;
  final DateTime? dueDate;
  final int goodsCost;

  /// Nilai setelah diskon dan modal barang.
  final int margin;
  final String? paymentNotes;

  /// Yang masih harus dibayar pelanggan.
  int get remaining => paid ? 0 : due;

  /// Yang sudah masuk: lunas = semua, belum lunas = DP saja.
  int get received => paid ? net : downPayment;

  bool isLate([DateTime? now]) =>
      !paid && due > 0 && dueDate != null && dueDate!.isBefore(DateUtils.dateOnly(now ?? DateTime.now()));

  Tone get tone => paid
      ? Tone.green
      : isLate()
      ? Tone.red
      : downPayment > 0
      ? Tone.sky
      : Tone.amber;
  String get statusLabel => paid
      ? 'Lunas'
      : isLate()
      ? 'Terlambat'
      : downPayment > 0
      ? 'DP masuk'
      : 'Belum bayar';

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return title.toLowerCase().contains(q) ||
        (customerName?.toLowerCase().contains(q) ?? false) ||
        (invoiceNumber?.toLowerCase().contains(q) ?? false);
  }

  bool accepts(SaleFilter f) => switch (f) {
    SaleFilter.all => true,
    SaleFilter.unpaid => !paid,
    SaleFilter.paid => paid,
  };
}

class SalesTotals {
  const SalesTotals({
    required this.count,
    required this.gross,
    required this.net,
    required this.received,
    required this.outstanding,
    required this.margin,
    required this.unpaid,
    required this.late,
  });

  factory SalesTotals.of(List<Sale> rows) => SalesTotals(
    count: rows.length,
    gross: rows.fold(0, (s, r) => s + r.gross),
    net: rows.fold(0, (s, r) => s + r.net),
    received: rows.fold(0, (s, r) => s + r.received),
    outstanding: rows.fold(0, (s, r) => s + r.remaining),
    margin: rows.fold(0, (s, r) => s + r.margin),
    unpaid: rows.where((r) => r.remaining > 0).length,
    late: rows.where((r) => r.isLate()).length,
  );

  final int count;
  final int gross;
  final int net;
  final int received;
  final int outstanding;
  final int margin;
  final int unpaid;
  final int late;
}

// ---------------------------------------------------------------------------
// Invoice (`GET /api/sales/:id`)

class InvoiceItem {
  const InvoiceItem({
    required this.name,
    required this.service,
    required this.section,
    required this.quantity,
    required this.unit,
    required this.unitPrice,
    required this.amount,
    this.note,
  });

  factory InvoiceItem.fromJson(Map<String, dynamic> j) => InvoiceItem(
    name: '${j['name'] ?? ''}',
    service: j['lineType'] == 'service',
    section: '${j['section'] ?? 'other'}',
    quantity: _int(j['quantity']),
    unit: '${j['unit'] ?? ''}',
    unitPrice: _int(j['unitPrice']),
    amount: _int(j['amount']),
    note: _str(j['note']),
  );

  final String name;
  final bool service;
  final String section;
  final int quantity;
  final String unit;
  final int unitPrice;
  final int amount;

  /// Mis. "Qty RAB 12" bila qty aktual lebih kecil dari RAB.
  final String? note;

  /// Satuan untuk tabel resmi (sama dengan `itemUnit()` di web).
  String get unitLabel => unit.trim().isNotEmpty ? unit.trim() : (service ? 'ls' : 'pcs');

  String get qtyLabel => unit.isEmpty ? formatNumber(quantity) : '${formatNumber(quantity)} $unit';
}

class InvoiceSection {
  const InvoiceSection({required this.title, required this.items});

  final String? title;
  final List<InvoiceItem> items;
}

/// Teks surat untuk tampilan resmi (`invoice.official`, sudah diisi placeholder oleh server).
class InvoiceOfficial {
  const InvoiceOfficial({
    this.title = 'INVOICE',
    this.greeting = 'Dengan hormat,',
    this.intro = 'Bersama ini kami sampaikan tagihan sebagai berikut:',
    this.terms = const ['Harap dilunasi sesuai jumlah yang tercantum pada dokumen ini.'],
    this.closing = 'Demikian invoice ini kami sampaikan. Atas perhatian dan kerjasamanya, kami ucapkan terima kasih.',
    this.signOff = 'Hormat kami,',
    this.signer,
    this.signHint = '(tanda tangan / stempel)',
  });

  factory InvoiceOfficial.fromJson(Map<String, dynamic> j) {
    const d = InvoiceOfficial();
    final terms = [for (final t in (j['terms'] as List? ?? const [])) '$t'.trim()].where((t) => t.isNotEmpty).toList();
    return InvoiceOfficial(
      title: _str(j['title']) ?? d.title,
      greeting: _str(j['greeting']) ?? d.greeting,
      intro: _str(j['intro']) ?? d.intro,
      terms: terms.isEmpty ? d.terms : terms,
      closing: _str(j['closing']) ?? d.closing,
      signOff: _str(j['signOff']) ?? d.signOff,
      signer: _str(j['signer']),
      signHint: _str(j['signHint']) ?? d.signHint,
    );
  }

  final String title;
  final String greeting;
  final String intro;
  final List<String> terms;
  final String closing;
  final String signOff;
  final String? signer;
  final String signHint;
}

/// Kwitansi aktif proyek di invoice (`receipts`): uang muka lalu pelunasan.
class InvoiceReceipt {
  const InvoiceReceipt({required this.number, required this.dp, required this.date, required this.amount, this.id});

  factory InvoiceReceipt.fromJson(Map<String, dynamic> j) => InvoiceReceipt(
    number: '${j['number'] ?? ''}',
    dp: j['kind'] == 'dp',
    date: parseYmd(j['date']),
    amount: _int(j['amount']),
    id: j['id'] == null ? null : _int(j['id']),
  );

  /// Kosong bila kwitansinya tidak ditemukan di server.
  final int? id;
  final String number;
  final bool dp;
  final DateTime? date;
  final int amount;
}

class Invoice {
  const Invoice({
    required this.id,
    required this.invoiceNumber,
    required this.date,
    required this.title,
    required this.customerName,
    required this.paid,
    required this.paymentMethodLabel,
    required this.paidAt,
    required this.sections,
    required this.subtotal,
    required this.discount,
    required this.discountLabel,
    required this.downPayment,
    required this.dueDate,
    required this.total,
    required this.saleRecorded,
    required this.outOfSync,
    required this.businessName,
    required this.businessAddress,
    required this.businessPhone,
    required this.footer,
    this.official = const InvoiceOfficial(),
    this.notes,
    this.paymentStatusLabel,
    this.downPaymentLabel,
    this.settlementReceipt,
    this.receipts = const [],
    this.city = 'Denpasar',
  });

  factory Invoice.fromJson(Map<String, dynamic> j) {
    final business = j['business'] is Map ? j['business'] as Map : const {};
    final sections = <InvoiceSection>[
      for (final s in (j['sections'] as List? ?? const []).whereType<Map<String, dynamic>>())
        InvoiceSection(
          title: _str(s['title']),
          items: [
            for (final i in (s['items'] as List? ?? const []).whereType<Map<String, dynamic>>())
              InvoiceItem.fromJson(i),
          ],
        ),
    ];
    return Invoice(
      id: _int(j['id']),
      invoiceNumber: _str(j['invoiceNumber']) ?? '-',
      date: parseYmd(j['date']) ?? DateTime.now(),
      title: _str(j['title']),
      customerName: _str(j['customerName']) ?? '-',
      paid: j['paymentStatus'] == 'paid',
      paymentMethodLabel: _str(j['paymentMethodLabel']),
      paidAt: parseYmd(j['paidAt']),
      sections: sections.isNotEmpty
          ? sections
          : [
              InvoiceSection(
                title: null,
                items: [
                  for (final i in (j['items'] as List? ?? const []).whereType<Map<String, dynamic>>())
                    InvoiceItem.fromJson(i),
                ],
              ),
            ],
      subtotal: _int(j['subtotal']),
      discount: _int(j['discount']),
      discountLabel: _str(j['discountLabel']) ?? 'Diskon',
      downPayment: _int(j['downPayment']),
      dueDate: parseYmd(j['dueDate']),
      total: _int(j['total']),
      saleRecorded: _int(j['saleRecorded']),
      outOfSync: j['saleOutOfSync'] == true,
      businessName: '${business['name'] ?? 'OCN'}',
      businessAddress: _str(business['address']),
      businessPhone: _str(business['phone']),
      footer: _str(business['footer']),
      official: j['official'] is Map<String, dynamic>
          ? InvoiceOfficial.fromJson(j['official'] as Map<String, dynamic>)
          : const InvoiceOfficial(),
      notes: _str(j['notes']),
      paymentStatusLabel: _str(j['paymentStatusLabel']),
      downPaymentLabel: _str(j['downPaymentLabel']),
      settlementReceipt: ReceiptRef.fromJson(j['settlementReceipt']),
      receipts: [
        for (final r in (j['receipts'] as List? ?? const []).whereType<Map<String, dynamic>>())
          InvoiceReceipt.fromJson(r),
      ],
      city: _str(j['city']) ?? 'Denpasar',
    );
  }

  final int id;
  final String invoiceNumber;
  final DateTime date;
  final String? title;
  final String customerName;
  final bool paid;
  final String? paymentMethodLabel;
  final DateTime? paidAt;
  final List<InvoiceSection> sections;
  final int subtotal;
  final int discount;
  final String discountLabel;
  final int downPayment;
  final DateTime? dueDate;

  /// Yang ditagihkan: subtotal − diskon − DP.
  final int total;
  final int saleRecorded;

  /// Nilai penjualan tercatat ≠ jumlah item proyek sekarang (item proyek diubah setelah penjualan dicatat).
  final bool outOfSync;
  final String businessName;
  final String? businessAddress;
  final String? businessPhone;
  final String? footer;
  final InvoiceOfficial official;
  final String? notes;

  /// "Lunas" / "Belum lunas" dari server.
  final String? paymentStatusLabel;
  final String? downPaymentLabel;

  /// Kwitansi pelunasan aktif (ada bila invoice lunas).
  final ReceiptRef? settlementReceipt;

  /// Kwitansi aktif (DP lalu pelunasan) untuk blok "Kwitansi terkait".
  final List<InvoiceReceipt> receipts;

  /// Kota di tanda tangan (Pengaturan → kota pada kwitansi).
  final String city;

  List<InvoiceItem> get items => [for (final s in sections) ...s.items];
  int get goods => items.where((i) => !i.service).fold(0, (s, i) => s + i.amount);
  int get services => items.where((i) => i.service).fold(0, (s, i) => s + i.amount);
}

// ---------------------------------------------------------------------------

class SaleRepository {
  SaleRepository(this.api);

  final ApiClient api;

  Future<List<Sale>> list(DateTimeRange range) async {
    final j = await api.get<List<dynamic>>(
      '/api/sales',
      query: {'dateFrom': toYmd(range.start), 'dateTo': toYmd(range.end)},
    );
    return [for (final r in j.whereType<Map<String, dynamic>>()) Sale.fromJson(r)];
  }

  /// Penjualan milik satu proyek (maks. satu), tanpa batas tanggal.
  Future<Sale?> forProject(int productId) async {
    final j = await api.get<List<dynamic>>('/api/sales', query: {'productId': productId});
    return j.whereType<Map<String, dynamic>>().map(Sale.fromJson).firstOrNull;
  }

  Future<Invoice> invoice(int id) async => Invoice.fromJson(await api.get<Map<String, dynamic>>('/api/sales/$id'));

  /// K9: tandai lunas / belum bayar.
  Future<void> recordPayment(
    int id, {
    required bool paid,
    DateTime? paidAt,
    PayMethod? method,
    String? notes,
    int? discount,
    DateTime? dueDate,
  }) => api.put<Object?>(
    '/api/sales/$id/payment',
    body: {
      'paymentStatus': paid ? 'paid' : 'unpaid',
      if (paid) 'paymentMethod': (method ?? PayMethod.transfer).name,
      if (paid && paidAt != null) 'paidAt': toYmd(paidAt),
      if (!paid && dueDate != null) 'dueDate': toYmd(dueDate),
      'paymentNotes': ?notes,
      if (discount != null) ...{'discountKind': 'amount', 'discountAmount': discount},
    },
  );

  Future<int> create({
    required int productId,
    required DateTime date,
    required int price,
    required String customerName,
    required bool paid,
    PayMethod? method,
    DateTime? dueDate,
    String notes = '',
  }) async {
    final j = await api.post<Map<String, dynamic>>(
      '/api/sales',
      body: {
        'date': toYmd(date),
        'productId': productId,
        'salePricePerUnit': price,
        'customerName': customerName,
        'channel': 'direct',
        'notes': notes,
        'paymentStatus': paid ? 'paid' : 'unpaid',
        if (paid) 'paymentMethod': (method ?? PayMethod.transfer).name,
        if (paid) 'paidAt': toYmd(date),
        if (!paid && dueDate != null) 'dueDate': toYmd(dueDate),
      },
    );
    return _int(j['id']);
  }

  Future<void> delete(int id) => api.delete<Object?>('/api/sales/$id');

  Future<void> resync(int id) => api.post<Object?>('/api/sales/$id/resync');
  Future<void> keepInvoice(int id) => api.post<Object?>('/api/sales/$id/keep-invoice');

  Future<ShareLink> share(int id) async {
    final j = await api.post<Map<String, dynamic>>('/api/sales/$id/share', body: const {});
    return ShareLink(path: '${j['path']}', expiresAt: DateTime.tryParse('${j['expiresAt'] ?? ''}')?.toLocal());
  }
}

final saleRepositoryProvider = Provider<SaleRepository>((ref) => SaleRepository(ref.watch(apiClientProvider)));

/// Bulan yang ditampilkan di K8 (tanggal 1 bulan itu).
class SaleMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  void shift(int months) => state = DateTime(state.year, state.month + months);
}

final saleMonthProvider = NotifierProvider<SaleMonthNotifier, DateTime>(SaleMonthNotifier.new);

DateTimeRange monthRange(DateTime month) =>
    DateTimeRange(start: DateTime(month.year, month.month), end: DateTime(month.year, month.month + 1, 0));

final saleListProvider = FutureProvider.autoDispose<List<Sale>>(
  (ref) => ref.watch(saleRepositoryProvider).list(monthRange(ref.watch(saleMonthProvider))),
);

final saleForProjectProvider = FutureProvider.autoDispose.family<Sale?, int>(
  (ref, productId) => ref.watch(saleRepositoryProvider).forProject(productId),
);

final invoiceProvider = FutureProvider.autoDispose.family<Invoice, int>(
  (ref, id) => ref.watch(saleRepositoryProvider).invoice(id),
);

class SaleFilterNotifier extends Notifier<SaleFilter> {
  @override
  SaleFilter build() => SaleFilter.all;

  void set(SaleFilter f) => state = f;
}

final saleFilterProvider = NotifierProvider<SaleFilterNotifier, SaleFilter>(SaleFilterNotifier.new);

class SaleQuery extends Notifier<String> {
  @override
  String build() => '';

  void set(String q) => state = q;
}

final saleQueryProvider = NotifierProvider<SaleQuery, String>(SaleQuery.new);

const _monthsLong = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

/// → "November 2026"
String formatMonthYear(DateTime d) => '${_monthsLong[d.month - 1]} ${d.year}';
