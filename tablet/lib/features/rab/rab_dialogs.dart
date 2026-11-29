import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import 'rab_data.dart';
import 'rab_detail_data.dart';

/// Isian data RAB (K2 · tambah, dan "Ubah data RAB" di T1).
class RabHeaderInput {
  const RabHeaderInput({
    required this.date,
    required this.customerName,
    required this.title,
    required this.jobType,
    required this.notes,
  });

  final DateTime date;
  final String customerName;
  final String title;
  final JobType jobType;
  final String notes;
}

Future<RabHeaderInput?> showRabHeaderDialog(BuildContext context, {RabDetail? initial}) => showDialog<RabHeaderInput>(
  context: context,
  builder: (_) => _RabHeaderDialog(initial: initial),
);

class _RabHeaderDialog extends StatefulWidget {
  const _RabHeaderDialog({this.initial});

  final RabDetail? initial;

  @override
  State<_RabHeaderDialog> createState() => _RabHeaderDialogState();
}

class _RabHeaderDialogState extends State<_RabHeaderDialog> {
  late DateTime _date = widget.initial?.date ?? DateUtils.dateOnly(DateTime.now());
  late final _customer = TextEditingController(text: widget.initial?.customerName ?? '');
  late final _title = TextEditingController(text: widget.initial?.title ?? '');
  late final _notes = TextEditingController(text: widget.initial?.notes ?? '');
  late JobType _jobType = widget.initial?.jobType ?? JobType.install;
  String? _error;

