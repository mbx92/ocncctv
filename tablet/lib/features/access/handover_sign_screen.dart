import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import 'access_data.dart';
import 'access_dialogs.dart' show CheckLine;

/// Bidang tanda tangan 320 x 120. Hasilnya jalur SVG "M10.0 20.0L11.0 21.0".
class SignatureController extends ChangeNotifier {
  static const width = 320.0;
  static const height = 120.0;

  final strokes = <List<Offset>>[];
  int _length = 0;

  void start(Offset p) {
    strokes.add([p]);
    _length += 11;
    notifyListeners();
  }

  void move(Offset p) {
    if (strokes.isEmpty || _length > 18900) return;
    if ((p - strokes.last.last).distance < 1.2) return;
    strokes.last.add(p);
    _length += 12;
    notifyListeners();
  }

  void clear() {
    strokes.clear();
    _length = 0;
    notifyListeners();
  }

  String get path => [
    for (final s in strokes)
      for (final (i, p) in s.indexed) '${i == 0 ? 'M' : 'L'}${p.dx.toStringAsFixed(1)} ${p.dy.toStringAsFixed(1)}',
  ].join();

  /// Cukup panjang untuk dianggap tanda tangan (batasnya sama dengan server).
  bool get valid => strokes.fold(0, (n, s) => n + s.length) >= 6 && path.length >= 20;
}

class SignaturePad extends StatelessWidget {
  const SignaturePad({super.key, required this.controller, this.invalid = false});

  final SignatureController controller;
  final bool invalid;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AspectRatio(
      aspectRatio: SignatureController.width / SignatureController.height,
      child: LayoutBuilder(
        builder: (context, c) {
          Offset at(Offset p) => Offset(
            (p.dx / c.maxWidth * SignatureController.width).clamp(0, SignatureController.width).toDouble(),
            (p.dy / c.maxHeight * SignatureController.height).clamp(0, SignatureController.height).toDouble(),
          );
          // Gerakan pan didahulukan supaya halaman tidak ikut bergulir saat menulis.
          return GestureDetector(
            key: const Key('signature-pad'),
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onVerticalDragStart: (d) => controller.start(at(d.localPosition)),
            onVerticalDragUpdate: (d) => controller.move(at(d.localPosition)),
            onHorizontalDragStart: (d) => controller.start(at(d.localPosition)),
            onHorizontalDragUpdate: (d) => controller.move(at(d.localPosition)),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Palette.white,
                borderRadius: BorderRadius.circular(t.radiusControl),
                border: Border.all(color: invalid ? Palette.redSolid : t.border, width: invalid ? 1.5 : 1),
              ),
              child: CustomPaint(painter: _InkPainter(controller)),
            ),
          );
        },
      ),
    );
  }
}

class _InkPainter extends CustomPainter {
  _InkPainter(this.c) : super(repaint: c);

  final SignatureController c;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / SignatureController.width;
    final paint = Paint()
      ..color = const Color(0xFF16202A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * k
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final s in c.strokes) {
      final path = Path()..moveTo(s.first.dx * k, s.first.dy * k);
      for (final p in s) {
        path.lineTo(p.dx * k, p.dy * k);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_InkPainter old) => old.c != c;
}

/// Layar penuh untuk pelanggan: baca, centang, lalu tanda tangan.
/// [onSign] mengembalikan pesan gagal, atau null bila tersimpan.
Future<void> showHandoverSign(
  BuildContext context, {
  required String customer,
  required List<DeviceAccess> items,
  required List<String> statements,
  required String name,
  required Future<String?> Function(String signerName, String signature) onSign,
}) => Navigator.of(context, rootNavigator: true).push<void>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) =>
        HandoverSignScreen(customer: customer, items: items, statements: statements, name: name, onSign: onSign),
  ),
);

