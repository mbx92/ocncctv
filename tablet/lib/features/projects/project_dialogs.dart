import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../rab/rab_data.dart';
import 'project_data.dart';

class ProjectInfoInput {
  const ProjectInfoInput({
    required this.name,
    required this.customerName,
    required this.jobType,
    required this.description,
  });

  final String name;
  final String customerName;
  final JobType jobType;
  final String description;
}

/// "Tambah Proyek" (tanpa [initial]) atau "Ubah info".
Future<ProjectInfoInput?> showProjectInfoDialog(BuildContext context, {ProjectDetail? initial}) =>
    showDialog<ProjectInfoInput>(
      context: context,
      builder: (_) => _InfoDialog(initial: initial),
    );

class _InfoDialog extends StatefulWidget {
  const _InfoDialog({this.initial});

  final ProjectDetail? initial;

  @override
  State<_InfoDialog> createState() => _InfoDialogState();
}

class _InfoDialogState extends State<_InfoDialog> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _customer = TextEditingController(text: widget.initial?.customerName ?? '');
  late final _desc = TextEditingController(text: widget.initial?.description ?? '');
  late JobType _jobType = widget.initial?.jobType ?? JobType.install;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _customer.dispose();
    _desc.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isEmpty) return setState(() => _error = 'Nama proyek wajib diisi.');
    if (widget.initial?.hasRab == true && _customer.text.trim().isEmpty) {
      return setState(() => _error = 'Nama pelanggan wajib karena proyek sudah punya RAB.');
    }
    Navigator.pop(
      context,
      ProjectInfoInput(
        name: _name.text.trim(),
        customerName: _customer.text.trim(),
        jobType: _jobType,
        description: _desc.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final creating = widget.initial == null;
    return AlertDialog(
      title: Text(creating ? 'Proyek baru' : 'Ubah info proyek'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (creating) ...[
                Text(
                  'Proyek dari penawaran sebaiknya dibuat lewat RAB → Deal. Pakai ini untuk pekerjaan tanpa RAB.',
                  style: AppFonts.sans(size: 13, color: context.tokens.textMuted),
                ),
                const SizedBox(height: 14),
              ],
              const SmallLabel('Nama proyek'),
              const SizedBox(height: 6),
              TextField(
                key: const Key('project-form-name'),
                controller: _name,
                autofocus: creating,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'mis. Hotel Tunjungan — Lobby & Parkir'),
              ),
              const SizedBox(height: 14),
              const SmallLabel('Pelanggan'),
              const SizedBox(height: 6),
              TextField(
                key: const Key('project-form-customer'),
                controller: _customer,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(hintText: 'nama klien / toko'),
              ),
              const SizedBox(height: 14),
              const SmallLabel('Tipe pekerjaan'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final j in JobType.values)
                    PillChip(
                      key: Key('project-form-job-${j.name}'),
                      label: j.label,
                      selected: _jobType == j,
                      onTap: () => setState(() => _jobType = j),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              const SmallLabel('Deskripsi'),
              const SizedBox(height: 6),
              TextField(
                key: const Key('project-form-desc'),
                controller: _desc,
                maxLines: 3,
                decoration: const InputDecoration(hintText: 'Ringkas lokasi, paket, atau catatan lapangan'),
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
          key: const Key('project-form-submit'),
          onPressed: _submit,
          child: Text(creating ? 'Buat proyek' : 'Simpan'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------

/// Atur upah teknisi. [shareable] = sisa jasa untuk upah (dipakai tombol "Bagi rata").
Future<List<Wage>?> showWagesDialog(BuildContext context, {required List<Wage> wages, required int shareable}) =>
    showDialog<List<Wage>>(
      context: context,
      builder: (_) => _WagesDialog(wages: wages, shareable: shareable),
    );

class _WageRow {
  _WageRow(this.technicianId, int amount)
    : amount = TextEditingController(text: amount == 0 ? '' : formatNumber(amount));

  int? technicianId;
  final TextEditingController amount;
}

class _WagesDialog extends ConsumerStatefulWidget {
  const _WagesDialog({required this.wages, required this.shareable});

  final List<Wage> wages;
  final int shareable;

  @override
  ConsumerState<_WagesDialog> createState() => _WagesDialogState();
}

class _WagesDialogState extends ConsumerState<_WagesDialog> {
  late final List<_WageRow> _rows = [for (final w in widget.wages) _WageRow(w.technicianId, w.amount)];
  String? _error;

  @override
  void dispose() {
    for (final r in _rows) {
      r.amount.dispose();
    }
    super.dispose();
  }

  void _splitEvenly() {
    if (_rows.isEmpty) return;
    final each = (widget.shareable / _rows.length).floor();
    setState(() {
      for (final r in _rows) {
        r.amount.text = formatNumber(each < 0 ? 0 : each);
      }
    });
  }

  void _submit(List<Technician> techs) {
    final ids = <int>{};
    final out = <Wage>[];
    for (final r in _rows) {
      if (r.technicianId == null) return setState(() => _error = 'Pilih teknisi di setiap baris.');
      if (!ids.add(r.technicianId!)) return setState(() => _error = 'Teknisi yang sama muncul dua kali.');
      final name = techs.where((t) => t.id == r.technicianId).map((t) => t.name).firstOrNull ?? '';
      out.add(Wage(technicianId: r.technicianId!, name: name, amount: parseDigits(r.amount.text)));
    }
    Navigator.pop(context, out);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final techs = ref.watch(techniciansProvider);
    final list = techs.value ?? const <Technician>[];
    final total = _rows.fold(0, (s, r) => s + parseDigits(r.amount.text));
    return AlertDialog(
      title: const Text('Upah teknisi'),
      content: SizedBox(
        width: 520,
        child: switch (techs) {
          AsyncValue(:final error?) when list.isEmpty => ErrorView(error: error),
          AsyncValue(hasValue: false) => const SizedBox(height: 120, child: LoadingView()),
          _ => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('Belum ada teknisi di proyek ini.', style: AppFonts.sans(size: 13, color: t.textMuted)),
                ),
              for (final (i, r) in _rows.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: DropdownButtonFormField<int>(
                          key: Key('wage-tech-$i'),
                          initialValue: list.any((x) => x.id == r.technicianId) ? r.technicianId : null,
                          isExpanded: true,
                          hint: const Text('Pilih teknisi'),
                          items: [for (final x in list) DropdownMenuItem(value: x.id, child: Text(x.name))],
                          onChanged: (v) => setState(() => r.technicianId = v),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          key: Key('wage-amount-$i'),
                          controller: r.amount,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(12),
                            ThousandsFormatter(),
                          ],
                          onChanged: (_) => setState(() {}),
                          style: AppFonts.mono(size: 14, color: t.text),
                          decoration: const InputDecoration(prefixText: 'Rp '),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Hapus',
                        onPressed: () => setState(() => _rows.removeAt(i).amount.dispose()),
                        icon: Icon(Icons.close, size: 18, color: t.textMuted),
                      ),
                    ],
                  ),
                ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton.icon(
                    key: const Key('wage-add'),
                    onPressed: () => setState(() => _rows.add(_WageRow(null, 0))),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Tambah teknisi'),
                  ),
                  if (_rows.isNotEmpty && widget.shareable > 0)
                    TextButton(
                      key: const Key('wage-split'),
                      onPressed: _splitEvenly,
                      child: Text('Bagi rata ${formatIDR(widget.shareable)}'),
                    ),
                ],
              ),
              const Divider(),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text('Total upah', style: AppFonts.sans(size: 13, color: t.textMuted)),
                  ),
                  Text(
                    formatIDR(total),
                    style: AppFonts.mono(size: 14, weight: FontWeight.w600, color: t.text),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: AppFonts.sans(size: 13, color: Palette.red600)),
              ],
            ],
          ),
        },
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(key: const Key('wage-save'), onPressed: () => _submit(list), child: const Text('Simpan')),
      ],
    );
  }
}
