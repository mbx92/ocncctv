import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../projects/project_data.dart';
import '../rab/rab_detail_data.dart' show errorText;
import 'sales_data.dart';

enum _PayStatus { unpaid, paid }

class _DateField extends StatelessWidget {
  const _DateField({super.key, required this.value, required this.onChanged, this.help});

  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  final String? help;

  @override
  Widget build(BuildContext context) => PickerField(
    text: formatDate(value),
    icon: HeroiconsOutline.calendar,
    onTap: () async {
      final d = await showDatePicker(
        context: context,
        initialDate: value,
        firstDate: DateTime(2020),
        lastDate: DateTime(DateTime.now().year + 2, 12, 31),
        helpText: help,
      );
      if (d != null) onChanged(d);
    },
  );
}

List<TextInputFormatter> get _money => [
  FilteringTextInputFormatter.digitsOnly,
  LengthLimitingTextInputFormatter(12),
  ThousandsFormatter(),
];

// ===========================================================================
// K9 · Catat pembayaran

/// Mengembalikan true bila tersimpan.
Future<bool?> showPaymentSheet(BuildContext context, Sale sale) => showDialog<bool>(
  context: context,
  builder: (_) => _PaymentSheet(sale: sale),
);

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
          _error = errorText(e);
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
    return FormDialog(
      title: s.paid ? 'Ubah pembayaran' : 'Catat pembayaran',
      subtitle: [?s.invoiceNumber, s.customerName ?? s.title].join(', '),
      saving: _saving,
      saveKey: const Key('pay-save'),
      saveLabel: 'Simpan pembayaran',
      onSave: _save,
      error: _error,
      children: [
        TabStrip<_PayStatus>(
          expand: true,
          items: const [
            TabItem(_PayStatus.paid, 'Lunas', key: Key('pay-status-paid')),
            TabItem(_PayStatus.unpaid, 'Belum bayar', key: Key('pay-status-unpaid')),
          ],
          value: _status,
          onChanged: (v) => setState(() => _status = v),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: t.surfaceMuted, borderRadius: BorderRadius.circular(t.radiusControl)),
          child: Column(
            children: [
              SumRow('Nilai invoice', formatIDR(s.gross)),
              if (discount > 0) SumRow('Diskon', '- ${formatIDR(discount)}'),
              if (s.downPayment > 0) SumRow('DP', '- ${formatIDR(s.downPayment)}'),
              SumRow(
                paid ? 'Jumlah diterima' : 'Sisa tagihan',
                formatIDR(due),
                strong: true,
                valueKey: const Key('pay-due'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (paid)
          FieldPair(
            leftFlex: 2,
            rightFlex: 3,
            Labeled(
              'Tanggal bayar',
              _DateField(
                key: const Key('pay-date'),
                value: _date,
                help: 'Tanggal bayar',
                onChanged: (d) => setState(() => _date = d),
              ),
            ),
            Labeled(
              'Cara bayar',
              SegmentedTabs<PayMethod>(
                expand: true,
                values: PayMethod.values,
                value: _method,
                label: (m) => m.label,
                onChanged: (m) => setState(() => _method = m),
                keyPrefix: 'pay-method',
              ),
            ),
          )
        else
          Labeled(
            'Jatuh tempo',
            _DateField(
              key: const Key('pay-due-date'),
              value: _dueDate,
              help: 'Jatuh tempo',
              onChanged: (d) => setState(() => _dueDate = d),
            ),
          ),
        const FieldLabel('Diskon'),
        TextField(
          key: const Key('pay-discount'),
          controller: _discount,
          keyboardType: TextInputType.number,
          inputFormatters: _money,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(prefixText: 'Rp ', hintText: '0'),
        ),
        const FieldLabel('Catatan'),
        TextField(
          key: const Key('pay-notes'),
          controller: _notes,
          decoration: const InputDecoration(hintText: 'Transfer BCA dari PT Tunjungan'),
        ),
        const SizedBox(height: 16),
        paid
            ? const NoteBox('Setelah disimpan invoice ini lunas dan kwitansi pelunasannya dibuat.', tone: Tone.green)
            : const NoteBox('Invoice ditandai belum lunas dan masuk daftar tagihan.', tone: Tone.amber),
      ],
    );
  }
}

// ===========================================================================
// Catat penjualan (dari proyek yang belum punya penjualan)

/// Mengembalikan id penjualan baru.
Future<int?> showCreateSaleSheet(BuildContext context, {int? projectId}) => showDialog<int>(
  context: context,
  builder: (_) => _CreateSheet(projectId: projectId),
);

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
          _error = errorText(e);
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
    return FormDialog(
      title: 'Catat penjualan',
      subtitle: 'Satu proyek dicatat sekali. Invoicenya dibuat otomatis.',
      saving: _saving,
      saveKey: const Key('sale-save'),
      saveLabel: 'Simpan penjualan',
      onSave: _save,
      error: _error,
      children: [
        const FieldLabel('Proyek', first: true),
        switch (projects) {
          AsyncValue(:final error?) when !projects.hasValue => NoteBox(errorText(error), tone: Tone.red),
          AsyncValue(hasValue: false) => const LinearProgressIndicator(),
          _ when sellable.isEmpty => const NoteBox('Semua proyek sudah punya catatan penjualan.', tone: Tone.gray),
          _ => AppSelect<int>(
            key: const Key('sale-project'),
            value: p?.id,
            options: [
              for (final x in sellable)
                SelectOption(x.id, x.name, subtitle: [?x.customerName, x.status.label].join(', ')),
            ],
            onChanged: (id) => _pick(sellable.firstWhere((x) => x.id == id)),
          ),
        },
        const FieldLabel('Pelanggan'),
        TextField(key: const Key('sale-customer'), controller: _customer, textCapitalization: TextCapitalization.words),
        const SizedBox(height: 16),
        FieldPair(
          Labeled(
            'Tanggal',
            _DateField(value: _date, help: 'Tanggal penjualan', onChanged: (d) => setState(() => _date = d)),
          ),
          Labeled(
            'Nilai penjualan',
            TextField(
              key: const Key('sale-price'),
              controller: _price,
              keyboardType: TextInputType.number,
              inputFormatters: _money,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(prefixText: 'Rp '),
            ),
          ),
        ),
        if (p != null) ...[
          const SizedBox(height: 8),
          Text(
            [
              'Nilai proyek ${formatIDR(p.grossRevenue > 0 ? p.grossRevenue : p.revenue)}',
              if (dp > 0) 'DP ${formatIDR(dp)} otomatis dipotong di invoice',
            ].join(', '),
            style: AppFonts.sans(size: 13, color: t.textMuted),
          ),
        ],
        const SizedBox(height: 16),
        FieldPair(
          leftFlex: 4,
          rightFlex: 5,
          Labeled(
            'Status bayar',
            SegmentedTabs<_PayStatus>(
              expand: true,
              values: _PayStatus.values,
              value: _status,
              label: (v) => v == _PayStatus.paid ? 'Lunas' : 'Belum bayar',
              onChanged: (v) => setState(() => _status = v),
              keyPrefix: 'sale-status',
            ),
          ),
          _status == _PayStatus.paid
              ? Labeled(
                  'Cara bayar',
                  SegmentedTabs<PayMethod>(
                    expand: true,
                    values: PayMethod.values,
                    value: _method,
                    label: (m) => m.label,
                    onChanged: (m) => setState(() => _method = m),
                    keyPrefix: 'sale-method',
                  ),
                )
              : Labeled(
                  'Jatuh tempo',
                  _DateField(value: _dueDate, help: 'Jatuh tempo', onChanged: (d) => setState(() => _dueDate = d)),
                ),
        ),
        const FieldLabel('Catatan'),
        TextField(
          key: const Key('sale-notes'),
          controller: _notes,
          decoration: const InputDecoration(hintText: 'Opsional'),
        ),
      ],
    );
  }
}
