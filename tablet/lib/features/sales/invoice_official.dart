import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import 'sales_data.dart';

/// Lembar invoice tampilan resmi — sama dengan `InvoiceOfficialSheet.vue` di web:
/// kop surat, judul surat, salam pembuka, tabel bernomor, terbilang, keterangan, dan blok tanda tangan.
class OfficialPaper extends StatelessWidget {
  const OfficialPaper({super.key, required this.inv});

  final Invoice inv;

  static const _ink = InkColor.c900;
  static const _muted = InkColor.c500;
  static const _line = InkColor.c300;

  // Lebar kolom tabel (Uraian mengisi sisa).
  static const _wNo = 40.0, _wQty = 56.0, _wSat = 60.0, _wPrice = 112.0, _wAmt = 124.0;
  static const _pad = EdgeInsets.symmetric(horizontal: 8, vertical: 8);

  TextStyle _sans(double size, {FontWeight w = FontWeight.w400, Color c = _ink, bool italic = false, double? h}) =>
      AppFonts.sans(size: size, weight: w, color: c, height: h).copyWith(fontStyle: italic ? FontStyle.italic : null);

  TextStyle _mono(double size, {FontWeight w = FontWeight.w400, Color c = _ink}) =>
      AppFonts.mono(size: size, weight: w, color: c);

  Widget _cell(double? w, Widget child) => w == null
      ? Expanded(
          child: Padding(padding: _pad, child: child),
        )
      : SizedBox(
          width: w,
          child: Padding(padding: _pad, child: child),
        );

  Widget _num(String s, {bool strong = false}) => Text(
    s,
    textAlign: TextAlign.right,
    style: _mono(13, w: strong ? FontWeight.w600 : FontWeight.w400),
  );

