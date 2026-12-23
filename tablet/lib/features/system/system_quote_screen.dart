import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/json.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart' show SearchBox;
import '../../widgets/common.dart';
import '../../widgets/form_sheet.dart';
import '../../widgets/row_menu.dart';
import 'document_share.dart';
import 'row_fields.dart';
import 'system_data.dart';

/// true selama editor penawaran punya perubahan yang belum disimpan; dibaca rute saat akan ditinggalkan.
final quoteDirtyProvider = NotifierProvider<QuoteDirty, bool>(QuoteDirty.new);

class QuoteDirty extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool v) {
    if (ref.mounted) state = v;
  }
}

/// Tanya sebelum meninggalkan editor yang belum disimpan.
Future<bool> confirmLeaveQuote(BuildContext context, Ref ref) async {
  if (!ref.read(quoteDirtyProvider)) return true;
  final leave = await confirmDialog(
    context,
    title: 'Tinggalkan halaman',
    message: 'Perubahan belum disimpan. Tinggalkan halaman?',
    confirmText: 'Tinggalkan',
    danger: true,
  );
  if (leave) ref.read(quoteDirtyProvider.notifier).set(false);
  return leave;
}

/// Editor penawaran sistem: modul, biaya, termin, dan syarat.
class SystemQuoteScreen extends ConsumerStatefulWidget {
  const SystemQuoteScreen({super.key, required this.id});

  final int id;

  @override
  ConsumerState<SystemQuoteScreen> createState() => _SystemQuoteScreenState();
}

class _SystemQuoteScreenState extends ConsumerState<SystemQuoteScreen> {
  static const _lists = ['modules', 'fixedItems', 'recurringItems', 'terms'];

  Json? _quote;
  late Json _form;
  String _saved = '';
  bool _busy = false;
  late final QuoteDirty _dirtyFlag = ref.read(quoteDirtyProvider.notifier);

  bool get _dirty => _quote != null && jsonEncode(_form) != _saved;
  bool get _draft => asStr(_quote?['status']) == 'draft';
  ApiClient get _api => ref.read(apiClientProvider);
  String get _path => '/api/system-quotes/${widget.id}';

  @override
  void initState() {
    super.initState();
    _dirtyFlag;
  }

  @override
  void dispose() {
    // Dilepas setelah pohon selesai dibongkar; provider tidak boleh berubah saat itu.
    final flag = _dirtyFlag;
    Future.microtask(() => flag.set(false));
    super.dispose();
  }

  void _load(Json q) {
    _quote = q;
    _form = {
      'validUntil': asStr(q['validUntil']),
      'recurringCycle': asStr(q['recurringCycle']),
      'discount': asInt(q['discount']),
      'changeNote': asStr(q['changeNote']),
      'termsText': asStr(q['termsText']),
      // Salinan dalam, supaya data asli tidak ikut berubah.
      for (final k in _lists) k: [for (final r in asMaps(jsonDecode(jsonEncode(q[k] ?? const [])))) r],
    };
    _saved = jsonEncode(_form);
  }

  List<Json> _rows(String key) => _form[key] as List<Json>;

  void _changed() {
    setState(() {});
    _dirtyFlag.set(_draft && _dirty);
  }

  void _edit(VoidCallback change) {
    change();
    _changed();
  }

  // -------------------------------------------------------------------------
  // Aksi

  Future<bool> _run(Future<void> Function() action, {String? done}) async {
    setState(() => _busy = true);
    final ok = await runAction(context, action, done: done);
    if (mounted) setState(() => _busy = false);
    return ok;
  }

  Future<void> _reload() async {
    final q = asMap(await _api.get<dynamic>(_path));
    if (!mounted) return;
    setState(() => _load(q));
    _dirtyFlag.set(false);
    final id = asInt(q['projectId']);
    ref.invalidate(systemProjectProvider(id));
    ref.invalidate(systemProjectsProvider);
    ref.invalidate(systemQuoteProvider(widget.id));
  }

