import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../projects/project_data.dart';
import 'sales_data.dart';

enum _PayStatus { unpaid, paid }

/// Panel dari kanan (desain K9).
Future<T?> showSideSheet<T>(BuildContext context, {required Widget child, double width = 460}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Tutup',
    barrierColor: const Color(0x8015181C),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (context, _, _) => Align(
      alignment: Alignment.centerRight,
      child: Material(
        color: context.tokens.surface,
        elevation: 12,
        child: SizedBox(
          width: width,
          height: double.infinity,
          child: SafeArea(left: false, child: child),
        ),
      ),
    ),
    transitionBuilder: (context, anim, _, child) => SlideTransition(
      position: Tween(
        begin: const Offset(1, 0),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
      child: child,
    ),
  );
}

/// Kerangka isi side sheet: judul, isi bergulir, tombol Batal/Simpan di bawah.
class SheetScaffold extends StatelessWidget {
  const SheetScaffold({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
    required this.onSave,
    this.saving = false,
    this.saveLabel = 'Simpan',
    this.saveKey,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;
  final VoidCallback onSave;
  final bool saving;
  final String saveLabel;
  final Key? saveKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 12, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppFonts.sans(size: 19, weight: FontWeight.w600, color: t.textTitle),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(subtitle!, style: AppFonts.sans(size: 13, color: t.textMuted)),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Tutup',
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close, color: t.primaryText),
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(24, 20, 24, 20), children: children),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton(
                onPressed: saving ? null : () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(minimumSize: const Size(100, 44)),
                child: const Text('Batal'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: saveKey,
                onPressed: saving ? null : onSave,
                style: FilledButton.styleFrom(minimumSize: const Size(140, 44)),
                child: Text(saving ? 'Menyimpan…' : saveLabel),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Widget _label(String text) => Padding(padding: const EdgeInsets.only(top: 18, bottom: 8), child: SmallLabel(text));

class _DateField extends StatelessWidget {
  const _DateField({super.key, required this.value, required this.onChanged, this.help});

  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  final String? help;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return OutlinedButton(
      onPressed: () async {
        final d = await showDatePicker(
          context: context,
          initialDate: value,
          firstDate: DateTime(2020),
          lastDate: DateTime(DateTime.now().year + 2, 12, 31),
          helpText: help,
        );
        if (d != null) onChanged(d);
      },
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(formatDate(value), style: AppFonts.sans(size: 14, color: t.text)),
          ),
          Icon(Icons.calendar_today_outlined, size: 16, color: t.textMuted),
        ],
      ),
    );
  }
}

List<TextInputFormatter> get _money => [
  FilteringTextInputFormatter.digitsOnly,
  LengthLimitingTextInputFormatter(12),
  ThousandsFormatter(),
];

// ===========================================================================
// K9 · Catat pembayaran

/// Mengembalikan true bila tersimpan.
Future<bool?> showPaymentSheet(BuildContext context, Sale sale) =>
    showSideSheet<bool>(context, child: _PaymentSheet(sale: sale));

class _PaymentSheet extends ConsumerStatefulWidget {
  const _PaymentSheet({required this.sale});

  final Sale sale;

