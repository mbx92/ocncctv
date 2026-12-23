import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../core/api/api_client.dart';
import '../core/format.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';
import 'toast.dart';

/// Kartu putih tanpa garis dengan judul opsional.
class Panel extends StatelessWidget {
  const Panel({super.key, this.title, this.badge, this.trailing, required this.child, this.padding, this.fill = false});

  final String? title;

  /// Label kecil di sebelah judul (mis. status).
  final Widget? badge;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry? padding;

  /// true = isi mengisi sisa tinggi panel (mis. tabel ber-scroll). Panel harus diberi tinggi terbatas.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final body = Padding(padding: padding ?? EdgeInsets.fromLTRB(24, title == null ? 20 : 8, 24, 20), child: child);
    return Material(
      color: t.surface,
      borderRadius: BorderRadius.circular(t.radiusPanel),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 16, 0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(child: PanelTitle(title!)),
                          if (badge != null) ...[const SizedBox(width: 10), badge!],
                        ],
                      ),
                    ),
                    if (trailing != null) Padding(padding: const EdgeInsets.only(right: 8), child: trailing),
                  ],
                ),
              ),
            ),
          if (fill) Expanded(child: body) else body,
        ],
      ),
    );
  }
}

class PanelTitle extends StatelessWidget {
  const PanelTitle(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: AppFonts.sans(size: 17, weight: FontWeight.w600, color: color ?? context.tokens.text, letterSpacing: -0.17),
  );
}

/// Satu panel gelap per halaman, untuk hal terpenting.
class NightPanel extends StatelessWidget {
  const NightPanel({
    super.key,
    required this.child,
    this.title,
    this.trailing,
    this.padding = const EdgeInsets.all(24),
  });

  static const text = Palette.white;
  static const muted = Color(0xFFA3AFB9);

  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: t.night,
      borderRadius: BorderRadius.circular(t.radiusPanel),
      clipBehavior: Clip.antiAlias,
      child: DefaultTextStyle.merge(
        style: AppFonts.sans(color: text),
        child: Padding(
          padding: padding,
          child: title == null
              ? child
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(child: PanelTitle(title!, color: text)),
                        ?trailing,
                      ],
                    ),
                    const SizedBox(height: 12),
                    child,
                  ],
                ),
        ),
      ),
    );
  }
}

/// Tombol sekunder di atas panel gelap.
ButtonStyle nightButtonStyle(BuildContext context) => OutlinedButton.styleFrom(
  backgroundColor: context.tokens.navActiveBg,
  foregroundColor: Palette.white,
  disabledForegroundColor: NightPanel.muted,
  side: BorderSide.none,
);

/// Baris nama dan nilai di panel ringkasan, terang atau gelap.
class SumRow extends StatelessWidget {
  const SumRow(this.label, this.value, {super.key, this.strong = false, this.night = false, this.color, this.valueKey});

  final String label;
  final String value;
  final bool strong;
  final bool night;
  final Color? color;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fg = night ? NightPanel.text : t.text;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: AppFonts.sans(
                weight: strong ? FontWeight.w600 : FontWeight.w400,
                color: strong ? fg : (night ? NightPanel.muted : t.textMuted),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: 5,
            child: Text(
              value,
              key: valueKey,
              textAlign: TextAlign.right,
              style: AppFonts.sans(size: strong ? 17 : 14, weight: FontWeight.w600, color: color ?? fg),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tautan biru kecil di kepala panel atau ujung baris.
class LinkAction extends StatelessWidget {
  const LinkAction(
    this.label, {
    super.key,
    required this.onTap,
    this.night = false,
    this.danger = false,
    this.flush = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool night;
  final bool danger;

  /// Tanpa jarak samping, supaya rata dengan tulisan di atas atau bawahnya.
  final bool flush;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: danger ? Palette.red600 : (night ? Accent.c400 : null),
      padding: EdgeInsets.symmetric(horizontal: flush ? 0 : 8),
      minimumSize: const Size(0, 40),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    onPressed: onTap,
    child: Text(label),
  );
}

/// Label kecil di atas angka / header kolom tabel.
class SmallLabel extends StatelessWidget {
  const SmallLabel(this.text, {super.key, this.textAlign, this.color});

  final String text;
  final TextAlign? textAlign;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: textAlign,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: AppFonts.sans(size: 12, color: color ?? context.tokens.textMuted),
  );
}

/// Nama kolom isian di atas kolomnya.
class Labeled extends StatelessWidget {
  const Labeled(this.label, this.child, {super.key});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppFonts.sans(weight: FontWeight.w500, color: context.tokens.text),
      ),
      const SizedBox(height: 8),
      child,
    ],
  );
}

