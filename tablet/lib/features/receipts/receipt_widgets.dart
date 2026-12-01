import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../projects/project_data.dart';
import '../rab/rab_detail_data.dart' show errorText;
import '../rab/rab_share.dart';
import '../sales/sale_dialogs.dart' show SheetScaffold, showSideSheet;
import '../sales/sales_data.dart' show PayMethod;
import 'receipt_data.dart';

/// Buat/ambil tautan publik kwitansi lalu buka dialog Bagikan (PDF · Salin · WhatsApp).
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

/// Tombol nomor kwitansi: ketuk untuk membagikan.
class ReceiptButton extends ConsumerWidget {
  const ReceiptButton({super.key, required this.receipt, required this.customer, this.label, this.iconOnly = false});

  final ReceiptRef receipt;
  final String customer;
  final String? label;

  /// Hanya ikon (bar atas yang sempit); nomor tampil di tooltip.
  final bool iconOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void share() => shareReceipt(context, ref, receipt, customer: customer);
    if (iconOnly) {
      return Tooltip(
        message: 'Kwitansi ${receipt.number}',
        child: OutlinedButton(
          onPressed: share,
          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 40), padding: EdgeInsets.zero),
          child: const Icon(Icons.receipt_outlined, size: 18),
        ),
      );
    }
    return OutlinedButton.icon(
      onPressed: share,
      icon: const Icon(Icons.receipt_outlined, size: 18),
      label: Text(label ?? receipt.number, style: AppFonts.mono(size: 13, weight: FontWeight.w600)),
    );
  }
}

// ===========================================================================
// Bagian "Uang muka (DP)" di tab Info proyek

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
    final dp = await showSideSheet<DownPayment>(context, child: const _DownPaymentSheet());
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
    final t = context.tokens;
    final list = p.downPayments;
    return Column(
      key: const Key('dp-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 36,
          child: Row(
            children: [
              const Expanded(child: SmallLabel('Uang muka (DP) & kwitansi')),
              if (widget.canEdit)
                TextButton.icon(
                  key: const Key('dp-add'),
                  onPressed: _busy ? null : _add,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Catat DP'),
                ),
            ],
          ),
        ),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Belum ada DP. Kwitansi terbit otomatis saat DP dicatat.',
              style: AppFonts.sans(size: 14, color: t.textMuted),
            ),
          ),
        for (final (i, dp) in list.indexed)
          Container(
            key: Key('dp-row-$i'),
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: InkColor.c100)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatIDR(dp.amount),
                        style: AppFonts.mono(size: 15, weight: FontWeight.w600, color: t.text),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [formatDate(dp.date), dp.method.label, ?dp.notes].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.sans(size: 13, color: t.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                if (dp.receipt != null)
                  ReceiptButton(key: Key('dp-receipt-$i'), receipt: dp.receipt!, customer: _customer)
                else if (widget.canEdit && dp.id != null)
                  TextButton(
                    key: Key('dp-issue-$i'),
                    onPressed: _busy ? null : () => _issue(dp),
                    child: const Text('Terbitkan kwitansi'),
                  )
                else
                  Text('Belum ada kwitansi', style: AppFonts.sans(size: 13, color: t.textMuted)),
                if (widget.canEdit)
                  IconButton(
                    key: Key('dp-delete-$i'),
                    tooltip: 'Hapus DP',
                    onPressed: _busy ? null : () => _delete(dp),
                    icon: Icon(Icons.delete_outline, color: t.textMuted),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

// ===========================================================================
// Side sheet "Catat DP"

class _DownPaymentSheet extends StatefulWidget {
  const _DownPaymentSheet();

  @override
  State<_DownPaymentSheet> createState() => _DownPaymentSheetState();
}

class _DownPaymentSheetState extends State<_DownPaymentSheet> {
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

  Widget _label(String text) => Padding(padding: const EdgeInsets.only(top: 18, bottom: 8), child: SmallLabel(text));

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SheetScaffold(
      title: 'Catat DP',
      subtitle: 'Kwitansi terbit otomatis setelah disimpan',
      saveKey: const Key('dp-save'),
      saveLabel: 'Simpan & terbitkan',
      onSave: _save,
      children: [
        _label('Jumlah'),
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
          style: AppFonts.mono(size: 15, color: t.text),
          decoration: const InputDecoration(prefixText: 'Rp ', hintText: '0'),
        ),
        _label('Tanggal terima'),
        OutlinedButton(
          key: const Key('dp-date'),
          onPressed: () async {
            final d = await showDatePicker(
              context: context,
              initialDate: _date,
              firstDate: DateTime(2020),
              lastDate: DateTime(DateTime.now().year + 2, 12, 31),
              helpText: 'Tanggal terima DP',
            );
            if (d != null) setState(() => _date = d);
          },
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          child: Row(
            children: [
              Expanded(child: Text(formatDate(_date), style: AppFonts.sans(size: 14, color: t.text))),
              Icon(Icons.calendar_today_outlined, size: 16, color: t.textMuted),
            ],
          ),
        ),
        _label('Cara bayar'),
        SegmentedTabs<PayMethod>(
          values: PayMethod.values,
          value: _method,
          label: (m) => m.label,
          onChanged: (m) => setState(() => _method = m),
          keyPrefix: 'dp-method',
          height: 40,
        ),
        _label('Catatan (opsional)'),
        TextField(
          key: const Key('dp-notes'),
          controller: _notes,
          decoration: const InputDecoration(hintText: 'mis. Transfer BCA a.n. Hotel Tunjungan'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          Text(_error!, key: const Key('dp-error'), style: AppFonts.sans(size: 13, color: Palette.red600)),
        ],
      ],
    );
  }
}
