import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'doc_model.dart';

/// Lembar invoice selebar A4 (794), susunannya sama dengan `components/DocSheet.vue` dan PDF server.
/// Kertas selalu putih, juga di tema gelap.
const docPaperWidth = 794.0;

const _ink = Color(0xFF181D20);
const _soft = Color(0xFF48545E);
const _muted = Color(0xFF5D6973);
const _line = Color(0xFFDDE2E6);
const _blue = Color(0xFF0A6EBD);
const _red = Color(0xFFC02A1F);

TextStyle _s(double size, {FontWeight w = FontWeight.w400, Color c = _ink, double? h = 1.45}) =>
    AppFonts.sans(size: size, weight: w, color: c, height: h);

/// "LUNAS" menjadi "Lunas".
String _case(String s) => s.isNotEmpty && s == s.toUpperCase() ? '${s[0]}${s.substring(1).toLowerCase()}' : s;

/// Pemisah lama ditulis dengan koma.
String _text(String s) => s.replaceAll(RegExp(' [\u00b7\u2014] '), ', ');

/// "\u2212 9.200.000" menjadi "- Rp 9.200.000".
String _money(String v) {
  final s = v.trim();
  if (s.startsWith('\u2212') || s.startsWith('-')) return '- ${_money(s.substring(1))}';
  return s.startsWith('Rp') ? s : 'Rp $s';
}

class DocPaper extends StatelessWidget {
  const DocPaper({super.key, required this.d, this.official = false});

  final InvoiceDoc d;

  /// true = surat resmi dengan salam, pernyataan, dan kolom harga.
  final bool official;