/// Kolom isian yang membuka pemilih (tanggal, jam).
class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.text,
    required this.icon,
    required this.onTap,
    this.muted = false,
    this.onClear,
    this.clearKey,
  });

  final String text;
  final IconData icon;
  final VoidCallback? onTap;
  final bool muted;
  final VoidCallback? onClear;
  final Key? clearKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: t.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radiusControl),
        side: BorderSide(color: t.borderInput),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(t.radiusControl),
        child: SizedBox(
          height: 48,
          child: Row(
            children: [
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(color: muted ? t.textMuted : t.text),
                ),
              ),
              if (onClear != null)
                InkWell(
                  key: clearKey,
                  onTap: onClear,
                  child: SizedBox(
                    width: 40,
                    height: 48,
                    child: Icon(HeroiconsOutline.xMark, size: 16, color: t.textMuted, semanticLabel: 'Kosongkan'),
                  ),
                )
              else ...[
                Icon(icon, size: 18, color: t.textMuted),
                const SizedBox(width: 14),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

enum Tone {
  amber,
  sky,
  green,
  red,
  gray,
  violet,
  accent,
  teal;

  Color get bg => switch (this) {
    amber => Palette.amber100,
    sky || accent => Accent.c100,
    green || teal => Palette.green100,
    red => Palette.red100,
    violet => Palette.violet100,
    gray => InkColor.c100,
  };

  Color get fg => switch (this) {
    amber => Palette.amber800,
    sky || accent => Accent.c600,
    green || teal => Palette.green700,
    red => Palette.red700,
    violet => Palette.violet800,
    gray => InkColor.c600,
  };
}

/// Komponen "Badge status".
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.label, {super.key, required this.tone});

  final String label;
  final Tone tone;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(8)),
    child: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppFonts.sans(size: 12, weight: FontWeight.w500, color: tone.fg, height: 1.33),
    ),
  );
}

/// Kotak pesan di dalam dialog atau panel.
class NoteBox extends StatelessWidget {
  const NoteBox(this.text, {super.key, this.tone = Tone.accent});

  final String text;
  final Tone tone;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(12)),
    child: Text(text, style: AppFonts.sans(color: tone.fg, height: 1.4)),
  );
}

/// Kepala halaman: judul besar di atas kanvas, aksi di kanan, tab opsional di bawahnya.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.titleKey,
    this.subtitle,
    this.subtitleWidget,
    this.badge,
    this.back,
    this.onBack,
    this.actions = const [],
    this.bottom,
  });

  final String title;
  final Key? titleKey;
  final String? subtitle;

  /// Pengganti [subtitle], mis. pemilih bulan.
  final Widget? subtitleWidget;
  final Widget? badge;

  /// Tautan kembali di atas judul, mis. "RAB".
  final String? back;
  final VoidCallback? onBack;
  final List<Widget> actions;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          LayoutBuilder(
            builder: (context, c) => Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (back != null)
                        InkWell(
                          key: const Key('header-back'),
                          onTap: onBack,
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(0, 4, 10, 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(HeroiconsOutline.chevronLeft, size: 14, color: t.primaryText),
                                const SizedBox(width: 2),
                                Flexible(
                                  child: Text(
                                    back!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFonts.sans(weight: FontWeight.w500, color: t.primaryText),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      Text(
                        title,
                        key: titleKey,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.sans(size: 28, weight: FontWeight.w600, color: t.text, height: 1.21),
                      ),
                      if (subtitleWidget != null)
                        subtitleWidget!
                      else if (subtitle != null || badge != null)
                        Row(
                          children: [
                            if (subtitle != null)
                              Flexible(
                                child: Text(
                                  subtitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.sans(color: t.textMuted, height: 1.43),
                                ),
                              ),
                            if (badge != null) ...[if (subtitle != null) const SizedBox(width: 10), badge!],
                          ],
                        ),
                    ],
                  ),
                ),
                if (actions.isNotEmpty) ...[
                  const SizedBox(width: 16),
                  // Tombol turun ke baris berikutnya bila huruf besar atau layar sempit.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: c.maxWidth * 0.7),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: actions,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (bottom != null) ...[const SizedBox(height: 20), bottom!],
        ],
      ),
    );
  }
}

