import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';

/// Toast pengganti snackbar (Penpot "12 · Tablet · Toast").
/// Mengambang di kanan atas di atas app bar; satu toast saja, pesan baru menggantikan yang lama.
enum ToastKind { success, error, info }

class _Tone {
  const _Tone(this.fg, this.bg);
  final Color fg;
  final Color bg;
}

_Tone _toneOf(ToastKind k) => switch (k) {
  ToastKind.success => _Tone(Palette.green700, Palette.green100),
  ToastKind.error => _Tone(Palette.red700, Palette.red100),
  ToastKind.info => _Tone(Accent.c500, Accent.c100),
};

const _width = 360.0;

class _Entry {
  _Entry(this.id, this.text, this.kind);
  final int id;
  final String text;
  final ToastKind kind;

  Duration get life => kind == ToastKind.error ? const Duration(seconds: 5) : const Duration(seconds: 3);
}

/// Pasang sekali di atas navigator (MaterialApp.builder). [showToast] mencarinya lewat context.
class ToastHost extends StatefulWidget {
  const ToastHost({super.key, required this.child});

  final Widget child;

  /// Garis sisa waktu dianimasikan per frame; dimatikan di test agar pumpAndSettle tidak menunggu.
  static bool animateProgress = true;

  @override
  State<ToastHost> createState() => ToastHostState();
}

/// Satu toast saja di layar: pesan baru menggantikan yang lama (tanpa tumpukan).
class ToastHostState extends State<ToastHost> {
  _Entry? _current;
  Timer? _timer;
  var _seq = 0;
  var _held = false;

  void show(String text, ToastKind kind) {
    setState(() => _current = _Entry(++_seq, text, kind));
    _restart();
  }

  /// Hitung mundur ditahan selama toast disentuh; setelah dilepas mulai lagi dari awal.
  void _restart() {
    _timer?.cancel();
    _timer = null;
    final e = _current;
    if (e == null || _held) return;
    _timer = Timer(e.life, () => _remove(e));
  }

  void _remove(_Entry e) {
    if (!mounted || _current != e) return;
    _timer?.cancel();
    setState(() {
      _current = null;
      _held = false;
    });
  }

  void _hold(bool v) {
    if (_held == v) return;
    setState(() => _held = v);
    _restart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = _current;
    return Stack(
      children: [
        widget.child,
        if (e != null)
          Positioned(
            top: 12,
            right: 24,
            width: math.min(_width, MediaQuery.sizeOf(context).width - 48),
            child: Material(
              type: MaterialType.transparency,
              child: Listener(
                onPointerDown: (_) => _hold(true),
                onPointerUp: (_) => _hold(false),
                onPointerCancel: (_) => _hold(false),
                child: _ToastCard(
                  key: ValueKey('toast-${e.id}'),
                  entry: e,
                  progress: ToastHost.animateProgress && !_held,
                  onClose: () => _remove(e),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

BoxDecoration _cardDecoration(OcnTokens t) => BoxDecoration(
  color: t.surface,
  borderRadius: BorderRadius.circular(14),
  border: Border.all(color: t.border),
  boxShadow: const [
    BoxShadow(color: Color(0x291F2429), blurRadius: 24, offset: Offset(0, 8), spreadRadius: -4),
    BoxShadow(color: Color(0x0F1F2429), blurRadius: 2, offset: Offset(0, 1)),
  ],
);

class _ToastCard extends StatelessWidget {
  const _ToastCard({super.key, required this.entry, required this.progress, required this.onClose});

  final _Entry entry;
  final bool progress;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final tone = _toneOf(entry.kind);
    final card = Container(
      key: Key('toast-${entry.kind.name}'),
      decoration: _cardDecoration(context.tokens),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Stack(
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
                      child: Row(
                        children: [
                          _ToastIcon(kind: entry.kind, tone: tone),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              entry.text,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.sans(
                                size: 14,
                                weight: FontWeight.w500,
                                color: context.tokens.text,
                                height: 1.4,
                              ),
                            ),
                          ),
                          GestureDetector(
                            key: const Key('toast-close'),
                            behavior: HitTestBehavior.opaque,
                            onTap: onClose,
                            child: SizedBox(
                              width: 36,
                              height: 32,
                              child: Icon(HeroiconsOutline.xMark, size: 18, color: InkColor.c400),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (progress)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 3,
                child: _Countdown(key: ValueKey('countdown-${entry.id}'), duration: entry.life, color: tone.fg),
              ),
          ],
        ),
      ),
    );

    return Dismissible(
      key: ValueKey('dismiss-${entry.id}'),
      direction: DismissDirection.startToEnd,
      onDismissed: (_) => onClose(),
      child: TweenAnimationBuilder<double>(
        key: ValueKey('enter-${entry.id}'),
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        builder: (context, v, child) => Opacity(
          opacity: v,
          child: Transform.translate(offset: Offset(16 * (1 - v), 0), child: child),
        ),
        child: card,
      ),
    );
  }
}

class _ToastIcon extends StatelessWidget {
  const _ToastIcon({required this.kind, required this.tone});

  final ToastKind kind;
  final _Tone tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: tone.bg, shape: BoxShape.circle),
      child: switch (kind) {
        ToastKind.success => Icon(HeroiconsOutline.check, size: 16, color: tone.fg),
        ToastKind.error => Icon(HeroiconsOutline.exclamationCircle, size: 16, color: tone.fg),
        ToastKind.info => Text(
          'i',
          style: AppFonts.sans(size: 14, weight: FontWeight.w700, color: tone.fg, height: 1),
        ),
      },
    );
  }
}

/// Garis tipis sisa waktu: penuh → kosong selama umur toast.
class _Countdown extends StatefulWidget {
  const _Countdown({super.key, required this.duration, required this.color});

  final Duration duration;
  final Color color;

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: widget.duration, value: 1)..reverse();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: _c.value,
        child: ColoredBox(color: widget.color.withValues(alpha: 0.35)),
      ),
    );
  }
}

/// Tampilkan toast dari mana saja di bawah [ToastHost].
void showToast(BuildContext context, String text, {ToastKind kind = ToastKind.success}) {
  if (!context.mounted) return;
  context.findAncestorStateOfType<ToastHostState>()?.show(text, kind);
}
