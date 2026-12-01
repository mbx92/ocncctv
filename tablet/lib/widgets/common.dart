import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api/api_client.dart';
import '../core/format.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';
import 'toast.dart';

/// Kontainer putih ber-border dengan judul opsional (komponen "Panel").
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.fill = false,
  });

  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  /// true = isi mengisi sisa tinggi panel (mis. tabel ber-scroll). Panel harus diberi tinggi terbatas.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(t.radiusPanel),
        border: Border.all(color: t.border),
        boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(t.radiusPanel),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
          children: [
            if (title != null) ...[
              SizedBox(
                height: 47,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(child: PanelTitle(title!)),
                      ?trailing,
                    ],
                  ),
                ),
              ),
              const Divider(),
            ],
            if (fill)
              Expanded(
                child: Padding(padding: padding, child: child),
              )
            else
              Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

class PanelTitle extends StatelessWidget {
  const PanelTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Text(
      t.label(text),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppFonts.sans(
        size: 14,
        weight: FontWeight.w600,
        color: t.textTitle,
        letterSpacing: t.uppercaseLabels ? 0.5 : 0,
      ),
    );
  }
}

/// Label kecil di atas field / header kolom tabel.
class SmallLabel extends StatelessWidget {
  const SmallLabel(this.text, {super.key, this.textAlign});

  final String text;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Text(
      t.label(text),
      textAlign: textAlign,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppFonts.sans(
        size: 12,
        weight: FontWeight.w600,
        color: t.textMuted,
        letterSpacing: t.uppercaseLabels ? 0.6 : 0,
      ),
    );
  }
}

enum Tone {
  amber(Palette.amber100, Palette.amber800),
  sky(Palette.sky100, Palette.sky800),
  green(Palette.green100, Palette.green700),
  red(Palette.red100, Palette.red700),
  gray(InkColor.c100, InkColor.c400),
  accent(Accent.c100, Accent.c700),
  teal(Color(0xFFE6F6F4), Palette.teal600);

  const Tone(this.bg, this.fg);

  final Color bg;
  final Color fg;
}

/// Komponen "Badge status".
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.label, {super.key, required this.tone});

  final String label;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(4)),
      child: Text(
        label,
        maxLines: 1,
        style: AppFonts.sans(size: 12, weight: FontWeight.w600, color: tone.fg),
      ),
    );
  }
}

/// App bar halaman tablet: judul + subjudul di kiri, aksi di kanan (tinggi 96, +44 bila ada sub-tab).
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.actions = const [], this.bottom});

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: t.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 72,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.sans(size: 20, weight: FontWeight.w600, color: t.textTitle),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.sans(size: 13, color: t.textMuted),
                          ),
                        ],
                      ],
                    ),
                  ),
                  for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(width: 8), a],
                ],
              ),
            ),
          ),
          if (bottom != null) bottom! else const SizedBox(height: 8),
          const Divider(),
        ],
      ),
    );
  }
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
            Icon(Icons.cloud_off_outlined, size: 40, color: t.textMuted),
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
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Coba lagi'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Placeholder untuk modul yang belum dibangun di aplikasi tablet.
class ComingSoonView extends StatelessWidget {
  const ComingSoonView({super.key, required this.title, required this.designRef});

  final String title;
  final String designRef;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(title: title),
        Expanded(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.construction_outlined, size: 40, color: t.textMuted),
                const SizedBox(height: 12),
                Text(
                  'Segera hadir di aplikasi tablet',
                  style: AppFonts.sans(size: 16, weight: FontWeight.w600, color: t.text),
                ),
                const SizedBox(height: 4),
                Text(
                  'Desain: $designRef. Sementara gunakan versi web.',
                  style: AppFonts.sans(size: 13, color: t.textMuted),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Chip pilihan (filter status, sumber item). Terpilih = isian gelap seperti nav.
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
    final fg = selected ? Palette.white : t.text;
    return Material(
      color: selected ? t.navBg : t.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radiusControl),
        side: selected ? BorderSide.none : BorderSide(color: t.borderInput),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(t.radiusControl),
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 16, color: fg), const SizedBox(width: 6)],
              Text(
                label,
                style: AppFonts.sans(size: 14, weight: FontWeight.w500, color: fg),
              ),
              if (count != null) ...[
                const SizedBox(width: 12),
                Text(
                  '$count',
                  style: AppFonts.mono(
                    size: 12,
                    weight: FontWeight.w500,
                    color: selected ? const Color(0xFFBCECEB) : t.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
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
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
        FilledButton(
          key: const Key('confirm-ok'),
          style: danger ? FilledButton.styleFrom(backgroundColor: Palette.red600) : null,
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

/// Kontrol bersegmen (desain "Semua / Berjalan / ..."): latar abu, pilihan aktif putih.
class SegmentedTabs<T extends Enum> extends StatelessWidget {
  const SegmentedTabs({
    super.key,
    required this.values,
    required this.value,
    required this.label,
    required this.onChanged,
    required this.keyPrefix,
    this.height = 36,
  });

  final List<T> values;
  final T value;
  final String Function(T) label;
  final ValueChanged<T> onChanged;
  final String keyPrefix;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      height: height,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: t.surfaceMuted,
        border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(t.radiusControl),
      ),
      child: Row(
        children: [
          for (final v in values)
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: v == value ? t.surface : null,
                  borderRadius: BorderRadius.circular(t.radiusControl - 2),
                  boxShadow: v == value
                      ? const [BoxShadow(color: Color(0x14000000), blurRadius: 2, offset: Offset(0, 1))]
                      : null,
                ),
                child: InkWell(
                  key: Key('$keyPrefix-${v.name}'),
                  borderRadius: BorderRadius.circular(t.radiusControl - 2),
                  onTap: () => onChanged(v),
                  child: Center(
                    child: Text(
                      label(v),
                      style: AppFonts.sans(
                        size: 13,
                        weight: v == value ? FontWeight.w600 : FontWeight.w400,
                        color: v == value ? t.primaryText : t.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Kartu angka ringkas (KPI) dengan warna nilai opsional.
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.note, this.color, this.icon});

  final String label;
  final String value;
  final String? note;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Panel(
      child: Row(
        children: [
          if (icon != null) ...[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: (color ?? t.primary).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(t.radiusControl + 2),
              ),
              child: Icon(icon, size: 20, color: color ?? t.primary),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SmallLabel(label),
                const SizedBox(height: 6),
                // Tinggi tetap: angka yang mengecil (FittedBox) tidak membuat kartu lebih pendek.
                SizedBox(
                  height: 28,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: AppFonts.mono(size: 20, weight: FontWeight.w600, color: color ?? t.text),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                // Baris keterangan selalu ada (kosong bila tanpa keterangan) agar semua kartu sama tinggi.
                Text(
                  note ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(size: 12, color: t.textMuted),
                ),
              ],
            ),
          ),
        ],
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
    return DropdownButtonFormField<T>(
      initialValue: known ? value : null,
      isExpanded: true,
      onChanged: onChanged,
      borderRadius: BorderRadius.circular(t.radiusPanel < 10 ? 10 : t.radiusPanel),
      dropdownColor: t.surface,
      elevation: 8,
      menuMaxHeight: 380,
      icon: Icon(Icons.keyboard_arrow_down_rounded, color: onChanged == null ? t.border : t.textMuted),
      style: AppFonts.sans(size: 14, color: t.text),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, size: 18),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
        if (selected) Icon(Icons.check_rounded, size: 18, color: t.primary),
      ],
    );
  }
}
