import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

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
    return FormDialog(
      title: creating ? 'Proyek baru' : 'Ubah info proyek',
      saveKey: const Key('project-form-submit'),
      saveLabel: creating ? 'Buat proyek' : 'Simpan',
      onSave: _submit,
      error: _error,
      children: [
        if (creating) ...[
          const NoteBox('Kalau sudah ada penawaran, buat proyeknya dari tombol Deal di RAB.'),
          const SizedBox(height: 16),
        ],
        const FieldLabel('Nama proyek', first: true),
        TextField(
          key: const Key('project-form-name'),
          controller: _name,
          autofocus: creating,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Pasang 8 kamera'),
        ),
        const FieldLabel('Pelanggan'),
        TextField(
          key: const Key('project-form-customer'),
          controller: _customer,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Nama klien atau toko'),
        ),
        const FieldLabel('Jenis pekerjaan'),
        TabStrip<JobType>(
          expand: true,
          items: [for (final j in JobType.values) TabItem(j, j.label, key: Key('project-form-job-${j.name}'))],
          value: _jobType,
          onChanged: (j) => setState(() => _jobType = j),
        ),
        const FieldLabel('Deskripsi'),
        TextField(
          key: const Key('project-form-desc'),
          controller: _desc,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'Lokasi, paket, atau catatan lapangan'),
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
    return FormDialog(
      title: 'Atur upah',
      saveKey: const Key('wage-save'),
      saveLabel: 'Simpan upah',
      onSave: techs.hasValue ? () => _submit(list) : null,
      error: _error,
      children: switch (techs) {
        AsyncValue(:final error?) when list.isEmpty => [ErrorView(error: error)],
        AsyncValue(hasValue: false) => const [SizedBox(height: 120, child: LoadingView())],
        _ => [
          if (_rows.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text('Belum ada teknisi di proyek ini.', style: AppFonts.sans(color: t.textMuted)),
            ),
          for (final (i, r) in _rows.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: AppSelect<int>(
                      key: Key('wage-tech-$i'),
                      value: r.technicianId,
                      hint: 'Pilih teknisi',
                      options: [for (final x in list) SelectOption(x.id, x.name)],
                      onChanged: (v) => setState(() => r.technicianId = v),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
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
                      decoration: const InputDecoration(prefixText: 'Rp '),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Hapus',
                    onPressed: () => setState(() => _rows.removeAt(i).amount.dispose()),
                    icon: Icon(HeroiconsOutline.trash, size: 18, color: t.textMuted),
                  ),
                ],
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('wage-add'),
                onPressed: () => setState(() => _rows.add(_WageRow(null, 0))),
                icon: const Icon(HeroiconsOutline.plus),
                label: const Text('Tambah teknisi'),
              ),
              if (_rows.isNotEmpty && widget.shareable > 0)
                OutlinedButton(
                  key: const Key('wage-split'),
                  onPressed: _splitEvenly,
                  child: Text('Bagi rata ${formatIDR(widget.shareable)}'),
                ),
            ],
          ),
          const SizedBox(height: 16),
          SumRow('Total upah', formatIDR(total), strong: true),
          if (widget.shareable > 0 && total > widget.shareable) ...[
            const SizedBox(height: 12),
            NoteBox(
              'Total upah melebihi sisa jasa ${formatIDR(widget.shareable)}, jadi mengurangi laba barang.',
              tone: Tone.amber,
            ),
          ],
        ],
      },
    );
  }
}