  Widget _meta(String k, String v, {bool mono = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 2),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$k ',
            style: _sans(12, c: _muted),
          ),
          TextSpan(
            text: v,
            style: mono ? _mono(12, w: FontWeight.w600) : _sans(12, c: InkColor.c600),
          ),
        ],
      ),
      textAlign: TextAlign.right,
    ),
  );

  Widget _total(String label, String value, {bool strong = false, bool topBorder = false}) => Container(
    decoration: BoxDecoration(
      color: InkColor.c50,
      border: topBorder ? const Border(top: BorderSide(color: _ink, width: 2)) : null,
    ),
    child: Row(
      children: [
        _cell(
          null,
          Text(
            label,
            textAlign: TextAlign.right,
            style: _sans(13, w: strong ? FontWeight.w600 : FontWeight.w400, c: strong ? _ink : _muted),
          ),
        ),
        _cell(_wAmt, _num(value, strong: strong)),
      ],
    ),
  );

  List<Widget> _itemRows() {
    var no = 0;
    final rows = <Widget>[];
    for (final sec in inv.sections) {
      if (sec.items.isEmpty) continue;
      if (sec.title != null) {
        rows.add(
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: InkColor.c50,
              border: Border(top: BorderSide(color: InkColor.c200)),
            ),
            padding: _pad,
            child: Text(
              sec.title!.toUpperCase(),
              style: _sans(11, w: FontWeight.w600, c: _muted).copyWith(letterSpacing: 0.6),
            ),
          ),
        );
      }
      for (final i in sec.items) {
        no++;
        rows.add(
          Container(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: InkColor.c200)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _cell(
                  _wNo,
                  Text(
                    '$no',
                    textAlign: TextAlign.center,
                    style: _mono(13, c: _muted),
                  ),
                ),
                _cell(
                  null,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: i.name, style: _sans(13)),
                            if (i.service)
                              TextSpan(
                                text: ' · Jasa',
                                style: _sans(12, c: InkColor.c400),
                              ),
                          ],
                        ),
                      ),
                      if (i.note != null) Text(i.note!, style: _sans(11, c: InkColor.c400)),
                    ],
                  ),
                ),
                _cell(_wQty, _num(formatNumber(i.quantity))),
                _cell(
                  _wSat,
                  Text(
                    i.unitLabel,
                    textAlign: TextAlign.right,
                    style: _sans(13, c: InkColor.c600),
                  ),
                ),
                _cell(_wPrice, _num(formatIDR(i.unitPrice))),
                _cell(_wAmt, _num(formatIDR(i.amount))),
              ],
            ),
          ),
        );
      }
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final o = inv.official;
    final totalLabel = !inv.paid && inv.downPayment > 0 ? 'Sisa tagihan' : 'Total';
    final rows = _itemRows();
    final status = [inv.paymentStatusLabel ?? (inv.paid ? 'Lunas' : 'Belum dibayar'), ?inv.paymentMethodLabel];

    return Container(
      key: const Key('invoice-official-paper'),
      padding: const EdgeInsets.fromLTRB(44, 40, 44, 44),
      decoration: const BoxDecoration(
        color: Palette.white,
        boxShadow: [BoxShadow(color: Color(0x1A000000), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Kop surat
          Container(
            padding: const EdgeInsets.only(bottom: 16),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _ink, width: 2)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: InkColor.c900, borderRadius: BorderRadius.circular(10)),
                  child: Image.asset('assets/logo-mark.png'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(inv.businessName, style: _sans(20, w: FontWeight.w700).copyWith(letterSpacing: 0.4)),
                      if (inv.businessAddress != null) ...[
                        const SizedBox(height: 4),
                        Text(inv.businessAddress!, style: _sans(12, c: InkColor.c600)),
                      ],
                      if (inv.businessPhone != null) ...[
                        const SizedBox(height: 2),
                        Text(inv.businessPhone!, style: _sans(12, c: InkColor.c600)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _meta('No.', inv.invoiceNumber, mono: true),
                    _meta('Tanggal', formatDate(inv.date)),
                    _meta('Status', status.join(' · ')),
                    if (inv.paidAt != null) _meta('Dibayar', formatDate(inv.paidAt!)),
                    if (!inv.paid && inv.dueDate != null) _meta('Jatuh tempo', formatDate(inv.dueDate!)),
                  ],
                ),
              ],
            ),
          ),
          // Judul surat
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Column(
              children: [
                Text(
                  o.title.toUpperCase(),
                  key: const Key('invoice-official-title'),
                  textAlign: TextAlign.center,
                  style: _sans(18, w: FontWeight.w700).copyWith(letterSpacing: 3.2),
                ),
                if (inv.title != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    inv.title!,
                    textAlign: TextAlign.center,
                    style: _sans(12, c: _muted),
                  ),
                ],
              ],
            ),
          ),
          // Penerima & salam pembuka
          Text('Kepada Yth.', style: _sans(14, c: _muted)),
          Text(inv.customerName, style: _sans(14, w: FontWeight.w600)),
          Text('di tempat', style: _sans(14, c: _muted)),
          const SizedBox(height: 12),
          Text(o.greeting, style: _sans(14, h: 1.45)),
          const SizedBox(height: 12),
          Text(o.intro, key: const Key('invoice-official-intro'), style: _sans(14, h: 1.45)),
          const SizedBox(height: 20),
          // Tabel item
          Container(
            decoration: BoxDecoration(border: Border.all(color: _line)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: InkColor.c50,
                  child: Row(
                    children: [
                      for (final (w, label, align) in [
                        (_wNo, 'NO', TextAlign.center),
                        (null, 'URAIAN', TextAlign.left),
                        (_wQty, 'QTY', TextAlign.right),
                        (_wSat, 'SAT.', TextAlign.right),
                        (_wPrice, 'HARGA', TextAlign.right),
                        (_wAmt, 'JUMLAH', TextAlign.right),
                      ])
                        _cell(
                          w,
                          Text(
                            label,
                            textAlign: align,
                            style: _sans(11, w: FontWeight.w600, c: InkColor.c600).copyWith(letterSpacing: 0.6),
                          ),
                        ),
                    ],
                  ),
                ),
                if (rows.isEmpty)
                  Container(
                    decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: InkColor.c200)),
                    ),
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Belum ada item.',
                      textAlign: TextAlign.center,
                      style: _sans(13, c: InkColor.c400),
                    ),
                  )
                else
                  ...rows,
                _total('Subtotal', formatIDR(inv.subtotal), topBorder: true),
                if (inv.discount > 0) _total(inv.discountLabel, '− ${formatIDR(inv.discount)}'),
                if (inv.downPayment > 0)
                  _total(inv.downPaymentLabel ?? 'Uang muka (DP)', '− ${formatIDR(inv.downPayment)}'),
                _total(totalLabel, formatIDR(inv.total), strong: true),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Terbilang: ${terbilang(inv.total)}',
            key: const Key('invoice-official-terbilang'),
            style: _sans(14, c: InkColor.c700, italic: true),
          ),
          const SizedBox(height: 24),
          // Keterangan
          Text(
            'KETERANGAN',
            style: _sans(12, w: FontWeight.w600, c: _muted).copyWith(letterSpacing: 0.6),
          ),
          const SizedBox(height: 8),
          for (final row in [...o.terms, ?inv.notes])
            Padding(
              padding: const EdgeInsets.only(bottom: 4, left: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•  ', style: _sans(14, c: InkColor.c700)),
                  Expanded(
                    child: Text(row, style: _sans(14, c: InkColor.c700, h: 1.4)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 20),
          Text(o.closing, style: _sans(14, h: 1.45)),
          if (inv.footer != null) ...[const SizedBox(height: 12), Text(inv.footer!, style: _sans(12, c: _muted))],
          const SizedBox(height: 36),
          // Tanda tangan
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: 210,
              child: Column(
                children: [
                  Text(o.signOff, textAlign: TextAlign.center, style: _sans(14)),
                  Text(
                    o.signer ?? inv.businessName,
                    key: const Key('invoice-official-signer'),
                    textAlign: TextAlign.center,
                    style: _sans(14, w: FontWeight.w600),
                  ),
                  const SizedBox(height: 80),
                  Container(height: 1, color: InkColor.c400),
                  const SizedBox(height: 4),
                  Text(
                    o.signHint,
                    textAlign: TextAlign.center,
                    style: _sans(12, c: _muted),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