  @override
  ConsumerState<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends ConsumerState<_PaymentSheet> {
  late _PayStatus _status = _PayStatus.paid;
  late DateTime _date = widget.sale.paidAt ?? DateUtils.dateOnly(DateTime.now());
  late PayMethod _method = widget.sale.paymentMethod ?? PayMethod.transfer;
  late DateTime _dueDate = widget.sale.dueDate ?? widget.sale.date.add(const Duration(days: 7));
  late final _notes = TextEditingController(text: widget.sale.paymentNotes ?? '');
  late final _discount = TextEditingController(
    text: widget.sale.discount == 0 ? '' : formatNumber(widget.sale.discount),
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _notes.dispose();
    _discount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(saleRepositoryProvider)
          .recordPayment(
            widget.sale.id,
            paid: _status == _PayStatus.paid,
            paidAt: _date,
            method: _method,
            notes: _notes.text.trim(),
            discount: parseDigits(_discount.text),
            dueDate: _dueDate,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e is Exception ? e.toString() : '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final s = widget.sale;
    final discount = parseDigits(_discount.text).clamp(0, s.gross);
    final net = s.gross - discount;
    final due = (net - s.downPayment).clamp(0, net);
    final paid = _status == _PayStatus.paid;
    return SheetScaffold(
      title: 'Catat pembayaran',
      subtitle: [s.customerName ?? s.title, ?s.invoiceNumber].join(' · '),
      saving: _saving,
      saveKey: const Key('pay-save'),
      onSave: _save,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: t.surfaceMuted, borderRadius: BorderRadius.circular(t.radiusControl)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SmallLabel('Sisa tagihan'),
                    const SizedBox(height: 6),
                    Text(
                      formatIDR(due),
                      key: const Key('pay-due'),
                      style: AppFonts.mono(size: 19, weight: FontWeight.w600, color: t.text),
                    ),
                  ],
                ),
              ),
              Text(
                [
                  'Nilai ${formatNumber(s.gross)}',
                  if (discount > 0) '− diskon ${formatNumber(discount)}',
                  if (s.downPayment > 0) '− DP ${formatNumber(s.downPayment)}',
                ].join('\n'),
                textAlign: TextAlign.right,
                style: AppFonts.sans(size: 12, color: t.textMuted),
              ),
            ],
          ),
        ),
        _label('Status bayar'),
        SegmentedTabs<_PayStatus>(
          values: _PayStatus.values,
          value: _status,
          label: (v) => v == _PayStatus.paid ? 'Lunas' : 'Belum bayar',
          onChanged: (v) => setState(() => _status = v),
          keyPrefix: 'pay-status',
          height: 40,
        ),
        if (paid) ...[
          _label('Tanggal bayar'),
          _DateField(
            key: const Key('pay-date'),
            value: _date,
            help: 'Tanggal bayar',
            onChanged: (d) => setState(() => _date = d),
          ),
          _label('Metode'),
          SegmentedTabs<PayMethod>(
            values: PayMethod.values,
            value: _method,
            label: (m) => m.label,
            onChanged: (m) => setState(() => _method = m),
            keyPrefix: 'pay-method',
            height: 40,
          ),
        ] else ...[
          _label('Jatuh tempo'),
          _DateField(
            key: const Key('pay-due-date'),
            value: _dueDate,
            help: 'Jatuh tempo',
            onChanged: (d) => setState(() => _dueDate = d),
          ),
        ],
        _label('Diskon (opsional)'),
        TextField(
          key: const Key('pay-discount'),
          controller: _discount,
          keyboardType: TextInputType.number,
          inputFormatters: _money,
          onChanged: (_) => setState(() {}),
          style: AppFonts.mono(size: 14, color: t.text),
          decoration: const InputDecoration(prefixText: 'Rp ', hintText: '0'),
        ),
        _label('Catatan pembayaran'),
        TextField(
          key: const Key('pay-notes'),
          controller: _notes,
          decoration: const InputDecoration(hintText: 'mis. Transfer BCA a.n. PT Tunjungan'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          Text(_error!, style: AppFonts.sans(size: 13, color: Palette.red600)),
        ],
      ],
    );
  }
}

// ===========================================================================
// Catat penjualan (dari proyek yang belum punya penjualan)

/// Mengembalikan id penjualan baru.
Future<int?> showCreateSaleSheet(BuildContext context, {int? projectId}) =>
    showSideSheet<int>(context, child: _CreateSheet(projectId: projectId));

class _CreateSheet extends ConsumerStatefulWidget {
  const _CreateSheet({this.projectId});

  /// Proyek yang langsung dipilih (dari tab Invoice proyek).
  final int? projectId;

  @override
  ConsumerState<_CreateSheet> createState() => _CreateSheetState();
}

class _CreateSheetState extends ConsumerState<_CreateSheet> {
  ProjectSummary? _project;
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  late DateTime _dueDate = _date.add(const Duration(days: 14));
  final _price = TextEditingController();
  final _customer = TextEditingController();
  final _notes = TextEditingController();
  _PayStatus _status = _PayStatus.unpaid;
  PayMethod _method = PayMethod.transfer;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _price.dispose();
    _customer.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _pick(ProjectSummary p) => setState(() {
    _project = p;
    _price.text = formatNumber(p.grossRevenue > 0 ? p.grossRevenue : p.revenue);
    _customer.text = p.customerName ?? '';
  });