/// Tombol muat ulang di kepala halaman.
class RefreshButton extends StatelessWidget {
  const RefreshButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48), padding: EdgeInsets.zero),
    onPressed: onPressed,
    child: const Icon(HeroiconsOutline.arrowPath, semanticLabel: 'Muat ulang'),
  );
}

/// Isi halaman saat memuat / gagal memuat.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) => const Center(child: CircularProgressIndicator());
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final message = error is ApiException ? (error as ApiException).message : 'Terjadi kesalahan: $error';
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(HeroiconsOutline.signalSlash, size: 40, color: t.textMuted),
            const SizedBox(height: 12),
            Text(
              'Gagal memuat data',
              style: AppFonts.sans(size: 16, weight: FontWeight.w600, color: t.text),
            ),
            const SizedBox(height: 4),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppFonts.sans(size: 13, color: t.textMuted),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(HeroiconsOutline.arrowPath, size: 16),
                label: const Text('Coba lagi'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Isi yang kosong: belum ada data, atau tidak ada yang cocok dengan pencarian.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.text, this.action});

  final IconData icon;
  final String title;
  final String? text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 30,
                backgroundColor: t.surfaceMuted,
                child: Icon(icon, size: 26, color: t.textMuted),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: AppFonts.sans(size: 17, weight: FontWeight.w600, color: t.text),
              ),
              if (text != null) ...[
                const SizedBox(height: 4),
                Text(
                  text!,
                  textAlign: TextAlign.center,
                  style: AppFonts.sans(color: t.textMuted, height: 1.45),
                ),
              ],
              if (action != null) ...[const SizedBox(height: 16), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Alamat halaman yang tidak dikenal.
class NotFoundView extends StatelessWidget {
  const NotFoundView({super.key});

  @override
  Widget build(BuildContext context) => const EmptyState(
    icon: HeroiconsOutline.magnifyingGlass,
    title: 'Halaman tidak ditemukan',
    text: 'Pilih menu di kiri untuk melanjutkan.',
  );
}

/// Satu tab di [TabStrip].
class TabItem<T> {
  const TabItem(this.value, this.label, {this.count, this.key});

  final T value;
  final String label;
  final int? count;
  final Key? key;
}

/// Baris tab: dasar abu, pilihan aktif putih. Bergeser mendatar bila tidak muat.
class TabStrip<T> extends StatelessWidget {
  const TabStrip({super.key, required this.items, required this.value, required this.onChanged, this.expand = false});

  final List<TabItem<T>> items;
  final T value;
  final ValueChanged<T> onChanged;

  /// Penuhi lebar yang tersedia (di dalam dialog).
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget tab(TabItem<T> i) {
      final active = i.value == value;
      return Semantics(
        selected: active,
        button: true,
        child: Material(
          color: active ? t.tabActive : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            key: i.key,
            borderRadius: BorderRadius.circular(9),
            onTap: () => onChanged(i.value),
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: expand ? Alignment.center : null,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      i.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.sans(
                        weight: active ? FontWeight.w600 : FontWeight.w500,
                        color: active ? t.text : t.textMuted,
                      ),
                    ),
                  ),
                  if (i.count != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      '${i.count}',
                      style: AppFonts.sans(
                        size: 12,
                        weight: FontWeight.w500,
                        color: active ? t.primaryText : t.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    final row = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: [
        for (final i in items)
          if (expand) Expanded(child: tab(i)) else _KeepInView(active: i.value == value, child: tab(i)),
      ],
    );
    final box = Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: t.track, borderRadius: BorderRadius.circular(t.radiusControl)),
      child: expand
          ? row
          : ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: row),
            ),
    );
    return expand ? box : Align(alignment: Alignment.centerLeft, widthFactor: 1, heightFactor: 1, child: box);
  }
}

