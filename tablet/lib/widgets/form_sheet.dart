import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../core/format.dart';
import '../features/access/access_dialogs.dart' show CheckLine, SwitchLine;
import '../features/rab/rab_detail_data.dart' show errorText;
import 'common.dart';
import 'row_menu.dart' show Hint;

/// Dialog isian lengkap: kolom, pemeriksaan kolom wajib, status menyimpan, dan pesan kesalahan.
///
/// [fields] dibangun ulang setiap isian berubah. [onSave] melempar kesalahan bila gagal; hasilnya
/// menjadi hasil dialog. Setiap kolom berkunci `f-<nama>` dan tombol simpan `form-save`.
Future<T?> showFormSheet<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  required List<Widget?> Function(FormFields f) fields,
  required Future<T?> Function(FormFields f) onSave,
  bool Function(FormFields f)? canSave,
  String saveLabel = 'Simpan',
  IconData saveIcon = HeroiconsOutline.check,
  double width = 520,
}) => showDialog<T>(
  context: context,
  builder: (_) => _FormSheet<T>(
    title: title,
    subtitle: subtitle,
    fields: fields,
    onSave: onSave,
    canSave: canSave,
    saveLabel: saveLabel,
    saveIcon: saveIcon,
    width: width,
  ),
);

class _FormSheet<T> extends StatefulWidget {
  const _FormSheet({
    required this.title,
    this.subtitle,
    required this.fields,
    required this.onSave,
    this.canSave,
    required this.saveLabel,
    required this.saveIcon,
    required this.width,
  });

  final String title;
  final String? subtitle;
  final List<Widget?> Function(FormFields f) fields;
  final Future<T?> Function(FormFields f) onSave;
  final bool Function(FormFields f)? canSave;
  final String saveLabel;
  final IconData saveIcon;
  final double width;

  @override
  State<_FormSheet<T>> createState() => _FormSheetState<T>();
}

class _FormSheetState<T> extends State<_FormSheet<T>> {
  late final _f = FormFields(() {
    if (mounted) setState(() => _error = null);
  });
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _f._dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final missing = _f._required.entries.where((e) => _f._empty(e.key)).map((e) => e.value).firstOrNull;
    if (missing != null) return setState(() => _error = '$missing belum diisi.');
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await widget.onSave(_f);
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    _f._context = context;
    _f._required.clear();
    final children = widget.fields(_f).nonNulls.toList();
    return FormDialog(
      title: widget.title,
      subtitle: widget.subtitle,
      width: widget.width,
      saving: _saving,
      saveLabel: widget.saveLabel,
      saveIcon: widget.saveIcon,
      saveKey: const Key('form-save'),
      errorKey: const Key('form-error'),
      error: _error,
      onSave: widget.canSave?.call(_f) == false ? null : _save,
      children: [
        for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(height: 16), w],
      ],
    );
  }
}

/// Isi dan kolom satu dialog. Nilai awal dipakai sekali, saat kolom pertama kali dibangun.
class FormFields {
  FormFields(this._changed);

  final VoidCallback _changed;
  late BuildContext _context;
  final _text = <String, TextEditingController>{};
  final _values = <String, Object?>{};
  final _required = <String, String>{};