  Future<void> _save() async {
    final p = _project;
    if (p == null) return setState(() => _error = 'Pilih proyek dulu.');
    if (parseDigits(_price.text) <= 0) return setState(() => _error = 'Nilai penjualan harus lebih dari 0.');
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final id = await ref
          .read(saleRepositoryProvider)
          .create(
            productId: p.id,
            date: _date,
            price: parseDigits(_price.text),
            customerName: _customer.text.trim(),
            paid: _status == _PayStatus.paid,
            method: _method,
            dueDate: _dueDate,
            notes: _notes.text.trim(),
          );
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final projects = ref.watch(projectListProvider);
    final sellable = (projects.value ?? const <ProjectSummary>[]).where((p) => !p.hasSale).toList();
    final p = _project;
    // Proyek berjalan dulu (biasanya yang mau ditagih), seperti form web.
    if (p == null && sellable.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _project == null) {
          _pick(sellable.where((x) => x.id == widget.projectId).firstOrNull ?? sellable.first);
        }
      });
    }
    final price = parseDigits(_price.text);
    final dp = p == null ? 0 : p.downPaymentTotal.clamp(0, price);
    return SheetScaffold(
      title: 'Catat penjualan',
      subtitle: 'Satu proyek dicatat sekali; invoice dibuat otomatis.',
      saving: _saving,
      saveKey: const Key('sale-save'),
      onSave: _save,
      children: [
        _label('Proyek'),
        switch (projects) {
          AsyncValue(:final error?) when !projects.hasValue => Text(
            '$error',
            style: AppFonts.sans(size: 13, color: Palette.red600),
          ),
          AsyncValue(hasValue: false) => const LinearProgressIndicator(),
          _ when sellable.isEmpty => Text(
            'Semua proyek sudah punya catatan penjualan.',
            style: AppFonts.sans(size: 13, color: t.textMuted),
          ),
          _ => DropdownButtonFormField<int>(
            key: const Key('sale-project'),
            initialValue: p?.id,
            isExpanded: true,
            items: [
              for (final x in sellable)
                DropdownMenuItem(
                  value: x.id,
                  child: Text('${x.name} · ${x.status.label}', overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (id) => _pick(sellable.firstWhere((x) => x.id == id)),
          ),
        },
        _label('Pelanggan'),
        TextField(key: const Key('sale-customer'), controller: _customer, textCapitalization: TextCapitalization.words),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _label('Tanggal'),
                  _DateField(value: _date, help: 'Tanggal penjualan', onChanged: (d) => setState(() => _date = d)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _label('Nilai penjualan'),
                  TextField(
                    key: const Key('sale-price'),
                    controller: _price,
                    keyboardType: TextInputType.number,
                    inputFormatters: _money,
                    onChanged: (_) => setState(() {}),
                    style: AppFonts.mono(size: 14, color: t.text),
                    decoration: const InputDecoration(prefixText: 'Rp '),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (p != null) ...[
          const SizedBox(height: 8),
          Text(
            [
              'Nilai proyek ${formatIDR(p.grossRevenue > 0 ? p.grossRevenue : p.revenue)}',
              if (dp > 0) 'DP ${formatIDR(dp)} otomatis dipotong di invoice',
            ].join(' · '),
            style: AppFonts.sans(size: 12, color: t.textMuted),
          ),
        ],
        _label('Status bayar'),
        SegmentedTabs<_PayStatus>(
          values: _PayStatus.values,
          value: _status,
          label: (v) => v == _PayStatus.paid ? 'Lunas' : 'Belum bayar',
          onChanged: (v) => setState(() => _status = v),
          keyPrefix: 'sale-status',
          height: 40,
        ),
        if (_status == _PayStatus.paid) ...[
          _label('Metode'),
          SegmentedTabs<PayMethod>(
            values: PayMethod.values,
            value: _method,
            label: (m) => m.label,
            onChanged: (m) => setState(() => _method = m),
            keyPrefix: 'sale-method',
            height: 40,
          ),
        ] else ...[
          _label('Jatuh tempo'),
          _DateField(value: _dueDate, help: 'Jatuh tempo', onChanged: (d) => setState(() => _dueDate = d)),
        ],
        _label('Catatan'),
        TextField(key: const Key('sale-notes'), controller: _notes),
        if (_error != null) ...[
          const SizedBox(height: 14),
          Text(_error!, style: AppFonts.sans(size: 13, color: Palette.red600)),
        ],
      ],
    );
  }
}
