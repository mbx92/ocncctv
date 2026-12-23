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
import '../rab/rab_share.dart';
import '../sales/sales_data.dart' show PayMethod;
import 'receipt_data.dart';

/// Buat/ambil tautan publik kwitansi lalu buka dialog Bagikan (PDF, Salin, WhatsApp).
Future<void> shareReceipt(
  BuildContext context,
  WidgetRef ref,
  ReceiptRef receipt, {
  required String customer,
  String business = 'OCN',
}) async {
  try {
    final link = await ref.read(receiptRepositoryProvider).share(receipt.id);
    if (!context.mounted) return;
    await showShareDialog(
      context,
      ref,
      link: link,
      customer: customer,
      title: receipt.number,
      business: business,
      kind: ShareKind.receipt,
    );
  } catch (e) {
    if (context.mounted) showMessage(context, errorText(e), error: true);
  }
}

/// Tombol kwitansi: ketuk untuk membagikan.
class ReceiptButton extends ConsumerWidget {
  const ReceiptButton({super.key, required this.receipt, required this.customer, this.label});

  final ReceiptRef receipt;
  final String customer;
  final String? label;

  @override
  Widget build(BuildContext context, WidgetRef ref) => OutlinedButton.icon(
    onPressed: () => shareReceipt(context, ref, receipt, customer: customer),
    icon: const Icon(HeroiconsOutline.documentText),
    label: Text(label ?? 'Kwitansi'),
  );
}

// ===========================================================================
// Panel "Uang muka dan kwitansi" di tab Invoice proyek

class DownPaymentSection extends ConsumerStatefulWidget {
  const DownPaymentSection({super.key, required this.p, required this.canEdit});

  final ProjectDetail p;
  final bool canEdit;

  @override
  ConsumerState<DownPaymentSection> createState() => _DownPaymentSectionState();
}

class _DownPaymentSectionState extends ConsumerState<DownPaymentSection> {
  bool _busy = false;

  ProjectDetail get p => widget.p;
  String get _customer => p.customerName ?? p.name;