/// Tab yang sedang dipilih digulir supaya terlihat di layar sempit.
class _KeepInView extends StatefulWidget {
  const _KeepInView({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_KeepInView> createState() => _KeepInViewState();
}

class _KeepInViewState extends State<_KeepInView> {
  @override
  void initState() {
    super.initState();
    if (widget.active) _reveal();
  }

  @override
  void didUpdateWidget(_KeepInView old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _reveal();
  }

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box != null) Scrollable.maybeOf(context, axis: Axis.horizontal)?.position.ensureVisible(box, alignment: 0.5);
  });

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Pilihan lepas yang bisa turun baris (kategori, merek).
class PillChip extends StatelessWidget {
  const PillChip({super.key, required this.label, required this.selected, required this.onTap, this.count, this.icon});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? count;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fg = selected ? t.primaryText : t.text;
    return Material(
      color: selected ? t.primarySoft : t.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radiusControl),
        side: BorderSide(color: selected ? t.primarySoft : t.borderInput),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(t.radiusControl),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: 6)],
              Text(
                label,
                style: AppFonts.sans(weight: FontWeight.w500, color: fg),
              ),
              if (count != null) ...[
                const SizedBox(width: 8),
                Text('$count', style: AppFonts.sans(size: 12, color: selected ? fg : t.textMuted)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Pengatur jumlah: kurang, nilai, tambah.
class QtyStepper extends StatelessWidget {
  const QtyStepper({
    super.key,
    required this.child,
    this.onMinus,
    this.onPlus,
    this.minusKey,
    this.plusKey,
    this.width = 152,
    this.removes = false,
  });

  final Widget child;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;
  final Key? minusKey;
  final Key? plusKey;
  final double width;

  /// true = ketukan kurang berikutnya menghapus baris (ikonnya jadi tempat sampah).
  final bool removes;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget button(IconData icon, VoidCallback? onTap, Key? key, String label) => InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(t.radiusControl),
      child: SizedBox(
        width: 40,
        height: 44,
        child: Icon(icon, size: 16, color: onTap == null ? t.borderInput : t.primaryText, semanticLabel: label),
      ),
    );
    return Material(
      color: t.surfaceMuted,
      borderRadius: BorderRadius.circular(t.radiusControl),
      child: SizedBox(
        width: width,
        child: Row(
          children: [
            button(
              removes ? HeroiconsOutline.trash : HeroiconsOutline.minus,
              onMinus,
              minusKey,
              removes ? 'Hapus' : 'Kurangi',
            ),
            Expanded(child: Center(child: child)),
            button(HeroiconsOutline.plus, onPlus, plusKey, 'Tambah'),
          ],
        ),
      ),
    );
  }
}

/// Dua cincin: uang masuk (luar) dan laba (dalam), 0 sampai 1.
class RingGauge extends StatelessWidget {
  const RingGauge({
    super.key,
    required this.outer,
    this.inner,
    required this.value,
    required this.caption,
    this.size = 168,
  });

  final double outer;
  final double? inner;
  final String value;
  final String caption;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _RingPainter(outer: outer, inner: inner, track: InkColor.c700, stroke: size * 0.1),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: AppFonts.sans(size: size * 0.125, weight: FontWeight.w600, color: Palette.white),
            ),
            Text(caption, style: AppFonts.sans(size: 12, color: NightPanel.muted)),
          ],
        ),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.outer, this.inner, required this.track, required this.stroke});

  final double outer;
  final double? inner;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    void ring(double r, double v, Color c) {
      final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: r);
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke;
      canvas.drawArc(rect, 0, 2 * math.pi, false, p..color = track);
      // Mulai di kanan atas seperti celah logo OCN.
      if (v > 0) canvas.drawArc(rect, -math.pi / 4, 2 * math.pi * v.clamp(0, 1), false, p..color = c);
    }

    final r = size.width / 2 - stroke / 2;
    ring(r, outer, Accent.c400);
    if (inner != null) ring(r - stroke * 1.45, inner!, Palette.green400);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.outer != outer || o.inner != inner || o.track != track;
}