  void _dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
  }

  bool _empty(String k) => _text.containsKey(k) ? _text[k]!.text.trim().isEmpty : _values[k] == null;

  TextEditingController _controller(String k, String initial) =>
      _text.putIfAbsent(k, () => TextEditingController(text: initial));

  // Baca

  String str(String k) => _text[k]?.text.trim() ?? '';
  int amount(String k) => parseDigits(str(k));
  double num(String k) => double.tryParse(str(k).replaceAll(',', '.')) ?? 0;
  bool on(String k) => _values[k] == true;
  T? value<T>(String k) => _values[k] as T?;
  DateTime? day(String k) => _values[k] as DateTime?;

  /// Tanggal untuk API; '' bila kosong.
  String ymd(String k) => day(k) == null ? '' : toYmd(day(k)!);

  // Tulis dari kolom lain

  void set(String k, Object? v) {
    _values[k] = v;
    _changed();
  }

  void setText(String k, String v) {
    _controller(k, '').text = v;
    _changed();
  }

  void setAmount(String k, int v) => setText(k, v == 0 ? '' : formatNumber(v));

  // Kolom

  Widget _field(String label, Widget child, {String? help}) => Labeled(
    label,
    help == null
        ? child
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [child, const SizedBox(height: 6), Hint(help)],
          ),
  );

  Widget text(
    String k,
    String label, {
    String initial = '',
    String? hint,
    String? help,
    int lines = 1,
    bool required = false,
    TextInputType? keyboard,
  }) {
    if (required) _required[k] = label;
    return _field(
      label,
      TextField(
        key: Key('f-$k'),
        controller: _controller(k, initial),
        onChanged: (_) => _changed(),
        minLines: lines,
        maxLines: lines == 1 ? 1 : lines + 4,
        keyboardType: keyboard,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: hint),
      ),
      help: help,
    );
  }

  Widget money(
    String k,
    String label, {
    int initial = 0,
    String? help,
    bool required = false,
    bool enabled = true,
    VoidCallback? onChanged,
  }) {
    if (required) _required[k] = label;
    return _field(
      label,
      TextField(
        key: Key('f-$k'),
        controller: _controller(k, initial == 0 ? '' : formatNumber(initial)),
        enabled: enabled,
        onChanged: (_) {
          onChanged?.call();
          _changed();
        },
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(12),
          ThousandsFormatter(),
        ],
        decoration: const InputDecoration(prefixText: 'Rp ', hintText: '0'),
      ),
      help: help,
    );
  }

  Widget number(String k, String label, {double? initial, String? unit, String? help, bool required = false}) {
    if (required) _required[k] = label;
    final start = initial == null ? '' : '$initial'.replaceAll(RegExp(r'\.0$'), '').replaceAll('.', ',');
    return _field(
      label,
      TextField(
        key: Key('f-$k'),
        controller: _controller(k, start),
        onChanged: (_) => _changed(),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]')), LengthLimitingTextInputFormatter(6)],
        decoration: InputDecoration(suffixText: unit, hintText: '0'),
      ),
      help: help,
    );
  }

  Widget date(
    String k,
    String label, {
    DateTime? initial,
    bool required = false,
    String empty = 'Pilih tanggal',
    String? help,
    ValueChanged<DateTime?>? onChanged,
  }) {
    _values.putIfAbsent(k, () => initial);
    if (required) _required[k] = label;
    final v = day(k);
    void put(DateTime? d) {
      _values[k] = d;
      onChanged?.call(d);
      _changed();
    }

    return _field(
      label,
      PickerField(
        key: Key('f-$k'),
        text: v == null ? empty : formatDate(v),
        muted: v == null,
        icon: HeroiconsOutline.calendar,
        onClear: required || v == null ? null : () => put(null),
        onTap: () async {
          final now = DateTime.now();
          final d = await showDatePicker(
            context: _context,
            initialDate: v ?? now,
            firstDate: DateTime(2015),
            lastDate: DateTime(now.year + 10, 12, 31),
          );
          if (d != null) put(d);
        },
      ),
      help: help,
    );
  }

  Widget select<T>(
    String k,
    String label,
    List<SelectOption<T>> options, {
    T? initial,
    String? hint,
    String? help,
    bool required = false,
    ValueChanged<T?>? onChanged,
  }) {
    _values.putIfAbsent(k, () => initial);
    if (required) _required[k] = label;
    return _field(
      label,
      AppSelect<T>(
        key: Key('f-$k'),
        options: options,
        value: _values[k] as T?,
        hint: hint,
        onChanged: (v) {
          _values[k] = v;
          onChanged?.call(v);
          _changed();
        },
      ),
      help: help,
    );
  }

  Widget check(String k, String title, {String? subtitle, bool initial = false, bool enabled = true}) {
    _values.putIfAbsent(k, () => initial);
    return CheckLine(
      key: Key('f-$k'),
      title: title,
      subtitle: subtitle,
      value: on(k),
      onChanged: (v) {
        if (enabled) set(k, v);
      },
    );
  }

  Widget toggle(String k, String title, {String? text, bool initial = false, bool enabled = true}) {
    _values.putIfAbsent(k, () => initial);
    return SwitchLine(
      title: title,
      text: text,
      switchKey: Key('f-$k'),
      value: on(k),
      onChanged: enabled ? (v) => set(k, v) : null,
    );
  }
}