  Future<bool> _save({bool silent = false}) => _run(() async {
    await _api.put<dynamic>(_path, body: _form);
    await _reload();
  }, done: silent ? null : 'Penawaran tersimpan.');

  Future<bool> _saveIfNeeded() async => !_draft || !_dirty || await _save(silent: true);

  Future<void> _setStatus(String status, String title, String message, String confirm, {bool danger = false}) async {
    if (!await confirmDialog(context, title: title, message: message, confirmText: confirm, danger: danger)) return;
    if (!mounted || !await _saveIfNeeded() || !mounted) return;
    await _run(() async {
      await _api.post<dynamic>('$_path/status', body: {'status': status});
      await _reload();
    }, done: 'Penawaran sekarang ${quoteStatus(status).$1.toLowerCase()}.');
  }

  Future<void> _share({required bool open}) async {
    if (!await _saveIfNeeded() || !mounted) return;
    await shareDocument(
      context,
      ref,
      '$_path/share',
      title: 'Penawaran ${asStr(_quote!['number'])}',
      contact: asStr(asMap(_quote!['project'])['customerContact']),
      open: open,
    );
  }

  Future<void> _refreshRates() async {
    if (!await _saveIfNeeded() || !mounted) return;
    var updated = 0;
    final ok = await _run(() async {
      updated = asInt(asMap(await _api.post<dynamic>('$_path/refresh-rates'))['updated']);
      await _reload();
    });
    if (ok && mounted) {
      showMessage(context, updated > 0 ? '$updated baris tarif diperbarui.' : 'Tarif sudah terbaru.');
    }
  }

  Future<void> _newVersion() async {
    final q = _quote!;
    final id = await showFormSheet<int>(
      context,
      title: 'Buat versi baru',
      subtitle: 'Isinya disalin dari ${asStr(q['number'])} versi ${asInt(q['version'])}',
      saveLabel: 'Buat versi',
      saveIcon: HeroiconsOutline.documentDuplicate,
      fields: (f) => [f.text('note', 'Catatan perubahan', hint: 'Modul laporan ditambahkan', help: 'Opsional')],
      onSave: (f) async => asInt(
        asMap(
          await _api.post<dynamic>(
            '/api/system-projects/${asInt(q['projectId'])}/quotes',
            body: {'fromQuoteId': widget.id, 'changeNote': f.str('note')},
          ),
        )['id'],
      ),
    );
    if (id == null || !mounted) return;
    ref.invalidate(systemProjectProvider(asInt(q['projectId'])));
    context.go('/system-projects/quotes/$id');
  }

  Future<void> _remove() async {
    if (!await confirmDialog(
      context,
      title: 'Hapus draf',
      message: 'Hapus draf penawaran ini?',
      confirmText: 'Hapus',
      danger: true,
    )) {
      return;
    }
    if (!mounted || !await _run(() => _api.delete<dynamic>(_path)) || !mounted) return;
    final project = asInt(_quote!['projectId']);
    _dirtyFlag.set(false);
    ref.invalidate(systemProjectProvider(project));
    ref.invalidate(systemProjectsProvider);
    context.go('/system-projects/$project');
  }