/// Cincin kecil di baris daftar proyek.
class MiniRing extends StatelessWidget {
  const MiniRing(this.value, {super.key, this.size = 32});

  final double value;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CircularProgressIndicator(
      value: value.clamp(0, 1),
      strokeWidth: size * 0.16,
      strokeAlign: BorderSide.strokeAlignInside,
      color: Accent.c500,
      backgroundColor: context.tokens.track,
    ),
  );
}

/// Baris daftar di dalam panel: judul, keterangan, isi kanan, garis di bawah.
class ListLine extends StatelessWidget {
  const ListLine({
    super.key,
    required this.title,
    this.subtitle,
    this.subtitleColor,
    this.leading,
    this.trailing,
    this.value,
    this.badge,
    this.last = false,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(vertical: 12),
  });

  final String title;
  final String? subtitle;
  final Color? subtitleColor;
  final Widget? leading;
  final Widget? trailing;
  final String? value;
  final Widget? badge;
  final bool last;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final row = DecoratedBox(
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: t.border)),
      ),
      child: Padding(
        padding: padding,
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.sans(weight: FontWeight.w600, color: t.text),
                        ),
                      ),
                      if (badge != null) ...[const SizedBox(width: 8), badge!],
                    ],
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.sans(size: 12, color: subtitleColor ?? t.textMuted, height: 1.4),
                    ),
                ],
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: 12),
              Text(
                value!,
                style: AppFonts.sans(weight: FontWeight.w500, color: t.text),
              ),
            ],
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
          ],
        ),
      ),
    );
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}

/// Nama, nilai, dan batang biru di bawahnya.
class BarLine extends StatelessWidget {
  const BarLine(this.label, this.value, this.share, {super.key});

  final String label;
  final String value;
  final double share;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label, style: AppFonts.sans(color: t.text)),
              ),
              const SizedBox(width: 12),
              Text(
                value,
                style: AppFonts.sans(weight: FontWeight.w500, color: t.text),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: share.clamp(0, 1),
              minHeight: 8,
              backgroundColor: Colors.transparent,
              color: Accent.c500,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ),
    );
  }
}

/// Baris yang bisa dipilih di daftar kiri (proyek, penjualan, paket).
class SelectableTile extends StatelessWidget {
  const SelectableTile({super.key, required this.selected, required this.onTap, required this.child});

  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      selected: selected,
      child: Material(
        color: selected ? t.primarySoft : Colors.transparent,
        borderRadius: BorderRadius.circular(t.radiusControl),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(t.radiusControl),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11), child: child),
        ),
      ),
    );
  }
}

/// Bulan aktif dengan panah kiri kanan, di bawah judul halaman.
class MonthStepper extends StatelessWidget {
  const MonthStepper({
    super.key,
    required this.label,
    required this.onPrev,
    required this.onNext,
    this.prevKey,
    this.nextKey,
  });

  final String label;
  final VoidCallback onPrev;
  final VoidCallback? onNext;
  final Key? prevKey;
  final Key? nextKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget arrow(IconData i, VoidCallback? onTap, Key? key, String s) => InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 32,
        height: 32,
        child: Icon(i, size: 15, color: onTap == null ? t.borderInput : t.textMuted, semanticLabel: s),
      ),
    );
    return Transform.translate(
      offset: const Offset(-8, 0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          arrow(HeroiconsOutline.chevronLeft, onPrev, prevKey, 'Bulan sebelumnya'),
          Text(label, style: AppFonts.sans(color: t.textMuted)),
          arrow(HeroiconsOutline.chevronRight, onNext, nextKey, 'Bulan berikutnya'),
        ],
      ),
    );
  }
}

/// Judul kolom isian di dialog, lengkap dengan jaraknya.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.first = false});

  final String text;

  /// Tanpa jarak atas (kolom pertama).
  final bool first;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: first ? 0 : 16, bottom: 8),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppFonts.sans(weight: FontWeight.w500, color: context.tokens.text),
    ),
  );
}