  Future<List<DownPayment>?> _save(List<DownPayment> list, String success) async {
    setState(() => _busy = true);
    try {
      final saved = await ref.read(receiptRepositoryProvider).saveDownPayments(p.id, list);
      ref.invalidate(projectDetailProvider(p.id));
      ref.invalidate(projectListProvider);
      if (mounted) showMessage(context, success);
      return saved;
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    final dp = await showDialog<DownPayment>(context: context, builder: (_) => const _DownPaymentDialog());
    if (dp == null || !mounted) return;
    final before = {for (final d in p.downPayments) d.id};
    final saved = await _save([...p.downPayments, dp], 'DP dicatat');
    final created = saved?.where((d) => !before.contains(d.id) && d.receipt != null).firstOrNull;
    // Pelanggan biasanya menunggu bukti: langsung tawarkan kirim kwitansinya.
    if (created != null && mounted) await shareReceipt(context, ref, created.receipt!, customer: _customer);
  }

  Future<void> _delete(DownPayment dp) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus DP',
      message: [
        'Hapus DP ${formatIDR(dp.amount)} tanggal ${formatDate(dp.date)}?',
        if (dp.receipt != null) 'Kwitansi ${dp.receipt!.number} akan dibatalkan.',
      ].join('\n'),
      confirmText: 'Hapus',
      danger: true,
    );
    if (!ok || !mounted) return;
    await _save([
      for (final d in p.downPayments)
        if (d.id != dp.id) d,
    ], 'DP dihapus');
  }

  Future<void> _issue(DownPayment dp) async {
    setState(() => _busy = true);
    try {
      final r = await ref.read(receiptRepositoryProvider).issueForDownPayment(p.id, dp.id!);
      ref.invalidate(projectDetailProvider(p.id));
      if (r != null && mounted) {
        showMessage(context, 'Kwitansi ${r.number} terbit');
        await shareReceipt(context, ref, r, customer: _customer);
      }
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = p.downPayments;
    return Panel(
      key: const Key('dp-section'),
      title: 'Uang muka dan kwitansi',
      badge: list.isEmpty ? null : const StatusBadge('DP diterima', tone: Tone.green),
      trailing: widget.canEdit
          ? OutlinedButton.icon(
              key: const Key('dp-add'),
              onPressed: _busy ? null : _add,
              icon: const Icon(HeroiconsOutline.plus),
              label: const Text('Catat DP'),
            )
          : null,
      child: list.isEmpty
          ? Text(
              'Belum ada DP. Kwitansi terbit otomatis saat DP dicatat.',
              style: AppFonts.sans(color: context.tokens.textMuted),
            )
          : Column(
              children: [
                for (final (i, dp) in list.indexed)
                  ListLine(
                    key: Key('dp-row-$i'),
                    title: formatIDR(dp.amount),
                    subtitle: [
                      formatDate(dp.date),
                      dp.method.label.toLowerCase(),
                      if (dp.notes != null) plainText(dp.notes!),
                      dp.receipt?.number ?? 'belum ada kwitansi',
                    ].join(', '),
                    last: i == list.length - 1,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (dp.receipt != null)
                          ReceiptButton(
                            key: Key('dp-receipt-$i'),
                            receipt: dp.receipt!,
                            customer: _customer,
                            label: 'Kirim kwitansi',
                          )
                        else if (widget.canEdit && dp.id != null)
                          OutlinedButton(
                            key: Key('dp-issue-$i'),
                            onPressed: _busy ? null : () => _issue(dp),
                            child: const Text('Terbitkan kwitansi'),
                          ),
                        if (widget.canEdit) ...[
                          const SizedBox(width: 4),
                          LinkAction(
                            'Hapus DP',
                            key: Key('dp-delete-$i'),
                            danger: true,
                            onTap: () {
                              if (!_busy) _delete(dp);
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

// ===========================================================================
// Dialog "Catat DP"

class _DownPaymentDialog extends StatefulWidget {
  const _DownPaymentDialog();

  @override
  State<_DownPaymentDialog> createState() => _DownPaymentDialogState();
}

class _DownPaymentDialogState extends State<_DownPaymentDialog> {
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  PayMethod _method = PayMethod.transfer;
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _save() {
    final amount = parseDigits(_amount.text);
    if (amount <= 0) {
      setState(() => _error = 'Isi jumlah DP.');
      return;
    }
    final notes = _notes.text.trim();
    Navigator.pop(
      context,
      DownPayment(date: _date, amount: amount, method: _method, notes: notes.isEmpty ? null : notes),
    );
  }

  @override
  Widget build(BuildContext context) => FormDialog(
    title: 'Catat DP',
    subtitle: 'Kwitansi terbit otomatis setelah disimpan.',
    saveKey: const Key('dp-save'),
    saveLabel: 'Simpan dan terbitkan',
    onSave: _save,
    error: _error,
    errorKey: const Key('dp-error'),
    children: [
      const FieldLabel('Jumlah diterima', first: true),
      TextField(
        key: const Key('dp-amount'),
        controller: _amount,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(12),
          ThousandsFormatter(),
        ],
        decoration: const InputDecoration(prefixText: 'Rp ', hintText: '0'),
      ),
      const SizedBox(height: 16),
      FieldPair(
        leftFlex: 2,
        rightFlex: 3,
        Labeled(
          'Tanggal terima',
          PickerField(
            key: const Key('dp-date'),
            text: formatDate(_date),
            icon: HeroiconsOutline.calendar,
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2020),
                lastDate: DateTime(DateTime.now().year + 2, 12, 31),
                helpText: 'Tanggal terima DP',
              );
              if (d != null) setState(() => _date = d);
            },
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
            keyPrefix: 'dp-method',
          ),
        ),
      ),
      const FieldLabel('Catatan'),
      TextField(
        key: const Key('dp-notes'),
        controller: _notes,
        decoration: const InputDecoration(hintText: 'Transfer BCA dari Hotel Tunjungan'),
      ),
    ],
  );
}
