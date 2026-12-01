import '../../core/format.dart';
import '../../core/format.dart' as fmt show terbilang;
import 'sales_data.dart';

/// Model lembar invoice — padanan `invoiceDoc()` di `utils/docModel.js` (web & PDF),
/// supaya label, total, dan teks di tablet sama persis dengan dokumen yang diterima pelanggan.
class DocItem {
  const DocItem({
    required this.no,
    required this.name,
    required this.qty,
    required this.unit,
    required this.price,
    required this.amount,
    this.note,
  });

  final int no;
  final String name;
  final String qty;
  final String unit;
  final String price;
  final String amount;
  final String? note;

  String get qtyLabel => '$qty $unit';
}

class DocSection {
  const DocSection(this.title, this.items);

  final String? title;
  final List<DocItem> items;
}

String _long(DateTime d) => '${d.day} ${monthNamesLong[d.month - 1]} ${d.year}';
String _capitalize(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

class InvoiceDoc {
  const InvoiceDoc._({
    required this.paid,
    required this.number,
    required this.date,
    required this.dateLong,
    required this.businessName,
    required this.contact,
    required this.businessAddress,
    required this.businessPhone,
    required this.customer,
    required this.project,
    required this.right,
    required this.sections,
    required this.totals,
    required this.boxLabel,
    required this.boxAmount,
    required this.grand,
    required this.terbilang,
    required this.leftTitle,
    required this.leftLines,
    required this.note,
    required this.place,
    required this.signDate,
    required this.signRole,
    required this.signer,
    required this.signHint,
    required this.officialTitle,
    required this.greeting,
    required this.intro,
    required this.terms,
    required this.closing,
    required this.meta,
    required this.footer,
  });

  factory InvoiceDoc.from(Invoice inv) {
    final paid = inv.paid;
    final o = inv.official;
    var no = 0;
    final sections = [
      for (final s in inv.sections)
        if (s.items.isNotEmpty)
          DocSection(s.title, [
            for (final i in s.items)
              DocItem(
                no: ++no,
                name: i.name,
                qty: formatNumber(i.quantity),
                unit: i.unitLabel,
                price: formatNumber(i.unitPrice),
                amount: formatNumber(i.amount),
                note: i.note,
              ),
          ]),
    ];
    final dps = inv.receipts.where((r) => r.dp).toList();
    final dpLabel = dps.length == 1
        ? 'Uang muka · ${dps.single.number}'
        : dps.length > 1
        ? 'Uang muka · ${dps.length} kwitansi'
        : 'Uang muka (DP)';
    final totals = inv.discount > 0 || inv.downPayment > 0
        ? [
            ('Subtotal', formatNumber(inv.subtotal)),
            if (inv.discount > 0) (inv.discountLabel, '− ${formatNumber(inv.discount)}'),
            if (inv.downPayment > 0) (dpLabel, '− ${formatNumber(inv.downPayment)}'),
          ]
        : <(String, String)>[];
    final grandLabel = paid
        ? 'Total dibayar'
        : inv.downPayment > 0
        ? 'Sisa tagihan'
        : 'Total tagihan';

    final related = paid && inv.receipts.isNotEmpty;
    final leftLines = related
        ? [
            for (final r in inv.receipts)
              '${r.number} · ${r.dp ? 'Uang muka' : 'Pelunasan'} · ${r.date == null ? '-' : formatDate(r.date!)} · ${formatIDR(r.amount)}',
          ]
        : o.terms;
    final address = inv.businessAddress?.replaceAll(RegExp(r'\s*\n\s*'), ', ');
    final status = [inv.paymentStatusLabel ?? (paid ? 'Lunas' : 'Belum lunas'), ?inv.paymentMethodLabel].join(' · ');
    final signDate = paid ? (inv.paidAt ?? inv.date) : inv.date;

    return InvoiceDoc._(
      paid: paid,
      number: inv.invoiceNumber,
      date: formatDate(inv.date),
      dateLong: _long(inv.date),
      businessName: inv.businessName,
      contact: [?address, ?inv.businessPhone].join(' · '),
      businessAddress: address,
      businessPhone: inv.businessPhone,
      customer: inv.customerName,
      project: inv.title,
      right: paid
          ? (inv.paidAt == null ? null : ('TANGGAL LUNAS', formatDate(inv.paidAt!)))
          : (inv.dueDate == null ? null : ('JATUH TEMPO', formatDate(inv.dueDate!))),
      sections: sections,
      totals: totals,
      boxLabel: grandLabel.toUpperCase(),
      boxAmount: formatNumber(inv.total),
      grand: (grandLabel, formatIDR(inv.total)),
      terbilang: _capitalize(fmt.terbilang(inv.total)),
      leftTitle: leftLines.isEmpty ? null : (related ? 'KWITANSI TERKAIT' : 'PEMBAYARAN'),
      leftLines: leftLines,
      note: inv.notes,
      place: inv.city,
      signDate: _long(signDate),
      signRole: o.signOff,
      signer: o.signer ?? inv.businessName,
      signHint: o.signHint,
      officialTitle: o.title.toUpperCase(),
      greeting: o.greeting,
      intro: o.intro,
      terms: [
        if (paid)
          'Telah dibayar lunas.${inv.receipts.isEmpty ? '' : ' Bukti pembayaran: kwitansi ${inv.receipts.map((r) => r.number).join(', ')}.'}',
        ...o.terms,
      ],
      closing: o.closing,
      meta: [
        ('No.', inv.invoiceNumber),
        ('Tanggal', _long(inv.date)),
        ('Status', status),
        if (paid && inv.paidAt != null)
          ('Dibayar', _long(inv.paidAt!))
        else if (!paid && inv.dueDate != null)
          ('Jatuh tempo', _long(inv.dueDate!)),
      ],
      footer: inv.footer,
    );
  }

  final bool paid;
  final String number;
  final String date;
  final String dateLong;
  final String businessName;
  final String contact;
  final String? businessAddress;
  final String? businessPhone;
  final String customer;
  final String? project;

  /// (label, nilai) kolom kanan: jatuh tempo / tanggal lunas.
  final (String, String)? right;
  final List<DocSection> sections;
  final List<(String, String)> totals;
  final String boxLabel;
  final String boxAmount;
  final (String, String) grand;
  final String terbilang;
  final String? leftTitle;
  final List<String> leftLines;
  final String? note;
  final String place;
  final String signDate;
  final String signRole;
  final String signer;
  final String signHint;
  final String officialTitle;
  final String greeting;
  final String intro;
  final List<String> terms;
  final String closing;
  final List<(String, String)> meta;
  final String? footer;

  String get kindLabel => paid ? 'LUNAS' : 'TAGIHAN';
  String get badge => paid ? 'LUNAS' : 'BELUM LUNAS';
  List<DocItem> get rows => [for (final s in sections) ...s.items];
}