/// Kerangka dialog isian: judul, isi yang bisa digulir, lalu Batal dan Simpan.
class FormDialog extends StatelessWidget {
  const FormDialog({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
    required this.onSave,
    this.saving = false,
    this.saveLabel = 'Simpan',
    this.saveIcon = HeroiconsOutline.check,
    this.saveKey,
    this.error,
    this.errorKey,
    this.width = 520,
    this.danger = false,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;
  final VoidCallback? onSave;
  final bool saving;
  final String saveLabel;
  final IconData saveIcon;
  final Key? saveKey;
  final String? error;
  final Key? errorKey;
  final double width;
  final bool danger;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title),
        if (subtitle != null && subtitle!.isNotEmpty)
          Text(subtitle!, style: AppFonts.sans(color: context.tokens.textMuted, height: 1.45)),
      ],
    ),
    content: SizedBox(
      width: width,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...children,
            if (error != null) ...[const SizedBox(height: 16), NoteBox(error!, key: errorKey, tone: Tone.red)],
          ],
        ),
      ),
    ),
    actions: [
      OutlinedButton(onPressed: saving ? null : () => Navigator.pop(context), child: const Text('Batal')),
      FilledButton.icon(
        key: saveKey,
        style: danger ? FilledButton.styleFrom(backgroundColor: Palette.redSolid) : null,
        onPressed: saving ? null : onSave,
        icon: Icon(saveIcon),
        label: Text(saving ? 'Menyimpan' : saveLabel),
      ),
    ],
  );
}

/// Dua kolom isian sejajar.
class FieldPair extends StatelessWidget {
  const FieldPair(this.left, this.right, {super.key, this.leftFlex = 1, this.rightFlex = 1});

  final Widget left;
  final Widget right;
  final int leftFlex;
  final int rightFlex;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(flex: leftFlex, child: left),
      const SizedBox(width: 16),
      Expanded(flex: rightFlex, child: right),
    ],
  );
}

/// Dialog ya/tidak. Mengembalikan true bila dikonfirmasi.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmText,
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Text(message)),
      actions: [
        OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
        FilledButton(
          key: const Key('confirm-ok'),
          style: danger ? FilledButton.styleFrom(backgroundColor: Palette.redSolid) : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmText),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Pesan singkat sebagai toast di kanan atas (lihat [ToastHost]).
void showMessage(BuildContext context, String text, {bool error = false, bool info = false}) {
  showToast(context, text, kind: error ? ToastKind.error : (info ? ToastKind.info : ToastKind.success));
}

/// Input angka dengan titik ribuan saat diketik: "1050000" → "1.050.000".
class ThousandsFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final text = formatNumber(int.parse(digits));
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// "1.050.000" → 1050000 (kosong = 0).
int parseDigits(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

/// Baris tab dari sebuah enum.
class SegmentedTabs<T extends Enum> extends StatelessWidget {
  const SegmentedTabs({
    super.key,
    required this.values,
    required this.value,
    required this.label,
    required this.onChanged,
    required this.keyPrefix,
    this.count,
    this.expand = false,
  });

  final List<T> values;
  final T value;
  final String Function(T) label;
  final int? Function(T)? count;
  final ValueChanged<T> onChanged;
  final String keyPrefix;
  final bool expand;

  @override
  Widget build(BuildContext context) => TabStrip<T>(
    expand: expand,
    value: value,
    onChanged: onChanged,
    items: [for (final v in values) TabItem(v, label(v), count: count?.call(v), key: Key('$keyPrefix-${v.name}'))],
  );
}

/// Satu angka di [StatStrip].
class Stat {
  const Stat(this.label, this.value, {this.note, this.noteTone, this.valueColor, this.valueKey});

  final String label;
  final String value;
  final String? note;
  final Tone? noteTone;
  final Color? valueColor;
  final Key? valueKey;
}

/// Angka ringkas dalam satu kartu, empat sebaris (dua sebaris bila sempit).
class StatStrip extends StatelessWidget {
  const StatStrip(this.items, {super.key, this.perRow});

  final List<Stat> items;
  final int? perRow;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget cell(Stat s) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SmallLabel(s.label),
        const SizedBox(height: 4),
        SizedBox(
          height: 30,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              s.value,
              key: s.valueKey,
              style: AppFonts.sans(size: 22, weight: FontWeight.w600, color: s.valueColor ?? t.text),
            ),
          ),
        ),
        if (s.note != null) ...[const SizedBox(height: 2), SmallLabel(s.note!, color: s.noteTone?.fg)],
      ],
    );
    return Panel(
      child: LayoutBuilder(
        builder: (context, c) {
          final n = perRow ?? (c.maxWidth < 620 && items.length > 3 ? 2 : items.length);
          return Column(
            children: [
              for (var i = 0; i < items.length; i += n) ...[
                if (i > 0) const SizedBox(height: 18),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var k = i; k < i + n; k++) ...[
                      if (k > i) const SizedBox(width: 16),
                      Expanded(child: k < items.length ? cell(items[k]) : const SizedBox()),
                    ],
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Baris kartu dengan lebar sama dan tinggi sama (setinggi kartu tertinggi), jarak tetap.
class EqualRow extends StatelessWidget {
  const EqualRow({super.key, required this.children, this.spacing = 16});

  final List<Widget> children;
  final double spacing;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, w) in children.indexed) ...[if (i > 0) SizedBox(width: spacing), Expanded(child: w)],
      ],
    ),
  );
}