class HandoverSignScreen extends StatefulWidget {
  const HandoverSignScreen({
    super.key,
    required this.customer,
    required this.items,
    required this.statements,
    required this.name,
    required this.onSign,
  });

  final String customer;
  final List<DeviceAccess> items;
  final List<String> statements;
  final String name;
  final Future<String?> Function(String signerName, String signature) onSign;

  @override
  State<HandoverSignScreen> createState() => _HandoverSignScreenState();
}

class _HandoverSignScreenState extends State<HandoverSignScreen> {
  late final _checked = [for (final _ in widget.statements) false];
  late final _name = TextEditingController(text: widget.name);
  final _ink = SignatureController();
  bool _tried = false;
  bool _saving = false;
  String? _error;

  bool get _allChecked => _checked.every((c) => c);

  @override
  void initState() {
    super.initState();
    _ink.addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _name.dispose();
    _ink.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _tried = true);
    if (!_allChecked || !_ink.valid || _name.text.trim().isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.onSign(_name.text.trim(), _ink.path);
    if (!mounted) return;
    if (error == null) return Navigator.pop(context);
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget warn(String text) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(text, style: AppFonts.sans(size: 13, color: Tone.red.fg)),
    );

    final items = Panel(
      title: '${widget.items.length} akses diserahkan',
      child: Column(
        children: [
          for (final (i, a) in widget.items.indexed)
            ListLine(
              leading: Icon(a.kind.icon, size: 22, color: t.textMuted),
              title: a.name,
              subtitle: a.place.isEmpty ? 'Tanpa alamat' : a.place,
              last: i == widget.items.length - 1,
            ),
        ],
      ),
    );
    final statements = Panel(
      title: 'Pernyataan',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, s) in widget.statements.indexed)
            CheckLine(
              key: Key('sign-statement-$i'),
              title: s,
              value: _checked[i],
              onChanged: (v) => setState(() => _checked[i] = v),
            ),
          if (_tried && !_allChecked) warn('Centang semua pernyataan dulu.'),
        ],
      ),
    );
    final signature = Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FieldLabel('Nama lengkap', first: true),
          TextField(
            key: const Key('sign-name'),
            controller: _name,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => _changed(),
          ),
          if (_tried && _name.text.trim().isEmpty) warn('Isi nama lengkap.'),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Tanda tangan',
                  style: AppFonts.sans(weight: FontWeight.w500, color: t.text),
                ),
              ),
              if (_ink.strokes.isNotEmpty) LinkAction('Ulangi', key: const Key('sign-clear'), onTap: _ink.clear),
            ],
          ),
          const SizedBox(height: 8),
          SignaturePad(controller: _ink, invalid: _tried && !_ink.valid),
          if (_tried && !_ink.valid) warn('Tanda tangan di dalam kotak.'),
        ],
      ),
    );
    const gap = SizedBox(height: 20);

    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: Column(
          children: [
            PageHeader(
              title: 'Serah terima akses',
              subtitle: widget.customer,
              actions: [
                OutlinedButton(
                  key: const Key('sign-cancel'),
                  onPressed: _saving ? null : () => Navigator.pop(context),
                  child: const Text('Batal'),
                ),
                FilledButton.icon(
                  key: const Key('sign-submit'),
                  onPressed: _saving ? null : _submit,
                  icon: const Icon(HeroiconsOutline.check),
                  label: Text(_saving ? 'Menyimpan' : 'Saya terima'),
                ),
              ],
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) => SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null) ...[NoteBox(_error!, key: const Key('sign-error'), tone: Tone.red), gap],
                      const NoteBox('Berikan tablet ini ke pelanggan untuk dibaca dan ditandatangani.'),
                      gap,
                      if (c.maxWidth >= 1000)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: Column(children: [items, gap, signature])),
                            const SizedBox(width: 20),
                            Expanded(child: statements),
                          ],
                        )
                      else ...[
                        items,
                        gap,
                        statements,
                        gap,
                        signature,
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