  // -------------------------------------------------------------------------
  // Tampilan

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(systemQuoteProvider(widget.id));
    if (_quote == null && async.hasValue) _load(async.requireValue);
    if (_quote == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(title: 'Penawaran', back: 'Proyek sistem', onBack: () => context.go('/system-projects')),
          Expanded(
            child: async.hasError
                ? ErrorView(error: async.error!, onRetry: () => ref.invalidate(systemQuoteProvider(widget.id)))
                : const LoadingView(),
          ),
        ],
      );
    }
    final q = _quote!;
    final status = asStr(q['status']);
    final project = asMap(q['project']);
    final totals = QuoteTotals(_form, rounding: asInt(q['rounding']));
    final roles = ref.watch(systemRolesProvider).value ?? const <SystemRole>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: '${asStr(q['number'])}, versi ${asInt(q['version'])}',
          titleKey: const Key('quote-title'),
          back: asStr(project['name']),
          onBack: () => context.go('/system-projects/${asInt(q['projectId'])}'),
          subtitleWidget: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(asStr(project['customerName']), style: AppFonts.sans(color: context.tokens.textMuted)),
              StatusBadge(quoteStatus(status).$1, tone: quoteStatus(status).$2),
              for (final v in asMaps(q['versions']))
                if (asInt(v['id']) != widget.id)
                  LinkAction(
                    'Versi ${asInt(v['version'])} ${quoteStatus(asStr(v['status'])).$1.toLowerCase()}',
                    onTap: () => context.go('/system-projects/quotes/${asInt(v['id'])}'),
                  ),
            ],
          ),
          actions: _actions(status),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
            children: [
              if (!_draft) ...[
                NoteBox(
                  'Penawaran ${quoteStatus(status).$1.toLowerCase()} hanya bisa dilihat.'
                  '${status == 'replaced' ? '' : ' Untuk mengubah isinya, buat versi baru.'}',
                  tone: Tone.gray,
                ),
                const SizedBox(height: 20),
              ],
              SplitColumns(left: _left(totals, roles), right: _right(totals, roles)),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _actions(String status) {
    if (status == 'replaced') return const [];
    final sent = status == 'sent';
    return [
      if (!isNarrow(context))
        OutlinedButton(onPressed: _busy ? null : () => _share(open: true), child: const Text('Lihat dokumen')),
      if (_draft) ...[
        OutlinedButton(
          key: const Key('quote-save'),
          onPressed: _busy || !_dirty ? null : _save,
          child: const Text('Simpan'),
        ),
        FilledButton.icon(
          key: const Key('quote-send'),
          onPressed: _busy
              ? null
              : () => _setStatus(
                  'sent',
                  'Tandai terkirim',
                  'Tandai penawaran sudah dikirim ke klien? Setelah itu isinya terkunci, '
                      'perubahan dibuat sebagai versi baru.',
                  'Ya, terkirim',
                ),
          icon: const Icon(HeroiconsOutline.paperAirplane),
          label: const Text('Tandai terkirim'),
        ),
      ] else if (sent)
        FilledButton.icon(
          key: const Key('quote-approve'),
          onPressed: _busy
              ? null
              : () => _setStatus(
                  'approved',
                  'Penawaran disetujui',
                  'Klien menyetujui penawaran ini? Proyek pindah ke tahap Deal.',
                  'Ya, disetujui',
                ),
          icon: const Icon(HeroiconsOutline.check),
          label: const Text('Disetujui'),
        )
      else
        OutlinedButton(onPressed: _busy ? null : _newVersion, child: const Text('Versi baru')),
      RowMenu(outlined: true, tooltip: 'Aksi penawaran', [
        if (isNarrow(context)) MenuAction('Lihat dokumen', () => _share(open: true)),
        MenuAction('Bagikan ke klien', () => _share(open: false)),
        if (!_draft) MenuAction('Buat versi baru', _newVersion),
        if (sent) ...[
          MenuAction(
            'Tandai ditolak',
            () => _setStatus('rejected', 'Penawaran ditolak', 'Tandai penawaran ditolak?', 'Ya, ditolak', danger: true),
          ),
          MenuAction(
            'Kembalikan ke draf',
            () => _setStatus('draft', 'Kembali ke draf', 'Kembalikan ke draf untuk diubah?', 'Ya, ke draf'),
          ),
        ],
        if (_draft) MenuAction('Hapus draf', _remove, danger: true),
      ]),
    ];
  }

  Widget _add(String label, VoidCallback onTap, {Key? key}) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      key: key,
      onPressed: onTap,
      icon: const Icon(HeroiconsOutline.plus, size: 18),
      label: Text(label),
    ),
  );

  List<Widget> _left(QuoteTotals t, List<SystemRole> roles) {
    final modules = _rows('modules');
    final cycle = cycleWord(asStr(_form['recurringCycle']));
    return [
      Row(
        children: [
          const Expanded(child: PanelTitle('Modul')),
          if (_draft) ...[
            OutlinedButton(
              key: const Key('quote-from-template'),
              onPressed: () => _pickTemplates(roles),
              child: const Text('Dari template'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              key: const Key('quote-blank-module'),
              onPressed: () => _edit(
                () => modules.add({
                  'templateId': null,
                  'name': '',
                  'description': '',
                  'roles': [if (nextRole(roles, const []) case final r?) roleLine(r)],
                }),
              ),
              icon: const Icon(HeroiconsOutline.plus),
              label: const Text('Modul kosong'),
            ),
          ],
        ],
      ),
      if (modules.isEmpty) const EmptyPanel('Belum ada modul. Ambil dari template atau mulai dari modul kosong.'),
      for (final (i, m) in modules.indexed) _module(i, m, t, roles),
      Panel(
        title: 'Biaya tetap',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Hint('Server, domain, lisensi, pelatihan'),
            const SizedBox(height: 12),
            for (final r in _rows('fixedItems'))
              _line(r, 'fixedItems', 'biaya', [
                Expanded(child: _field(r, 'name', hint: 'Nama biaya')),
                SizedBox(width: 170, child: _field(r, 'amount', input: RowInput.money)),
              ]),
            if (_draft)
              _add('Tambah biaya', () => _edit(() => _rows('fixedItems').add({'name': '', 'amount': 0})))
            else if (_rows('fixedItems').isEmpty)
              const Hint('Tidak ada.'),
          ],
        ),
      ),
      Panel(
        title: 'Biaya berulang per $cycle',
        trailing: SizedBox(
          width: 140,
          child: _draft
              ? AppSelect<String>(
                  options: const [SelectOption('monthly', 'Bulanan'), SelectOption('yearly', 'Tahunan')],
                  value: asStr(_form['recurringCycle']),
                  onChanged: (v) => _edit(() => _form['recurringCycle'] = v),
                )
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Hint('Menjadi langganan setelah serah terima'),
            const SizedBox(height: 12),
            if (_rows('recurringItems').isNotEmpty)
              Padding(
                padding: EdgeInsets.only(bottom: 6, right: _draft ? 48 : 0),
                child: const Row(
                  children: [
                    Expanded(child: SmallLabel('Item')),
                    SizedBox(width: 158, child: SmallLabel('Harga')),
                    SizedBox(width: 158, child: SmallLabel('Biaya internal')),
                  ],
                ),
              ),
            for (final r in _rows('recurringItems'))
              _line(r, 'recurringItems', 'biaya berulang', [
                Expanded(child: _field(r, 'name', hint: 'Hosting dan pemeliharaan')),
                SizedBox(width: 150, child: _field(r, 'amount', input: RowInput.money)),
                SizedBox(width: 150, child: _field(r, 'costAmount', input: RowInput.money)),
              ]),
            if (_draft)
              _add(
                'Tambah biaya',
                () => _edit(
                  () => _rows('recurringItems').add({'name': '', 'description': '', 'amount': 0, 'costAmount': 0}),
                ),
              )
            else if (_rows('recurringItems').isEmpty)
              const Hint('Tidak ada.'),
          ],
        ),
      ),
      _terms(t),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FieldPair(
              Labeled('Berlaku sampai', _validUntil()),
              Labeled('Catatan perubahan versi', _field(_form, 'changeNote', hint: 'Modul laporan ditambahkan')),
            ),
            const SizedBox(height: 16),
            Labeled(
              'Syarat, tampil ke klien',
              _field(_form, 'termsText', hint: 'Garansi perbaikan 3 bulan setelah serah terima', lines: 4),
            ),
          ],
        ),
      ),
    ];
  }

  /// Kolom terikat ke [row]. Kuncinya objek baris, jadi muat ulang membuat isian baru.
  Widget _field(
    Json row,
    String name, {
    RowInput input = RowInput.text,
    String? hint,
    String? suffix,
    int lines = 1,
    Key? fieldKey,
  }) => RowField(
    row,
    name,
    key: ValueKey((identityHashCode(row), name)),
    input: input,
    hint: hint,
    suffix: suffix,
    lines: lines,
    enabled: _draft,
    fieldKey: fieldKey,
    onChanged: _changed,
  );

  /// Satu baris isian dengan tombol hapus di ujungnya.
  Widget _line(Json row, String list, String noun, List<Widget> cells) => Padding(
    key: ObjectKey(row),
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        for (final (i, c) in cells.indexed) ...[if (i > 0) const SizedBox(width: 8), c],
        if (_draft) RemoveRow('Hapus $noun', () => _edit(() => _rows(list).remove(row))),
      ],
    ),
  );

  Widget _validUntil() {
    final d = parseYmd(_form['validUntil']);
    return PickerField(
      text: d == null ? 'Pilih tanggal' : formatDate(d),
      muted: d == null,
      icon: HeroiconsOutline.calendar,
      onClear: _draft && d != null ? () => _edit(() => _form['validUntil'] = '') : null,
      onTap: () async {
        if (!_draft) return;
        final now = DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: d ?? addDays(now, 14),
          firstDate: DateTime(2020),
          lastDate: DateTime(now.year + 2, 12, 31),
        );
        if (picked != null && mounted) _edit(() => _form['validUntil'] = toYmd(picked));
      },
    );
  }

  Future<void> _removeModule(Json m) async {
    final name = asStr(m['name']);
    if (name.isNotEmpty &&
        !await confirmDialog(
          context,
          title: 'Hapus modul',
          message: 'Hapus modul "$name" dari penawaran?',
          confirmText: 'Hapus',
          danger: true,
        )) {
      return;
    }
    if (mounted) _edit(() => _rows('modules').remove(m));
  }

  Widget _module(int i, Json m, QuoteTotals t, List<SystemRole> roles) {
    final tokens = context.tokens;
    final modules = _rows('modules');
    final lines = asMaps(m['roles']);
    void setRoles(List<Json> v) => _edit(() => m['roles'] = v);
    void move(int by) => _edit(() => modules.insert(i + by, modules.removeAt(i)));
    return Panel(
      key: ObjectKey(m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 28,
                height: 28,
                margin: const EdgeInsets.only(top: 10, right: 12),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: tokens.track, shape: BoxShape.circle),
                child: Text(
                  '${i + 1}',
                  style: AppFonts.sans(size: 12, weight: FontWeight.w600, color: tokens.text),
                ),
              ),
              Expanded(
                child: _draft
                    ? Column(
                        children: [
                          _field(m, 'name', hint: 'Nama modul', fieldKey: Key('module-name-$i')),
                          const SizedBox(height: 8),
                          _field(m, 'description', hint: 'Deskripsi untuk klien, opsional'),
                        ],
                      )
                    : Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: CellNote(asStr(m['name']), asStr(m['description']), strong: true),
                      ),
              ),
              SizedBox(
                width: 132,
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: CellNote(
                    formatIDR(t.modules[i].price),
                    daysText(t.modules[i].days),
                    strong: true,
                    right: true,
                  ),
                ),
              ),
              if (_draft)
                RowMenu(tooltip: 'Aksi modul ${i + 1}', [
                  if (i > 0) MenuAction('Naikkan', () => move(-1)),
                  if (i < modules.length - 1) MenuAction('Turunkan', () => move(1)),
                  MenuAction('Hapus modul', () => _removeModule(m), danger: true),
                ]),
            ],
          ),
          const SizedBox(height: 16),
          for (final l in lines)
            Padding(
              key: ObjectKey(l),
              padding: const EdgeInsets.only(left: 40, bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: _draft
                        ? AppSelect<int>(
                            options: roleOptions(roles, l),
                            value: l['roleId'] as int?,
                            hint: asStr(l['roleName']).isEmpty ? 'Pilih peran' : asStr(l['roleName']),
                            onChanged: (v) {
                              final role = roles.where((r) => r.id == v).firstOrNull;
                              if (role != null) _edit(() => l.addAll(roleLine(role, days: asNum(l['days']))));
                            },
                          )
                        : Text(asStr(l['roleName']), style: AppFonts.sans(color: tokens.textMuted)),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 112,
                    child: _draft
                        ? _field(l, 'days', input: RowInput.decimal, suffix: 'hari')
                        : Text(daysText(asNum(l['days'])), textAlign: TextAlign.right),
                  ),
                  SizedBox(
                    width: 148,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: CellNote(
                        formatIDR((asNum(l['days']) * asInt(l['dayRate'])).round()),
                        '${formatIDR(asInt(l['dayRate']))} per hari',
                        right: true,
                      ),
                    ),
                  ),
                  if (_draft) RemoveRow('Hapus peran', () => setRoles([...lines]..remove(l))),
                ],
              ),
            ),
          if (_draft)
            Padding(
              padding: const EdgeInsets.only(left: 28),
              child: _add('Tambah peran', () => setRoles([...lines, roleLine(nextRole(roles, lines))])),
            ),
        ],
      ),
    );
  }

  Widget _terms(QuoteTotals t) {
    final terms = _rows('terms');
    final valid = terms.isEmpty || t.percentSum == 100;
    return Panel(
      title: 'Usulan termin',
      trailing: Text(
        '${decimal(t.percentSum)}%${valid ? '' : ', harus 100%'}',
        key: const Key('terms-sum'),
        style: AppFonts.sans(color: valid ? context.tokens.textMuted : dangerText(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, r) in terms.indexed)
            _line(r, 'terms', 'termin', [
              Expanded(flex: 2, child: _field(r, 'label', hint: 'Nama termin')),
              Expanded(
                flex: 3,
                child: _draft
                    ? AppSelect<String>(
                        options: [
                          for (final o in {...termTriggers, if (asStr(r['trigger']).isNotEmpty) asStr(r['trigger'])})
                            SelectOption(o, o),
                        ],
                        value: asStr(r['trigger']).isEmpty ? null : asStr(r['trigger']),
                        hint: 'Pemicu',
                        onChanged: (v) => _edit(() => r['trigger'] = v ?? ''),
                      )
                    : Text(asStr(r['trigger']), style: AppFonts.sans(color: context.tokens.textMuted)),
              ),
              SizedBox(
                width: 88,
                child: _field(r, 'percent', input: RowInput.decimal, suffix: '%'),
              ),
              SizedBox(
                width: 116,
                child: Text(
                  formatIDR(t.termAmounts[i]),
                  textAlign: TextAlign.right,
                  style: AppFonts.sans(weight: FontWeight.w500, color: context.tokens.text),
                ),
              ),
            ]),
          if (_draft)
            _add(
              'Tambah termin',
              () => _edit(() => terms.add({'label': 'Termin ${terms.length + 1}', 'trigger': '', 'percent': 0})),
            ),
        ],
      ),
    );
  }

  List<Widget> _right(QuoteTotals t, List<SystemRole> roles) {
    final cycle = cycleWord(asStr(_form['recurringCycle']));
    final byRole = <String, ({double days, double amount})>{};
    var stale = 0;
    for (final m in _rows('modules')) {
      for (final r in asMaps(m['roles'])) {
        final name = asStr(r['roleName']);
        final days = asNum(r['days']);
        final now = byRole[name] ?? (days: 0.0, amount: 0.0);
        byRole[name] = (days: now.days + days, amount: now.amount + days * asInt(r['dayRate']));
        final role = roles.where((x) => x.id == r['roleId']).firstOrNull;
        if (role != null && (role.dayRate != asInt(r['dayRate']) || role.j['dayCost'] != r['dayCost'])) stale++;
      }
    }
    final recurringMargin = t.recurringTotal - t.recurringCost;
    return [
      NightPanel(
        title: 'Ringkasan',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SumRow(
              '${_rows('modules').length} modul, ${daysText(t.totalDays)}',
              formatIDR(t.modulesTotal),
              night: true,
            ),
            SumRow('Biaya tetap', formatIDR(t.fixedTotal), night: true),
            if (_draft)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Diskon', style: AppFonts.sans(color: NightPanel.muted)),
                    ),
                    SizedBox(
                      width: 160,
                      child: _field(_form, 'discount', input: RowInput.money, fieldKey: const Key('quote-discount')),
                    ),
                  ],
                ),
              )
            else
              SumRow('Diskon', '${t.discount > 0 ? '-' : ''}${formatIDR(t.discount)}', night: true),
            SumRow('Total', formatIDR(t.total), night: true, strong: true, valueKey: const Key('quote-total')),
            if (t.recurringTotal > 0) SumRow('Berulang per $cycle', formatIDR(t.recurringTotal), night: true),
          ],
        ),
      ),
      Panel(
        title: 'Internal',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final e in byRole.entries)
              SumRow('${e.key}, ${daysText(e.value.days)}', formatIDR(e.value.amount.round())),
            Divider(height: 20, color: context.tokens.border),
            SumRow('Biaya tim', formatIDR(t.internalCost)),
            SumRow(
              'Margin, ${decimal(t.marginPercent, digits: 1)}%',
              money(t.margin),
              color: t.margin < 0 ? dangerText(context) : null,
            ),
            if (t.recurringTotal > 0)
              SumRow(
                'Margin berulang per $cycle',
                money(recurringMargin),
                color: recurringMargin < 0 ? dangerText(context) : null,
              ),
          ],
        ),
      ),
      const NoteBox('Bagian Internal tidak tampil di dokumen klien.'),
      if (_draft && stale > 0)
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NoteBox('$stale baris memakai tarif lama.', tone: Tone.amber),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('quote-rates'),
                onPressed: _busy ? null : _refreshRates,
                icon: const Icon(HeroiconsOutline.arrowPath),
                label: const Text('Pakai tarif terbaru'),
              ),
            ],
          ),
        ),
    ];
  }

  Future<void> _pickTemplates(List<SystemRole> roles) => showDialog<void>(
    context: context,
    builder: (_) => _TemplatePicker(
      onAdd: (t) {
        final byId = {for (final r in roles) r.id: r};
        _edit(
          () => _rows('modules').add({
            'templateId': t.id,
            'name': t.name,
            'description': t.description,
            'roles': [for (final r in t.roles) roleLine(byId[asInt(r['roleId'])], days: asNum(r['days']))],
          }),
        );
        showMessage(context, 'Modul "${t.name}" ditambahkan.');
      },
    ),
  );
}

