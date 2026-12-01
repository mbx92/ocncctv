import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'doc_model.dart';

/// Lembar invoice tablet sesuai Penpot "11 · Dokumen · Invoice & Penawaran":
/// [RingkasPaper] (pita kiri) dan [ResmiPaper] (kop surat). Isi dari [InvoiceDoc].

const _ink900 = Color(0xFF1F2429);
const _ink700 = Color(0xFF3B424B);
const _ink600 = Color(0xFF48515C);
const _ink500 = Color(0xFF5B6672);
const _ink400 = Color(0xFF7A8592);
const _ink300 = Color(0xFFAAB2BC);
const _ink100 = Color(0xFFE9EBEE);
const _a50 = Color(0xFFF1F6FA);
const _a100 = Color(0xFFE2EEF6);
const _a500 = Color(0xFF1F7AAB);
const _a600 = Color(0xFF18628C);
const _a700 = Color(0xFF164F71);
const _stampRed = Color(0xFFB42318);

TextStyle _sans(double size, {FontWeight w = FontWeight.w400, Color c = _ink900, double ls = 0, double? h, bool italic = false}) =>
    AppFonts.sans(size: size, weight: w, color: c).copyWith(
      letterSpacing: ls,
      height: h,
      fontStyle: italic ? FontStyle.italic : null,
    );
TextStyle _mono(double size, {FontWeight w = FontWeight.w400, Color c = _ink900}) =>
    AppFonts.mono(size: size, weight: w, color: c);

Widget _label(String text, {Color c = _ink500, TextAlign? align}) =>
    Text(text, textAlign: align, style: _sans(9.5, w: FontWeight.w700, c: c, ls: 1.2));

const _paperDecoration = BoxDecoration(
  color: Colors.white,
  boxShadow: [BoxShadow(color: Color(0x1A000000), blurRadius: 12, offset: Offset(0, 4))],
);

class _Stamp extends StatelessWidget {
  const _Stamp();

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: -12 * math.pi / 180,
    child: Opacity(
      opacity: 0.8,
      child: Container(
        key: const Key('doc-stamp'),
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          border: Border.all(color: _stampRed, width: 3),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 6),
          decoration: BoxDecoration(
            border: Border.all(color: _stampRed),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text('LUNAS', style: _sans(24, w: FontWeight.w800, c: _stampRed, ls: 4)),
        ),
      ),
    ),
  );
}

/// Kolom kanan tabel item.
class _Col {
  const _Col(this.width, this.title, this.value, {this.right = false, this.mono = false});

  final double width;
  final String title;
  final String Function(DocItem) value;
  final bool right;
  final bool mono;
}

/// Tabel item: NO · ITEM/URAIAN lalu kolom [cols].
class _ItemTable extends StatelessWidget {
  const _ItemTable({required this.d, required this.cols, required this.bordered, this.sectionFill});

  final InvoiceDoc d;
  final List<_Col> cols;
  final bool bordered;
  final Color? sectionFill;

  @override
  Widget build(BuildContext context) {
    final head = _sans(9.5, w: FontWeight.w700, c: _a700, ls: 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            color: _a50,
            border: bordered
                ? Border.all(color: _a600)
                : const Border(bottom: BorderSide(color: _a600, width: 1.5)),
          ),
          child: Row(
            children: [
              SizedBox(width: 34, child: Padding(padding: const EdgeInsets.only(left: 6), child: Text('NO', style: head))),
              Expanded(child: Text(bordered ? 'URAIAN' : 'ITEM', style: head)),
              for (final c in cols)
                SizedBox(width: c.width, child: Text(c.title, textAlign: c.right ? TextAlign.right : null, style: head)),
            ],
          ),
        ),
        for (final s in d.sections) ...[
          if (s.title != null)
            Container(
              color: sectionFill,
              padding: const EdgeInsets.fromLTRB(40, 12, 6, 4),
              child: Text(s.title!.toUpperCase(), style: _sans(9, w: FontWeight.w700, c: _ink500, ls: 1.2)),
            ),
          for (final i in s.items)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _ink100))),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 34,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Text('${i.no}', style: _sans(12, c: _ink500)),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(i.name, style: _sans(12.5, w: FontWeight.w500)),
                        if (i.note != null) Text(i.note!, style: _sans(10.5, c: _ink400)),
                      ],
                    ),
                  ),
                  for (final c in cols)
                    SizedBox(
                      width: c.width,
                      child: Text(
                        c.value(i),
                        textAlign: c.right ? TextAlign.right : null,
                        style: c.mono ? _mono(12) : _sans(12, c: _ink600),
                      ),
                    ),
                ],
              ),
            ),
        ],
        if (d.rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Belum ada item.', textAlign: TextAlign.center, style: _sans(12, c: _ink400)),
          ),
      ],
    );
  }
}

