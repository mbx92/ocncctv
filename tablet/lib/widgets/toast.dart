import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';

/// Toast pengganti snackbar (Penpot "12 · Tablet · Toast").
/// Mengambang di kanan atas di atas app bar, bertumpuk seperti kartu: terbaru di depan.
enum ToastKind { success, error, info }

class _Tone {
  const _Tone(this.fg, this.bg);
  final Color fg;
  final Color bg;
}

const _tones = {
  ToastKind.success: _Tone(Palette.green700, Palette.green100),
  ToastKind.error: _Tone(Color(0xFFB42318), Color(0xFFFEE4E2)),
  ToastKind.info: _Tone(Accent.c500, Accent.c100),
};

const _maxToasts = 3;
const _width = 360.0;

class _Entry {
  _Entry(this.id, this.text, this.kind);
  final int id;
  final String text;
  final ToastKind kind;
  Timer? timer;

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

class ToastHostState extends State<ToastHost> {
  final _items = <_Entry>[];
  var _seq = 0;
  var _expanded = false;
  var _held = false;

  bool get _paused => _expanded || _held;

  void show(String text, ToastKind kind) {
    setState(() {
      _items.insert(0, _Entry(++_seq, text, kind));
      while (_items.length > _maxToasts) {
        _items.removeLast().timer?.cancel();
      }
    });
    _sync();
  }

  /// Jalankan / tahan hitung mundur semua toast. Setelah ditahan, hitungan mulai lagi dari awal.
  void _sync() {
    for (final e in _items) {
      if (_paused) {
        e.timer?.cancel();
        e.timer = null;
      } else {
        e.timer ??= Timer(e.life, () => _remove(e));
      }
    }
  }

  void _remove(_Entry e) {
    e.timer?.cancel();
    if (!mounted) return;
    setState(() {
      _items.remove(e);
      if (_items.length <= 1) _expanded = false;
    });
    _sync();
  }

  void _setExpanded(bool v) {
    if (_expanded == v) return;
    setState(() => _expanded = v);
    _sync();
  }

  void _hold(bool v) {
    if (_held == v) return;
    setState(() => _held = v);
    _sync();
  }

  @override
  void dispose() {
    for (final e in _items) {
      e.timer?.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (_expanded)
          Positioned.fill(
            child: GestureDetector(
              key: const Key('toast-backdrop'),
              behavior: HitTestBehavior.opaque,
              onTap: () => _setExpanded(false),
            ),
          ),
        if (_items.isNotEmpty)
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
                child: KeyedSubtree(key: const Key('toast-stack'), child: _expanded ? _list() : _deck()),
              ),
            ),
          ),
      ],
    );
  }

  Widget _card(_Entry e, {required bool progress}) => _ToastCard(
    key: ValueKey('toast-${e.id}'),
    entry: e,
    progress: progress && ToastHost.animateProgress && !_paused,
    onClose: () => _remove(e),
    onTap: _items.length > 1 && !_expanded ? () => _setExpanded(true) : null,
  );

  Widget _deck() {
    final behind = math.min(_items.length - 1, _maxToasts - 1);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var i = behind; i >= 1; i--)
          Positioned(
            left: 12.0 * i,
            right: 12.0 * i,
            top: 10.0 * i,
            bottom: -10.0 * i,
            child: Opacity(
              opacity: 1 - 0.25 * i,
              child: Container(key: const Key('toast-behind'), decoration: _cardDecoration(soft: true)),
            ),
          ),
        _card(_items.first, progress: true),
      ],
    );
  }

  Widget _list() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final e in _items)
        Padding(padding: const EdgeInsets.only(bottom: 10), child: _card(e, progress: false)),
    ],
  );
}

BoxDecoration _cardDecoration({bool soft = false}) => BoxDecoration(
  color: Palette.white,
  borderRadius: BorderRadius.circular(8),
  border: Border.all(color: InkColor.c100),
  boxShadow: soft
      ? const [BoxShadow(color: Color(0x1F1F2429), blurRadius: 12, offset: Offset(0, 4), spreadRadius: -2)]
      : const [
          BoxShadow(color: Color(0x291F2429), blurRadius: 24, offset: Offset(0, 8), spreadRadius: -4),
          BoxShadow(color: Color(0x0F1F2429), blurRadius: 2, offset: Offset(0, 1)),
        ],
);

class _ToastCard extends StatelessWidget {
  const _ToastCard({super.key, required this.entry, required this.progress, required this.onClose, this.onTap});

  final _Entry entry;
  final bool progress;
  final VoidCallback onClose;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tone = _tones[entry.kind]!;
    final card = Container(
      key: Key('toast-${entry.kind.name}'),
      decoration: _cardDecoration(),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: Stack(
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 4, color: tone.fg),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 13, 4, 13),
                      child: Row(
                        children: [
                          _ToastIcon(kind: entry.kind, tone: tone),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              entry.text,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.sans(size: 14, weight: FontWeight.w500, color: InkColor.c900, height: 1.4),
                            ),
                          ),
                          GestureDetector(
                            key: const Key('toast-close'),
                            behavior: HitTestBehavior.opaque,
                            onTap: onClose,
                            child: const SizedBox(
                              width: 36,
                              height: 32,
                              child: Icon(Icons.close_rounded, size: 18, color: InkColor.c400),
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
                left: 4,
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
      child: GestureDetector(
        onTap: onTap,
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
        ToastKind.success => Icon(Icons.check_rounded, size: 16, color: tone.fg),
        ToastKind.error => Icon(Icons.priority_high_rounded, size: 16, color: tone.fg),
        ToastKind.info => Text('i', style: AppFonts.sans(size: 14, weight: FontWeight.w700, color: tone.fg, height: 1)),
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
