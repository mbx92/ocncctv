import 'package:flutter/material.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';
import 'common.dart';

class MenuAction {
  const MenuAction(this.label, this.onTap, {this.danger = false});

  final String label;
  final VoidCallback? onTap;
  final bool danger;
}

/// Tombol titik tiga. Tidak tampil bila tidak ada aksi.
class RowMenu extends StatelessWidget {
  const RowMenu(this.items, {super.key, required this.tooltip, this.outlined = false});

  /// null dilewati, supaya aksi bersyarat mudah ditulis.
  final List<MenuAction?> items;
  final String tooltip;

  /// Berbingkai putih, untuk kepala halaman.
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final list = items.nonNulls.toList();
    if (list.isEmpty) return const SizedBox(width: 48);
    final icon = Icon(HeroiconsOutline.ellipsisVertical, size: 20, color: t.text);
    return PopupMenuButton<VoidCallback>(
      tooltip: tooltip,
      icon: outlined ? null : icon,
      onSelected: (f) => f(),
      itemBuilder: (_) => [
        for (final a in list)
          PopupMenuItem(
            value: a.onTap,
            enabled: a.onTap != null,
            child: Text(
              a.label,
              style: a.danger ? AppFonts.sans(color: t.isDark ? Palette.red300 : Palette.red600) : null,
            ),
          ),
      ],
      child: outlined
          ? Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(t.radiusControl),
                border: Border.all(color: t.borderInput),
              ),
              child: icon,
            )
          : null,
    );
  }
}

/// Ujung baris tabel: satu tombol utama lalu menu. Label menyusut saat huruf perangkat diperbesar.
class RowActions extends StatelessWidget {
  const RowActions({super.key, this.label, this.onPressed, this.buttonKey, required this.tooltip, required this.menu});

  final String? label;
  final VoidCallback? onPressed;
  final Key? buttonKey;
  final String tooltip;
  final List<MenuAction?> menu;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (label != null)
        Flexible(
          child: OutlinedButton(
            key: buttonKey,
            onPressed: onPressed,
            child: Text(label!, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      RowMenu(menu, tooltip: tooltip),
    ],
  );
}

/// Layar tegak: tabel memakai kolom lebih sedikit dan aksi tambahan pindah ke menu.
bool isNarrow(BuildContext context) => MediaQuery.sizeOf(context).width < 1100;

/// Baris alat di atas tabel: tab di kiri, saringan di kanan. Di layar tegak saringan turun sebaris penuh.
class ToolRow extends StatelessWidget {
  const ToolRow({super.key, required this.leading, required this.tools});

  final Widget leading;
  final List<({double width, Widget child})> tools;

  @override
  Widget build(BuildContext context) {
    final narrow = isNarrow(context) && tools.length > 1;
    final right = [
      for (final (i, t) in tools.indexed) ...[
        if (i > 0) const SizedBox(width: 12),
        if (narrow) Expanded(child: t.child) else SizedBox(width: t.width, child: t.child),
      ],
    ];
    if (!narrow) return Row(children: [leading, const Spacer(), ...right]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        leading,
        const SizedBox(height: 12),
        Row(children: right),
      ],
    );
  }
}

/// Merah yang terbaca di tema terang maupun gelap.
Color dangerText(BuildContext context) => context.tokens.isDark ? Palette.red300 : Palette.red600;

/// Warna catatan kecil menurut tingkatnya; null memakai warna redup biasa.
Color? noteColor(BuildContext context, Tone tone) => switch (tone) {
  Tone.red => dangerText(context),
  Tone.amber => context.tokens.isDark ? Palette.amber400 : const Color(0xFF92580C),
  _ => null,
};

/// Isi sel tabel dua baris dengan warna keterangan.
class CellNote extends StatelessWidget {
  const CellNote(this.text, this.note, {super.key, this.noteColor, this.strong = false, this.right = false});

  final String text;
  final String note;
  final Color? noteColor;
  final bool strong;
  final bool right;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final align = right ? TextAlign.right : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: right ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          text.isEmpty ? '-' : text,
          textAlign: align,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppFonts.sans(weight: strong ? FontWeight.w600 : FontWeight.w400, color: t.text),
        ),
        if (note.isNotEmpty)
          Text(
            note,
            textAlign: align,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.sans(size: 12, color: noteColor ?? t.textMuted, height: 1.4),
          ),
      ],
    );
  }
}

/// Dua kolom 2 banding 1 di layar lebar, satu kolom di layar tegak.
class SplitColumns extends StatelessWidget {
  const SplitColumns({super.key, required this.left, required this.right, this.breakpoint = 960});

  final List<Widget> left;
  final List<Widget> right;
  final double breakpoint;

  static Widget stack(List<Widget> items) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, w) in items.indexed) ...[if (i > 0) const SizedBox(height: 20), w],
    ],
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => c.maxWidth < breakpoint || right.isEmpty || left.isEmpty
        ? stack([...left, ...right])
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 2, child: stack(left)),
              const SizedBox(width: 20),
              Expanded(child: stack(right)),
            ],
          ),
  );
}

/// Panel berisi daftar nama dan nilai.
class InfoPanel extends StatelessWidget {
  const InfoPanel(this.title, this.rows, {super.key, this.trailing, this.footer, this.after = const []});

  final String title;
  final List<(String, String)> rows;
  final Widget? trailing;
  final String? footer;
  final List<Widget> after;

  @override
  Widget build(BuildContext context) => Panel(
    title: title,
    trailing: trailing,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (k, v) in rows) SumRow(k, v),
        ...after,
        if (footer != null) ...[const SizedBox(height: 8), Hint(footer!)],
      ],
    ),
  );
}

/// Keterangan kecil di bawah panel atau tabel.
class Hint extends StatelessWidget {
  const Hint(this.text, {super.key, this.night = false});

  final String text;
  final bool night;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: AppFonts.sans(size: 13, color: night ? NightPanel.muted : context.tokens.textMuted, height: 1.45),
  );
}

/// Paragraf biasa di dalam panel.
class BodyText extends StatelessWidget {
  const BodyText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: AppFonts.sans(color: context.tokens.text, height: 1.5));
}

/// Panel dengan satu kalimat saat isinya masih kosong.
class EmptyPanel extends StatelessWidget {
  const EmptyPanel(this.text, {super.key, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Panel(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: AppFonts.sans(color: context.tokens.textMuted, height: 1.5),
          ),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    ),
  );
}
