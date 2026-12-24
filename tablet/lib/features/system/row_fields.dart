import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/json.dart';
import '../../widgets/common.dart';
import 'system_data.dart';

enum RowInput { text, money, decimal }

/// Kolom isian yang menulis langsung ke satu baris data. Beri kunci [ObjectKey] baris itu
/// supaya isinya ikut saat baris dipindah atau dihapus.
class RowField extends StatefulWidget {
  const RowField(
    this.row,
    this.name, {
    super.key,
    this.input = RowInput.text,
    this.hint,
    this.suffix,
    this.lines = 1,
    this.enabled = true,
    this.fieldKey,
    required this.onChanged,
  });

  final Json row;
  final String name;
  final RowInput input;
  final String? hint;
  final String? suffix;
  final int lines;
  final bool enabled;
  final Key? fieldKey;
  final VoidCallback onChanged;

  @override
  State<RowField> createState() => _RowFieldState();
}

class _RowFieldState extends State<RowField> {
  late final _text = TextEditingController(text: _initial());

  String _initial() {
    final v = widget.row[widget.name];
    return switch (widget.input) {
      RowInput.text => asStr(v),
      RowInput.money => asInt(v) == 0 ? '' : formatNumber(asInt(v)),
      RowInput.decimal => asNum(v) == 0 ? '' : '${asNum(v)}'.replaceAll(RegExp(r'\.0$'), '').replaceAll('.', ','),
    };
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _changed(String v) {
    widget.row[widget.name] = switch (widget.input) {
      RowInput.text => v,
      RowInput.money => parseDigits(v),
      RowInput.decimal => double.tryParse(v.replaceAll(',', '.')) ?? 0,
    };
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) => TextField(
    key: widget.fieldKey,
    controller: _text,
    enabled: widget.enabled,
    onChanged: _changed,
    minLines: widget.lines,
    maxLines: widget.lines == 1 ? 1 : widget.lines + 6,
    textAlign: widget.input == RowInput.text ? TextAlign.start : TextAlign.right,
    keyboardType: switch (widget.input) {
      RowInput.text => null,
      RowInput.money => TextInputType.number,
      RowInput.decimal => const TextInputType.numberWithOptions(decimal: true),
    },
    inputFormatters: switch (widget.input) {
      RowInput.text => null,
      RowInput.money => [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(12),
        ThousandsFormatter(),
      ],
      RowInput.decimal => [FilteringTextInputFormatter.allow(RegExp('[0-9.,]')), LengthLimitingTextInputFormatter(6)],
    },
    decoration: InputDecoration(
      hintText: widget.hint ?? (widget.input == RowInput.text ? null : '0'),
      prefixText: widget.input == RowInput.money ? 'Rp ' : null,
      suffixText: widget.suffix,
    ),
  );
}

/// Tombol silang di ujung baris isian.
class RemoveRow extends StatelessWidget {
  const RemoveRow(this.tooltip, this.onTap, {super.key});

  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      IconButton(tooltip: tooltip, onPressed: onTap, icon: const Icon(HeroiconsOutline.xMark, size: 20));
}

/// Baris peran baru dengan tarif saat ini.
Json roleLine(SystemRole? r, {num days = 1}) => {
  'roleId': r?.id,
  'roleName': r?.name ?? '',
  'days': days,
  'dayRate': r?.dayRate ?? 0,
  'dayCost': r?.j['dayCost'],
};

/// Peran aktif yang belum dipakai di [lines], atau yang pertama.
SystemRole? nextRole(List<SystemRole> roles, List<Json> lines) {
  final active = roles.where((r) => r.active);
  final used = {for (final l in lines) l['roleId']};
  return active.where((r) => !used.contains(r.id)).firstOrNull ?? active.firstOrNull;
}

/// Pilihan peran satu baris; peran nonaktif hanya tampil bila sedang dipakai.
List<SelectOption<int>> roleOptions(List<SystemRole> roles, Json line) => [
  for (final r in roles)
    if (r.active || r.id == line['roleId'])
      SelectOption(r.id, r.name, subtitle: '${formatIDR(r.dayRate)} per hari${r.active ? '' : ', nonaktif'}'),
];
