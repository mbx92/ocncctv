import 'package:flutter/material.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';
import 'common.dart';

/// Kolom [AppTable]: lebar tetap ([width]) atau mengisi sisa ([flex]).
class Col {
  const Col(this.label, {this.width, this.flex = 1, this.right = false});

  final String label;
  final double? width;
  final int flex;
  final bool right;
}

/// Baris [AppTable]. Isi sel berupa String (teks biasa) atau Widget.
class TableLine {
  const TableLine(this.cells, {this.key, this.onTap, this.selected = false});

  final List<Object?> cells;
  final Key? key;
  final VoidCallback? onTap;
  final bool selected;
}

/// Nama tebal dengan keterangan kecil di bawahnya.
class CellTitle extends StatelessWidget {
  const CellTitle(this.title, {super.key, this.subtitle, this.titleKey});

  final String title;
  final String? subtitle;
  final Key? titleKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          key: titleKey,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppFonts.sans(weight: FontWeight.w600, color: t.text),
        ),
        if (subtitle != null && subtitle!.isNotEmpty)
          Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.sans(size: 12, color: t.textMuted, height: 1.4),
          ),
      ],
    );
  }
}

/// Angka uang di sel tabel.
class CellMoney extends StatelessWidget {
  const CellMoney(this.text, {super.key, this.color, this.strong = true});

  final String text;
  final Color? color;
  final bool strong;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    textAlign: TextAlign.right,
    style: AppFonts.sans(weight: strong ? FontWeight.w600 : FontWeight.w400, color: color ?? context.tokens.text),
  );
}

/// Tabel di dalam kartu putih: kepala kolom abu kecil, baris lega dengan garis tipis.
class AppTable extends StatelessWidget {
  const AppTable({
    super.key,
    required this.cols,
    required this.rows,
    this.empty,
    this.footer,
    this.fill = false,
    this.title,
    this.trailing,
    this.onRefresh,
  });

  final List<Col> cols;
  final List<TableLine> rows;

  /// Isi saat tidak ada baris.
  final Widget? empty;
  final Widget? footer;

  /// true = kartu mengisi tinggi yang ada dan barisnya bisa digulir.
  final bool fill;
  final String? title;
  final Widget? trailing;
  final Future<void> Function()? onRefresh;

  Widget _cell(BuildContext context, int i, Widget child) {
    final c = cols[i];
    final box = Padding(
      padding: EdgeInsets.only(left: i == 0 ? 0 : 16),
      child: Align(alignment: c.right ? Alignment.centerRight : Alignment.centerLeft, heightFactor: 1, child: child),
    );
    return c.width != null ? SizedBox(width: c.width, child: box) : Expanded(flex: c.flex, child: box);
  }

  Widget _row(BuildContext context, TableLine r, bool last) {
    final t = context.tokens;
    final row = Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
      decoration: BoxDecoration(
        color: r.selected ? t.primarySoft : null,
        border: last ? null : Border(bottom: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          for (final (i, c) in r.cells.indexed)
            _cell(context, i, switch (c) {
              final Widget w => w,
              null => const SizedBox(),
              _ => Text(
                '$c',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: cols[i].right ? TextAlign.right : null,
                style: AppFonts.sans(color: t.text),
              ),
            }),
        ],
      ),
    );
    return KeyedSubtree(
      key: r.key,
      child: r.onTap == null ? row : InkWell(onTap: r.onTap, child: row),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final head = Container(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          for (final (i, c) in cols.indexed)
            _cell(context, i, SmallLabel(c.label, textAlign: c.right ? TextAlign.right : null)),
        ],
      ),
    );
    final Widget body;
    if (rows.isEmpty) {
      body = empty ?? const SizedBox(height: 56);
    } else if (fill) {
      final list = ListView.builder(
        padding: EdgeInsets.zero,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: rows.length,
        itemBuilder: (c, i) => _row(c, rows[i], i == rows.length - 1 && footer == null),
      );
      body = onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list);
    } else {
      body = Column(
        children: [for (final (i, r) in rows.indexed) _row(context, r, i == rows.length - 1 && footer == null)],
      );
    }
    return Panel(
      title: title,
      trailing: trailing,
      padding: EdgeInsets.zero,
      fill: fill,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        children: [
          if (rows.isNotEmpty) head,
          if (fill) Expanded(child: body) else body,
          if (footer != null) Padding(padding: const EdgeInsets.fromLTRB(24, 12, 24, 14), child: footer),
        ],
      ),
    );
  }
}

/// Kolom cari di kepala halaman.
class SearchBox extends StatelessWidget {
  const SearchBox({
    super.key,
    required this.hint,
    required this.onChanged,
    this.width = 260,
    this.controller,
    this.fieldKey,
  });

  final String hint;
  final ValueChanged<String> onChanged;
  final double? width;
  final TextEditingController? controller;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: TextField(
      key: fieldKey,
      controller: controller,
      onChanged: onChanged,
      decoration: InputDecoration(hintText: hint, prefixIcon: const Icon(HeroiconsOutline.magnifyingGlass, size: 18)),
    ),
  );
}