/// Satu pilihan untuk [AppSelect].
class SelectOption<T> {
  const SelectOption(this.value, this.label, {this.subtitle});

  final T value;
  final String label;
  final String? subtitle;
}

/// Dropdown bergaya OCN: menu membulat dengan bayangan, ikon chevron, pilihan aktif ditandai
/// warna primer + centang, teks panjang terpotong rapi. Dipakai untuk semua pilihan di tablet.
class AppSelect<T> extends StatelessWidget {
  const AppSelect({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.label,
    this.hint,
    this.prefixIcon,
  });

  final List<SelectOption<T>> options;
  final T? value;

  /// null = nonaktif (hanya baca).
  final ValueChanged<T?>? onChanged;
  final String? label;
  final String? hint;
  final IconData? prefixIcon;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final known = options.any((o) => o.value == value);
    final field = DropdownButtonFormField<T>(
      initialValue: known ? value : null,
      isExpanded: true,
      onChanged: onChanged,
      borderRadius: BorderRadius.circular(t.radiusControl),
      dropdownColor: t.surface,
      elevation: 8,
      menuMaxHeight: 380,
      icon: Icon(HeroiconsOutline.chevronDown, color: onChanged == null ? t.border : t.textMuted),
      style: AppFonts.sans(size: 14, color: t.text),
      decoration: InputDecoration(
        prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, size: 18),
        contentPadding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      ),
      hint: hint == null ? null : Text(hint!, style: AppFonts.sans(size: 14, color: t.textMuted)),
      // Isi kolom saat tertutup: label saja, tanpa centang.
      selectedItemBuilder: (_) => [
        for (final o in options)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(o.label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
      ],
      items: [
        for (final o in options)
          DropdownMenuItem<T>(
            value: o.value,
            child: _SelectRow(option: o, selected: o.value == value),
          ),
      ],
    );
    return label == null ? field : Labeled(label!, field);
  }
}

class _SelectRow<T> extends StatelessWidget {
  const _SelectRow({required this.option, required this.selected});

  final SelectOption<T> option;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      children: [
        Container(
          width: 3,
          height: 20,
          margin: const EdgeInsets.only(right: 10),
          decoration: BoxDecoration(
            color: selected ? t.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                option.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.sans(
                  size: 14,
                  weight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? t.primaryText : t.text,
                ),
              ),
              if (option.subtitle != null)
                Text(
                  option.subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(size: 12, color: t.textMuted),
                ),
            ],
          ),
        ),
        if (selected) Icon(HeroiconsOutline.check, size: 18, color: t.primary),
      ],
    );
  }
}