// ===========================================================================
// Ringkas

class RingkasPaper extends StatelessWidget {
  const RingkasPaper({super.key, required this.d});

  final InvoiceDoc d;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('invoice-paper'),
      decoration: _paperDecoration,
      constraints: const BoxConstraints(minHeight: 1000),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 80,
              decoration: const BoxDecoration(
                color: _ink900,
                border: Border(right: BorderSide(color: _a500, width: 4)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 24),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset('assets/logo-mark.png', width: 36, height: 36),
                  ),
                  Expanded(
                    child: Center(
                      child: RotatedBox(
                        quarterTurns: 3,
                        child: Text('INVOICE', style: _sans(26, w: FontWeight.w800, c: Colors.white, ls: 10)),
                      ),
                    ),
                  ),
                  Text(d.kindLabel, style: _sans(8.5, w: FontWeight.w700, c: _a100, ls: 1)),
                  const SizedBox(height: 32),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(32, 30, 36, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(d.businessName, style: _sans(20, w: FontWeight.w800, ls: 0.5)),
                              if (d.contact.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(d.contact, style: _sans(11, c: _ink500)),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('Nomor', style: _sans(10, c: _ink500)),
                            Text(d.number, style: _mono(15, w: FontWeight.w700)),
                            Text(d.date, style: _sans(11, c: _ink500)),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(height: 2, color: _ink900),
                    const SizedBox(height: 2),
                    Container(height: 1, color: _a500),
                    const SizedBox(height: 22),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _label('DITAGIHKAN KEPADA'),
                              const SizedBox(height: 6),
                              Text(d.customer, style: _sans(14, w: FontWeight.w700)),
                            ],
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: d.project == null
                              ? const SizedBox()
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _label('PROYEK'),
                                    const SizedBox(height: 6),
                                    Text(d.project!, style: _sans(13, w: FontWeight.w600)),
                                  ],
                                ),
                        ),
                        SizedBox(
                          width: 170,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (d.right != null) ...[
                                _label(d.right!.$1, align: TextAlign.right),
                                const SizedBox(height: 6),
                                Text(d.right!.$2, style: _sans(13, w: FontWeight.w700)),
                              ],
                              const SizedBox(height: 8),
                              Container(
                                key: const Key('doc-badge'),
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                                decoration: BoxDecoration(
                                  color: d.paid ? const Color(0xFFDCFCE7) : const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  d.badge,
                                  style: _sans(
                                    9.5,
                                    w: FontWeight.w700,
                                    ls: 1,
                                    c: d.paid ? const Color(0xFF15803D) : const Color(0xFFB45309),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    _ItemTable(
                      d: d,
                      bordered: false,
                      cols: [
                        _Col(84, 'QTY', (i) => i.qtyLabel, right: true),
                        _Col(110, 'HARGA', (i) => i.price, right: true, mono: true),
                        _Col(110, 'JUMLAH', (i) => i.amount, right: true, mono: true),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(height: 1, color: _ink900),
                    const SizedBox(height: 18),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _label('TERBILANG'),
                              const SizedBox(height: 6),
                              Text(
                                d.terbilang,
                                key: const Key('invoice-terbilang'),
                                style: _sans(13, w: FontWeight.w500, italic: true),
                              ),
                              if (d.leftTitle != null) ...[
                                const SizedBox(height: 22),
                                _label(d.leftTitle!),
                                const SizedBox(height: 4),
                                for (final line in d.leftLines)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(line, style: _sans(11.5, c: _ink600, h: 1.4)),
                                  ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 28),
                        SizedBox(
                          width: 284,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (d.totals.isNotEmpty) ...[
                                for (final (l, v) in d.totals)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 3),
                                    child: Row(
                                      children: [
                                        Expanded(child: Text(l, style: _sans(12, c: _ink600))),
                                        Text(v, style: _mono(12)),
                                      ],
                                    ),
                                  ),
                                const SizedBox(height: 6),
                                Container(height: 1, color: _ink300),
                                const SizedBox(height: 12),
                              ],
                              Container(
                                key: const Key('doc-box'),
                                padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
                                decoration: const BoxDecoration(
                                  color: _a50,
                                  border: Border(
                                    left: BorderSide(color: _a600, width: 8),
                                    top: BorderSide(color: _a600, width: 1.5),
                                    right: BorderSide(color: _a600, width: 1.5),
                                    bottom: BorderSide(color: _a600, width: 1.5),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    _label(d.boxLabel, c: _a700),
                                    const SizedBox(height: 4),
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.baseline,
                                      textBaseline: TextBaseline.alphabetic,
                                      children: [
                                        Text('Rp', style: _sans(14, w: FontWeight.w600, c: _a700)),
                                        Expanded(
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: Alignment.centerRight,
                                            child: Text(d.boxAmount, style: _mono(26, w: FontWeight.w800)),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 40),
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: d.note == null
                                  ? const SizedBox()
                                  : Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        _label('CATATAN'),
                                        const SizedBox(height: 6),
                                        Text(d.note!, style: _sans(11.5, c: _ink600, h: 1.4)),
                                      ],
                                    ),
                            ),
                            const SizedBox(width: 24),
                            SizedBox(
                              width: 200,
                              child: Column(
                                children: [
                                  Text('${d.place}, ${d.signDate}', style: _sans(12, c: _ink700)),
                                  Text(d.signRole, style: _sans(12, c: _ink700)),
                                  const SizedBox(height: 92),
                                  Container(height: 1, color: _ink400),
                                  const SizedBox(height: 4),
                                  Text(d.signer, style: _sans(12.5, w: FontWeight.w700)),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (d.paid) const Positioned(left: 230, top: 64, child: _Stamp()),
                      ],
                    ),
                    const Spacer(),
                    const SizedBox(height: 32),
                    Container(height: 1, color: _ink100),
                    const SizedBox(height: 8),
                    Text(d.footer ?? '', style: _sans(9.5, c: _ink400)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// Resmi

class ResmiPaper extends StatelessWidget {
  const ResmiPaper({super.key, required this.d});

  final InvoiceDoc d;

  @override
  Widget build(BuildContext context) {
    final totals = [for (final (l, v) in d.totals) (l, v, false), (d.grand.$1, d.grand.$2, true)];
    return Container(
      key: const Key('invoice-official-paper'),
      decoration: _paperDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 6, color: _ink900),
          Container(height: 2, color: _a500),
          Padding(
            padding: const EdgeInsets.fromLTRB(56, 28, 56, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: _ink900, borderRadius: BorderRadius.circular(10)),
                      child: Image.asset('assets/logo-mark.png'),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(d.businessName, style: _sans(20, w: FontWeight.w800, ls: 0.5)),
                          if (d.businessAddress != null) Text(d.businessAddress!, style: _sans(11, c: _ink500)),
                          if (d.businessPhone != null) Text(d.businessPhone!, style: _sans(11, c: _ink500)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    SizedBox(
                      width: 240,
                      child: Column(
                        children: [
                          for (final (i, (l, v)) in d.meta.indexed)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 1.5),
                              child: Row(
                                children: [
                                  SizedBox(width: 72, child: Text(l, style: _sans(11, c: _ink500))),
                                  Expanded(
                                    child: Text(
                                      v,
                                      textAlign: TextAlign.right,
                                      style: i == 0 ? _mono(11.5, w: FontWeight.w700) : _sans(11, w: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(height: 2, color: _ink900),
                const SizedBox(height: 2),
                Container(height: 1, color: _a500),
                const SizedBox(height: 26),
                Text(
                  d.officialTitle,
                  key: const Key('invoice-official-title'),
                  textAlign: TextAlign.center,
                  style: _sans(20, w: FontWeight.w800, ls: 3),
                ),
                const SizedBox(height: 8),
                Center(child: Container(width: 48, height: 3, color: _a500)),
                if (d.project != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    d.project!,
                    textAlign: TextAlign.center,
                    style: _sans(12.5, w: FontWeight.w500, c: _ink600),
                  ),
                ],
                const SizedBox(height: 26),
                Text('Kepada Yth.', style: _sans(12, c: _ink600)),
                Text(d.customer, style: _sans(14, w: FontWeight.w700)),
                Text('di tempat', style: _sans(12, c: _ink600)),
                const SizedBox(height: 20),
                Text(d.greeting, style: _sans(12.5)),
                const SizedBox(height: 6),
                Text(d.intro, key: const Key('invoice-official-intro'), style: _sans(12.5, h: 1.45)),
                const SizedBox(height: 16),
                _ItemTable(
                  d: d,
                  bordered: true,
                  sectionFill: const Color(0xFFFAFBFC),
                  cols: [
                    _Col(48, 'QTY', (i) => i.qty, right: true, mono: true),
                    _Col(12, '', (_) => ''),
                    _Col(52, 'SAT.', (i) => i.unit),
                    _Col(110, 'HARGA', (i) => i.price, right: true, mono: true),
                    _Col(120, 'JUMLAH', (i) => i.amount, right: true, mono: true),
                  ],
                ),
                for (final (l, v, strong) in totals)
                  Container(
                    color: strong ? _a50 : null,
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: strong ? 9 : 7),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l,
                            textAlign: TextAlign.right,
                            style: strong ? _sans(12.5, w: FontWeight.w700) : _sans(12, c: _ink600),
                          ),
                        ),
                        SizedBox(
                          width: 150,
                          child: Text(
                            v,
                            textAlign: TextAlign.right,
                            style: strong ? _mono(14, w: FontWeight.w800) : _mono(12),
                          ),
                        ),
                      ],
                    ),
                  ),
                Container(height: 1.5, color: _ink900),
                const SizedBox(height: 12),
                Text(
                  'Terbilang: ${d.terbilang}',
                  key: const Key('invoice-official-terbilang'),
                  style: _sans(12.5, w: FontWeight.w500, italic: true),
                ),
                if (d.terms.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  _label('KETERANGAN'),
                  const SizedBox(height: 6),
                  for (final t in d.terms)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 4,
                            height: 4,
                            margin: const EdgeInsets.fromLTRB(2, 7, 10, 0),
                            decoration: const BoxDecoration(color: _a500, shape: BoxShape.circle),
                          ),
                          Expanded(child: Text(t, style: _sans(12, c: _ink700, h: 1.4))),
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: 14),
                Text(d.closing, style: _sans(12.5, h: 1.45)),
                const SizedBox(height: 28),
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: SizedBox(
                        width: 250,
                        child: Column(
                          children: [
                            Text('${d.place}, ${d.signDate}', style: _sans(12, c: _ink700)),
                            Text(d.signRole, style: _sans(12, c: _ink700)),
                            const SizedBox(height: 84),
                            Container(
                              padding: const EdgeInsets.only(bottom: 2),
                              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _ink900))),
                              child: Text(
                                d.signer,
                                key: const Key('invoice-official-signer'),
                                style: _sans(13, w: FontWeight.w700),
                              ),
                            ),
                            Text(d.businessName, style: _sans(11, c: _ink600)),
                            Text(d.signHint, style: _sans(10, c: _ink400)),
                          ],
                        ),
                      ),
                    ),
                    if (d.paid) const Positioned(left: 150, top: 50, child: _Stamp()),
                  ],
                ),
                const SizedBox(height: 28),
                Container(height: 1, color: _ink100),
                const SizedBox(height: 8),
                Text(
                  [d.businessName, ?d.businessAddress, ?d.businessPhone].join(' · '),
                  textAlign: TextAlign.center,
                  style: _sans(9.5, c: _ink400),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
