import 'package:flutter_test/flutter_test.dart';
import 'package:ocn_tablet/features/sales/doc_model.dart';
import 'package:ocn_tablet/features/sales/sales_data.dart';

Invoice invoice({
  bool paid = false,
  int discount = 0,
  int dp = 0,
  List<Map<String, dynamic>> receipts = const [],
  Map<String, dynamic>? official,
}) => Invoice.fromJson({
  'id': 14,
  'invoiceNumber': 'INV-202612-0004',
  'date': '2026-12-01',
  'title': 'Pemasangan CCTV Villa',
  'customerName': 'Bapak Made',
  'paymentStatus': paid ? 'paid' : 'unpaid',
  'paymentStatusLabel': paid ? 'Lunas' : 'Belum lunas',
  'paymentMethodLabel': paid ? 'Transfer' : null,
  'paidAt': paid ? '2026-12-14' : null,
  'dueDate': paid ? null : '2026-12-08',
  'sections': [
    {
      'title': 'Item RAB',
      'items': [
        {
          'name': 'Kamera',
          'lineType': 'catalog',
          'quantity': 4,
          'unit': 'unit',
          'unitPrice': 1050000,
          'amount': 4200000,
        },
        {'name': 'Pasang', 'lineType': 'service', 'quantity': 4, 'unit': '', 'unitPrice': 250000, 'amount': 1000000},
      ],
    },
    {'title': 'Kosong', 'items': <Object>[]},
  ],
  'subtotal': 5200000,
  'discount': discount,
  'discountLabel': discount > 0 ? 'Diskon 5%' : null,
  'downPayment': dp,
  'total': 5200000 - discount - dp,
  'city': 'Denpasar',
  'receipts': receipts,
  'official':
      official ??
      {
        'title': 'Invoice',
        'terms': ['Transfer BCA 123'],
        'signer': 'Wayan',
      },
  'business': {
    'name': 'OCN Networks',
    'address': 'Jl. Contoh 12\nDenpasar',
    'phone': '0812',
    'footer': 'Terima kasih.',
  },
});

void main() {
  test('belum lunas: label, jatuh tempo, blok pembayaran, tanpa cap', () {
    final d = InvoiceDoc.from(invoice());
    expect(d.kindLabel, 'TAGIHAN');
    expect(d.badge, 'BELUM LUNAS');
    expect(d.paid, isFalse);
    expect(d.right, ('JATUH TEMPO', '8 Des 2026'));
    expect(d.leftTitle, 'PEMBAYARAN');
    expect(d.leftLines, ['Transfer BCA 123']);
    expect(d.totals, isEmpty);
    expect(d.boxLabel, 'TOTAL TAGIHAN');
    expect(d.grand, ('Total tagihan', 'Rp 5.200.000'));
    expect(d.terbilang, 'Lima juta dua ratus ribu rupiah');
    expect(d.contact, 'Jl. Contoh 12, Denpasar · 0812');
    expect(d.sections.map((s) => s.title), ['Item RAB']);
    expect(d.sections.single.items[1].qtyLabel, '4 ls');
  });

  test('diskon & satu kwitansi DP; dua kwitansi DP', () {
    final d = InvoiceDoc.from(
      invoice(
        discount: 200000,
        dp: 2000000,
        receipts: [
          {'number': 'KWT/2611/0007', 'kind': 'dp', 'date': '2026-11-20', 'amount': 2000000},
        ],
      ),
    );
    expect(d.totals, [
      ('Subtotal', '5.200.000'),
      ('Diskon 5%', '− 200.000'),
      ('Uang muka · KWT/2611/0007', '− 2.000.000'),
    ]);
    expect(d.boxLabel, 'SISA TAGIHAN');
    final two = InvoiceDoc.from(
      invoice(
        dp: 2,
        receipts: [
          {'number': 'A', 'kind': 'dp', 'date': '2026-11-01', 'amount': 1},
          {'number': 'B', 'kind': 'dp', 'date': '2026-11-02', 'amount': 1},
        ],
      ),
    );
    expect(two.totals.last.$1, 'Uang muka · 2 kwitansi');
    expect(InvoiceDoc.from(invoice(dp: 5)).totals.last.$1, 'Uang muka (DP)');
  });

  test('lunas: cap, tanggal lunas, kwitansi terkait, meta & tanda tangan', () {
    final d = InvoiceDoc.from(
      invoice(
        paid: true,
        dp: 2000000,
        receipts: [
          {'number': 'KWT/2611/0007', 'kind': 'dp', 'date': '2026-11-20', 'amount': 2000000},
          {'number': 'KWT/2612/0002', 'kind': 'settlement', 'date': '2026-12-14', 'amount': 3200000},
        ],
      ),
    );
    expect(d.paid, isTrue);
    expect(d.kindLabel, 'LUNAS');
    expect(d.right, ('TANGGAL LUNAS', '14 Des 2026'));
    expect(d.boxLabel, 'TOTAL DIBAYAR');
    expect(d.leftTitle, 'KWITANSI TERKAIT');
    expect(d.leftLines, [
      'KWT/2611/0007 · Uang muka · 20 Nov 2026 · Rp 2.000.000',
      'KWT/2612/0002 · Pelunasan · 14 Des 2026 · Rp 3.200.000',
    ]);
    expect(d.meta, [
      ('No.', 'INV-202612-0004'),
      ('Tanggal', '1 Desember 2026'),
      ('Status', 'Lunas · Transfer'),
      ('Dibayar', '14 Desember 2026'),
    ]);
    expect(d.signDate, '14 Desember 2026');
    expect(d.signer, 'Wayan');
    expect(d.terms.first, 'Telah dibayar lunas. Bukti pembayaran: kwitansi KWT/2611/0007, KWT/2612/0002.');
    expect(d.officialTitle, 'INVOICE');
  });

  test('penanda tangan bawaan = nama usaha', () {
    expect(InvoiceDoc.from(invoice(official: {'title': 'Invoice'})).signer, 'OCN Networks');
  });
}