class _TemplatePicker extends ConsumerStatefulWidget {
  const _TemplatePicker({required this.onAdd});

  final ValueChanged<ModuleTemplate> onAdd;

  @override
  ConsumerState<_TemplatePicker> createState() => _TemplatePickerState();
}

class _TemplatePickerState extends ConsumerState<_TemplatePicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(moduleTemplatesProvider);
    final q = _query.trim().toLowerCase();
    final list = (async.value ?? const <ModuleTemplate>[])
        .where((t) => '${t.name} ${t.category}'.toLowerCase().contains(q))
        .toList();
    return AlertDialog(
      title: const Text('Tambah modul dari template'),
      content: SizedBox(
        width: 620,
        height: 460,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SearchBox(hint: 'Cari modul', width: null, onChanged: (v) => setState(() => _query = v)),
            const SizedBox(height: 8),
            Expanded(
              child: !async.hasValue
                  ? async.hasError
                        ? ErrorView(error: async.error!, onRetry: () => ref.invalidate(moduleTemplatesProvider))
                        : const LoadingView()
                  : list.isEmpty
                  ? const Center(child: Hint('Tidak ada template yang cocok.'))
                  : ListView(
                      children: [
                        for (final (i, t) in list.indexed)
                          ListLine(
                            title: t.name,
                            subtitle: [for (final r in t.roles) '${asStr(r['roleName'])} ${daysText(asNum(r['days']))}']
                                .join(', '),
                            value: formatIDR(t.price),
                            trailing: OutlinedButton(
                              key: Key('template-add-${t.id}'),
                              onPressed: () => widget.onAdd(t),
                              child: const Text('Tambah'),
                            ),
                            last: i == list.length - 1,
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        FilledButton.icon(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(HeroiconsOutline.check),
          label: const Text('Selesai'),
        ),
      ],
    );
  }
}