  @override
  Widget build(BuildContext context) => Container(
    key: Key(official ? 'invoice-official-paper' : 'invoice-paper'),
    width: docPaperWidth,
    constraints: const BoxConstraints(minHeight: 1123),
    padding: const EdgeInsets.fromLTRB(54, 52, 54, 36),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _head(),
        const SizedBox(height: 24),
        Container(height: 3, color: _blue),
        if (official) _letter() else _info(),
        _items(),
        const SizedBox(height: 22),
        _totals(),
        const SizedBox(height: 20),
        Text(
          'Terbilang: ${d.terbilang}',
          key: Key(official ? 'invoice-official-terbilang' : 'invoice-terbilang'),
          style: _s(13, c: _soft),
        ),
        const SizedBox(height: 34),
        _closing(),
        const SizedBox(height: 32),
        if (_foot.isNotEmpty) ...[
          Container(height: 1, color: _line),
          const SizedBox(height: 10),
          Text(_foot, style: _s(11, c: _muted)),
        ],
      ],
    ),
  );

  String get _contact => _text(d.contact);
  String get _foot =>
      _text(official ? [d.businessName, ?d.businessAddress, ?d.businessPhone].join(', ') : d.footer ?? '');

  Widget _head() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Image.asset('assets/logo-mark.png', width: 46, height: 46, color: _ink),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(d.businessName, style: _s(15, w: FontWeight.w600)),
            if (_contact.isNotEmpty) Text(_contact, style: _s(11.5, c: _muted)),
          ],
        ),
      ),
      const SizedBox(width: 16),
      if (official)
        SizedBox(
          width: 240,
          child: Column(
            children: [
              for (final (l, v) in d.meta)
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(l, style: _s(11.5, c: _muted)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _text(v),
                        textAlign: TextAlign.right,
                        style: _s(11.5, w: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        )
      else
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('Invoice', style: _s(30, w: FontWeight.w600, h: 1.2)),
            Text(d.number, style: _s(11.5, c: _muted)),
          ],
        ),
    ],
  );

  Widget _info() => Padding(
    padding: const EdgeInsets.fromLTRB(0, 28, 0, 22),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Ditagihkan kepada', style: _s(11.5, c: _muted)),
              Text(d.customer, style: _s(14.5, w: FontWeight.w600)),
              if (d.project != null) Text(d.project!, style: _s(13, c: _soft)),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('Tanggal', style: _s(11.5, c: _muted)),
            Text(d.dateLong, style: _s(14.5, w: FontWeight.w600)),
            if (d.right != null) Text('${_case(d.right!.$1)} ${d.right!.$2}', style: _s(13, c: _soft)),
            const SizedBox(height: 6),
            Container(
              key: const Key('doc-badge'),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              decoration: BoxDecoration(
                color: d.paid ? const Color(0xFFD5F2E4) : const Color(0xFFFDEBC5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _case(d.badge),
                style: _s(11.5, w: FontWeight.w500, c: d.paid ? const Color(0xFF0B6B46) : const Color(0xFF855000)),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _letter() => Padding(
    padding: const EdgeInsets.fromLTRB(0, 26, 0, 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _case(d.officialTitle),
          key: const Key('invoice-official-title'),
          style: _s(22, w: FontWeight.w600),
        ),
        if (d.project != null) Text(d.project!, style: _s(13, c: _soft)),
        const SizedBox(height: 16),
        Text('Kepada Yth.', style: _s(13, c: _soft)),
        Text(d.customer, style: _s(13, w: FontWeight.w600)),
        Text('di tempat', style: _s(13, c: _soft)),
        const SizedBox(height: 16),
        Text(d.greeting, style: _s(13)),
        const SizedBox(height: 6),
        Text(d.intro, key: const Key('invoice-official-intro'), style: _s(13)),
      ],
    ),
  );

  Widget _items() {
    // Invoice memakai dua kolom kecuali barisnya banyak, sama seperti web.
    final columns = official || d.rows.length > 12;
    Widget cells(Widget name, String qty, String price, String amount, {TextStyle? style, TextStyle? last}) => Row(
      children: [
        Expanded(child: name),
        if (columns) ...[
          SizedBox(
            width: 104,
            child: Padding(
              padding: const EdgeInsets.only(left: 14),
              child: Text(qty, style: style),
            ),
          ),
          SizedBox(
            width: 124,
            child: Text(price, textAlign: TextAlign.right, style: style),
          ),
        ],
        SizedBox(
          width: 134,
          child: Text(amount, textAlign: TextAlign.right, style: last ?? style),
        ),
      ],
    );
    const border = BoxDecoration(
      border: Border(bottom: BorderSide(color: _line)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (columns)
          Container(
            decoration: border,
            padding: const EdgeInsets.only(bottom: 8),
            child: cells(
              Text('Uraian', style: _s(11.5, c: _muted)),
              'Jumlah',
              'Harga',
              'Total',
              style: _s(11.5, c: _muted),
            ),
          ),
        for (final s in d.sections) ...[
          if (s.title != null)
            Container(
              decoration: border,
              padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
              child: Text(_text(s.title!), style: _s(11.5, c: _muted)),
            ),
          for (final i in s.items)
            Container(
              decoration: border,
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: cells(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_text(i.name), style: _s(13, w: FontWeight.w500)),
                    if (i.note != null) Text(_text(i.note!), style: _s(11.5, c: _muted)),
                    if (!columns) Text('${i.qtyLabel} \u00d7 ${_money(i.price)}', style: _s(11.5, c: _muted)),
                  ],
                ),
                i.qtyLabel,
                _money(i.price),
                _money(i.amount),
                style: _s(13),
                last: _s(13, w: FontWeight.w500),
              ),
            ),
        ],
        if (d.rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Belum ada item.',
              textAlign: TextAlign.center,
              style: _s(13, c: _muted),
            ),
          ),
      ],
    );
  }

  Widget _totals() => Align(
    alignment: Alignment.centerRight,
    child: SizedBox(
      width: 330,
      child: Column(
        children: [
          for (final (l, v) in d.totals)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(_text(l), style: _s(13, c: _soft)),
                  ),
                  Text(_money(v), style: _s(13, w: FontWeight.w500)),
                ],
              ),
            ),
          Padding(
            key: const Key('doc-box'),
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(d.grand.$1, style: _s(13, c: _soft)),
                ),
                Text(d.grand.$2, style: _s(19, w: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _closing() {
    final title = official ? 'Keterangan' : _case(d.leftTitle ?? '');
    final lines = official ? d.terms : d.leftLines;
    Widget block(String head, List<String> body) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(head, style: _s(11.5, w: FontWeight.w600)),
          for (final l in body)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(_text(l), style: _s(11.5, c: _soft)),
            ),
        ],
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (lines.isNotEmpty) block(title, lines),
              if (!official && d.note != null) block('Catatan', [d.note!]),
              if (official && d.closing.isNotEmpty) Text(d.closing, style: _s(11.5, c: _soft)),
            ],
          ),
        ),
        const SizedBox(width: 48),
        SizedBox(
          width: 210,
          child: Column(
            children: [
              Text('${d.place}, ${d.signDate}', style: _s(11.5, c: _soft)),
              Text(d.signRole, style: _s(11.5, c: _soft)),
              SizedBox(height: 68, child: Center(child: official && d.paid ? const _Stamp() : null)),
              Text(
                d.signer,
                key: official ? const Key('invoice-official-signer') : null,
                textAlign: TextAlign.center,
                style: _s(13, w: FontWeight.w600),
              ),
              if (official) ...[
                if (d.businessName != d.signer) Text(d.businessName, style: _s(11.5, c: _soft)),
                Text(d.signHint, style: _s(11.5, c: _muted)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Stamp extends StatelessWidget {
  const _Stamp();

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: -8 * math.pi / 180,
    child: Container(
      key: const Key('doc-stamp'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      decoration: BoxDecoration(
        border: Border.all(color: _red, width: 2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        'Lunas',
        style: _s(16, w: FontWeight.w600, c: _red),
      ),
    ),
  );
}