  @override
  void dispose() {
    _customer.dispose();
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 2, 12, 31),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _submit() {
    if (_customer.text.trim().isEmpty || _title.text.trim().isEmpty) {
      setState(() => _error = 'Nama pelanggan dan judul pekerjaan wajib diisi.');
      return;
    }
    Navigator.pop(
      context,
      RabHeaderInput(
        date: _date,
        customerName: _customer.text.trim(),
        title: _title.text.trim(),
        jobType: _jobType,
        notes: _notes.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final creating = widget.initial == null;
    return AlertDialog(
      title: Text(creating ? 'RAB baru' : 'Ubah data RAB'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SmallLabel('Nama pelanggan'),
              const SizedBox(height: 6),
              TextField(
                key: const Key('rab-form-customer'),
                controller: _customer,
                autofocus: creating,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(hintText: 'mis. Hotel Tunjungan'),
              ),
              const SizedBox(height: 14),
              const SmallLabel('Judul pekerjaan'),
              const SizedBox(height: 6),
              TextField(
                key: const Key('rab-form-title'),
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'mis. CCTV Lobby & Parkir'),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SmallLabel('Tanggal survei'),
                        const SizedBox(height: 6),
                        OutlinedButton(
                          key: const Key('rab-form-date'),
                          onPressed: _pickDate,
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            // 40 px tanpa margin sentuh tambahan → sejajar dengan pilihan tipe di sebelahnya.
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(formatDate(_date), style: AppFonts.sans(size: 14, color: t.text)),
                              ),
                              Icon(Icons.calendar_today_outlined, size: 16, color: t.textMuted),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SmallLabel('Tipe pekerjaan'),
                        const SizedBox(height: 6),
                        // Satu baris setinggi tombol tanggal (chip Wrap dulu turun & menumpuk di kolom sempit).
                        SegmentedTabs<JobType>(
                          values: JobType.values,
                          value: _jobType,
                          label: (j) => j.label,
                          keyPrefix: 'rab-form-job',
                          height: 40,
                          onChanged: (j) => setState(() => _jobType = j),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const SmallLabel('Catatan (opsional)'),
              const SizedBox(height: 6),
              TextField(
                key: const Key('rab-form-notes'),
                controller: _notes,
                maxLines: 2,
                decoration: const InputDecoration(hintText: 'mis. 12 titik, rekaman 30 hari'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: AppFonts.sans(size: 13, color: Palette.red600)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          key: const Key('rab-form-submit'),
          onPressed: _submit,
          child: Text(creating ? 'Buat RAB' : 'Simpan'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------

/// Hasil dialog baris: baris baru, atau [delete] = hapus baris.
class LineEdit {
  const LineEdit.update(RabLine this.line) : delete = false;
  const LineEdit.delete() : line = null, delete = true;

  final RabLine? line;
  final bool delete;
}

const serviceUnits = ['titik', 'jam', 'paket', 'meter', 'ls'];

/// Ubah qty / harga jual (dan nama untuk jasa). Tanpa [line] = tambah jasa ketik sendiri.
Future<LineEdit?> showLineDialog(BuildContext context, {RabLine? line}) => showDialog<LineEdit>(
  context: context,
  builder: (_) => _LineDialog(line: line),
);

class _LineDialog extends StatefulWidget {
  const _LineDialog({this.line});

  final RabLine? line;

  @override
  State<_LineDialog> createState() => _LineDialogState();
}

class _LineDialogState extends State<_LineDialog> {
  late final RabLine? _l = widget.line;
  late final _name = TextEditingController(text: _l?.name ?? '');
  late final _qty = TextEditingController(text: formatNumber(_l?.quantity ?? 1));
  late final _price = TextEditingController(text: _l == null ? '' : formatNumber(_l.salePrice));
  late String _unit = _l?.unit ?? 'titik';
  String? _error;

  bool get _isService => _l == null || _l.lineType == LineType.service;

  @override
  void dispose() {
    _name.dispose();
    _qty.dispose();
    _price.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    final qty = parseDigits(_qty.text);
    final price = parseDigits(_price.text);
    if (_isService && name.isEmpty) return setState(() => _error = 'Nama jasa wajib diisi.');
    if (qty <= 0) return setState(() => _error = 'Qty harus lebih dari 0.');
    final base =
        _l ??
        RabLine(lineType: LineType.service, name: name, unit: _unit, quantity: qty, costPrice: 0, salePrice: price);
    Navigator.pop(
      context,
      LineEdit.update(
        base.copyWith(name: _isService ? name : null, unit: _isService ? _unit : null, quantity: qty, salePrice: price),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = _l;
    final qty = parseDigits(_qty.text);
    final price = parseDigits(_price.text);
    final digits = [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(12), ThousandsFormatter()];
    return AlertDialog(
      title: Text(l == null ? 'Jasa lain' : (l.lineType == LineType.service ? 'Ubah jasa' : l.name)),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_isService) ...[
              const SmallLabel('Nama jasa'),
              const SizedBox(height: 6),
              TextField(
                key: const Key('line-name'),
                controller: _name,
                autofocus: l == null,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'mis. Jasa pasang kamera outdoor'),
              ),
              const SizedBox(height: 14),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SmallLabel(_isService ? 'Qty' : 'Qty (${l!.unit})'),
                      const SizedBox(height: 6),
                      TextField(
                        key: const Key('line-qty'),
                        controller: _qty,
                        keyboardType: TextInputType.number,
                        inputFormatters: digits,
                        onChanged: (_) => setState(() {}),
                        style: AppFonts.mono(size: 15, color: t.text),
                      ),
                    ],
                  ),
                ),
                if (_isService) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SmallLabel('Satuan'),
                        const SizedBox(height: 6),
                        AppSelect<String>(
                          key: const Key('line-unit'),
                          value: _unit,
                          hint: _unit,
                          options: [for (final u in serviceUnits) SelectOption(u, u)],
                          onChanged: (v) => setState(() => _unit = v ?? _unit),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SmallLabel('Harga jual / satuan'),
                      const SizedBox(height: 6),
                      TextField(
                        key: const Key('line-price'),
                        controller: _price,
                        keyboardType: TextInputType.number,
                        inputFormatters: digits,
                        onChanged: (_) => setState(() {}),
                        style: AppFonts.mono(size: 15, color: t.text),
                        decoration: const InputDecoration(prefixText: 'Rp '),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: t.surfaceMuted, borderRadius: BorderRadius.circular(t.radiusControl)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _kv(context, 'Jumlah', formatIDR(qty * price), strong: true),
                  if (l != null && l.lineType != LineType.service) ...[
                    const SizedBox(height: 4),
                    _kv(context, 'Modal / ${l.unit}', formatIDR(l.costPrice)),
                    const SizedBox(height: 4),
                    _kv(
                      context,
                      'Margin baris',
                      price == 0
                          ? '—'
                          : '${formatPercent((price - l.costPrice) / price * 100)} · ${formatIDR(qty * (price - l.costPrice))}',
                      color: price < l.costPrice ? Palette.red600 : null,
                    ),
                  ],
                  if (l?.stockQuantity != null) ...[
                    const SizedBox(height: 4),
                    _kv(context, 'Stok gudang', '${formatNumber(l!.stockQuantity)} ${l.unit}'),
                  ],
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: AppFonts.sans(size: 13, color: Palette.red600)),
            ],
          ],
        ),
      ),
      actions: [
        if (l != null)
          TextButton.icon(
            key: const Key('line-delete'),
            onPressed: () => Navigator.pop(context, const LineEdit.delete()),
            style: TextButton.styleFrom(foregroundColor: Palette.red600),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('Hapus baris'),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(key: const Key('line-save'), onPressed: _submit, child: Text(l == null ? 'Tambah' : 'Simpan')),
      ],
    );
  }
}

Widget _kv(BuildContext context, String k, String v, {bool strong = false, Color? color}) {
  final t = context.tokens;
  return Row(
    children: [
      Expanded(
        child: Text(k, style: AppFonts.sans(size: 13, color: t.textMuted)),
      ),
      Text(
        v,
        style: AppFonts.mono(size: 13, weight: strong ? FontWeight.w600 : FontWeight.w400, color: color ?? t.text),
      ),
    ],
  );
}

// ---------------------------------------------------------------------------

/// Harga lot Consumable & Material: 50 rb / 100 rb / 150 rb / lainnya.
Future<int?> showLotDialog(BuildContext context, int current) => showDialog<int>(
  context: context,
  builder: (_) => _LotDialog(current: current),
);

class _LotDialog extends StatefulWidget {
  const _LotDialog({required this.current});

  final int current;

  @override
  State<_LotDialog> createState() => _LotDialogState();
}

class _LotDialogState extends State<_LotDialog> {
  late int? _preset = lotPresets.contains(widget.current) ? widget.current : null;
  late final _custom = TextEditingController(
    text: lotPresets.contains(widget.current) ? '' : formatNumber(widget.current),
  );

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AlertDialog(
      title: const Text(lotName),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Klem, konektor, isolasi, dsb. Pelanggan hanya melihat 1 Lot, bukan rinciannya.',
              style: AppFonts.sans(size: 13, color: t.textMuted),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in lotPresets)
                  PillChip(
                    key: Key('lot-$p'),
                    label: formatCompactIDR(p),
                    selected: _preset == p,
                    onTap: () => setState(() => _preset = p),
                  ),
                PillChip(
                  key: const Key('lot-custom'),
                  label: 'Lainnya',
                  selected: _preset == null,
                  onTap: () => setState(() => _preset = null),
                ),
              ],
            ),
            if (_preset == null) ...[
              const SizedBox(height: 14),
              TextField(
                key: const Key('lot-amount'),
                controller: _custom,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(12),
                  ThousandsFormatter(),
                ],
                style: AppFonts.mono(size: 15, color: t.text),
                decoration: const InputDecoration(prefixText: 'Rp '),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          key: const Key('lot-save'),
          onPressed: () => Navigator.pop(context, _preset ?? parseDigits(_custom.text)),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
