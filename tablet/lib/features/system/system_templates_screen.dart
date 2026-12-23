import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/json.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart';
import '../../widgets/common.dart';
import '../../widgets/form_sheet.dart';
import '../../widgets/row_menu.dart';
import 'document_share.dart' show runAction;
import 'row_fields.dart';
import 'system_data.dart';
import 'system_dialogs.dart' show SumBox;

/// Modul siap pakai untuk penawaran: komposisi peran dan hari kerja.
class SystemTemplatesScreen extends ConsumerStatefulWidget {
  const SystemTemplatesScreen({super.key});

  @override
  ConsumerState<SystemTemplatesScreen> createState() => _SystemTemplatesScreenState();
}

class _SystemTemplatesScreenState extends ConsumerState<SystemTemplatesScreen> {
  static const _other = 'Lainnya';

  String _query = '';
  String _category = '';

  static String _categoryOf(ModuleTemplate t) => t.category.isEmpty ? _other : t.category;

  static String rolesText(ModuleTemplate t) => [
    for (final r in t.roles)
      '${asStr(r['roleName'])} ${daysText(asNum(r['days']))}${r['roleActive'] == false ? ' (nonaktif)' : ''}',
  ].join(', ');

  Future<void> _edit(List<SystemRole> roles, [ModuleTemplate? t]) async {
    if (await showTemplateForm(context, ref, roles, t) != true || !mounted) return;
    ref.invalidate(moduleTemplatesProvider);
    showMessage(context, 'Template modul tersimpan.');
  }

  Future<void> _remove(ModuleTemplate t) async {
    if (!await confirmDialog(
      context,
      title: 'Hapus template',
      message: 'Hapus template "${t.name}"? Penawaran yang sudah memakai modul ini tidak berubah.',
      confirmText: 'Hapus',
      danger: true,
    )) {
      return;
    }
    if (!mounted) return;
    final ok = await runAction(
      context,
      () => ref.read(apiClientProvider).delete<dynamic>('/api/system-module-templates/${t.id}'),
    );
    if (ok) ref.invalidate(moduleTemplatesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(moduleTemplatesProvider);
    final rolesAsync = ref.watch(systemRolesProvider);
    final roles = rolesAsync.value ?? const <SystemRole>[];
    final hasRole = roles.any((r) => r.active);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Template modul',
          subtitle: 'Modul siap pakai untuk penawaran baru',
          back: 'Proyek sistem',
          onBack: () => context.go('/system-projects'),
          actions: [
            SearchBox(hint: 'Cari modul', width: 220, onChanged: (v) => setState(() => _query = v)),
            FilledButton.icon(
              key: const Key('template-new'),
              onPressed: hasRole ? () => _edit(roles) : null,
              icon: const Icon(HeroiconsOutline.plus),
              label: const Text('Tambah modul'),
            ),
          ],
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
            child: switch (async) {
              AsyncValue(hasValue: true) => _content(
                async.requireValue,
                roles,
                noRole: rolesAsync.hasValue && !hasRole,
              ),
              AsyncValue(:final error?) => ErrorView(
                error: error,
                onRetry: () => ref.invalidate(moduleTemplatesProvider),
              ),
              _ => const LoadingView(),
            },
          ),
        ),
      ],
    );
  }

  Widget _content(List<ModuleTemplate> all, List<SystemRole> roles, {required bool noRole}) {
    final names = {for (final t in all) _categoryOf(t)}.toList()
      ..sort((a, b) => a == _other ? 1 : (b == _other ? -1 : a.compareTo(b)));
    final category = names.contains(_category) ? _category : '';
    final q = _query.trim().toLowerCase();
    final rows = all
        .where((t) => category.isEmpty || _categoryOf(t) == category)
        .where((t) => q.isEmpty || '${t.name} ${t.category} ${t.description}'.toLowerCase().contains(q))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (noRole) ...[
          const NoteBox(
            'Belum ada peran aktif. Atur dulu tarifnya di Pengaturan versi web, bagian Harga.',
            tone: Tone.amber,
          ),
          const SizedBox(height: 16),
        ],
        if (names.length > 1) ...[
          TabStrip<String>(
            value: category,
            onChanged: (v) => setState(() => _category = v),
            items: [
              TabItem('', 'Semua', count: all.length),
              for (final n in names) TabItem(n, n, count: all.where((t) => _categoryOf(t) == n).length),
            ],
          ),
          const SizedBox(height: 20),
        ],
        Expanded(
          child: AppTable(
            fill: true,
            cols: const [
              Col('Modul', flex: 5),
              Col('Kategori', flex: 2),
              Col('Hari kerja', flex: 4),
              Col('Harga', flex: 2, right: true),
              Col('', width: 152, right: true),
            ],
            onRefresh: () async => ref.invalidate(moduleTemplatesProvider),
            empty: EmptyState(
              icon: HeroiconsOutline.squares2x2,
              title: all.isEmpty ? 'Belum ada template modul' : 'Tidak ada modul yang cocok',
              text: all.isEmpty ? 'Template mempercepat penyusunan penawaran.' : 'Coba kata lain atau kategori lain.',
            ),
            footer: const Hint('Harga dihitung dari hari kerja kali tarif peran saat ini.'),
            rows: [
              for (final t in rows)
                TableLine([
                  CellTitle(t.name, subtitle: t.description),
                  _categoryOf(t),
                  CellNote(daysText(t.days), rolesText(t)),
                  CellMoney(formatIDR(t.price), strong: true),
                  RowActions(
                    label: 'Ubah',
                    onPressed: () => _edit(roles, t),
                    tooltip: 'Aksi ${t.name}',
                    menu: [MenuAction('Hapus modul', () => _remove(t), danger: true)],
                  ),
                ]),
            ],
          ),
        ),
      ],
    );
  }
}

Future<bool?> showTemplateForm(BuildContext context, WidgetRef ref, List<SystemRole> roles, [ModuleTemplate? t]) {
  final lines = <Json>[
    if (t == null) roleLine(nextRole(roles, const [])) else for (final r in t.roles) {...r},
  ];
  int rate(Json l) => roles.where((r) => r.id == l['roleId']).firstOrNull?.dayRate ?? 0;
  return showFormSheet<bool>(
    context,
    title: t == null ? 'Template modul baru' : 'Ubah template modul',
    width: 680,
    fields: (f) {
      final days = lines.fold<double>(0, (s, l) => s + asNum(l['days']));
      final price = lines.fold<double>(0, (s, l) => s + asNum(l['days']) * rate(l));
      return [
        FieldPair(
          f.text('name', 'Nama modul', initial: t?.name ?? '', hint: 'Booking', required: true),
          f.text('category', 'Kategori', initial: t?.category ?? '', hint: 'Layanan'),
        ),
        f.text('description', 'Deskripsi, tampil di penawaran klien', initial: t?.description ?? '', lines: 2),
        Row(
          children: [
            Expanded(
              child: Text(
                'Peran dan hari kerja',
                style: AppFonts.sans(weight: FontWeight.w600, color: context.tokens.text),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () {
                lines.add(roleLine(nextRole(roles, lines)));
                f.set('_lines', lines.length);
              },
              icon: const Icon(HeroiconsOutline.plus),
              label: const Text('Peran'),
            ),
          ],
        ),
        for (final l in lines)
          Row(
            key: ObjectKey(l),
            children: [
              Expanded(
                child: AppSelect<int>(
                  options: roleOptions(roles, l),
                  value: l['roleId'] as int?,
                  hint: 'Pilih peran',
                  onChanged: (v) {
                    l['roleId'] = v;
                    f.set('_role', v);
                  },
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 120,
                child: RowField(
                  l,
                  'days',
                  input: RowInput.decimal,
                  suffix: 'hari',
                  onChanged: () => f.set('_days', l['days']),
                ),
              ),
              SizedBox(
                width: 130,
                child: Text(
                  formatIDR((asNum(l['days']) * rate(l)).round()),
                  textAlign: TextAlign.right,
                  style: AppFonts.sans(weight: FontWeight.w500, color: context.tokens.text),
                ),
              ),
              RemoveRow('Hapus peran', () {
                lines.remove(l);
                f.set('_lines', lines.length);
              }),
            ],
          ),
        SumBox([('${decimal(days)} hari kerja, tarif saat ini', formatIDR(price.round()))]),
      ];
    },
    onSave: (f) async {
      final body = {
        for (final k in const ['name', 'category', 'description']) k: f.str(k),
        'roles': [
          for (final l in lines) {'roleId': l['roleId'], 'days': l['days']},
        ],
      };
      final api = ref.read(apiClientProvider);
      t == null
          ? await api.post<dynamic>('/api/system-module-templates', body: body)
          : await api.put<dynamic>('/api/system-module-templates/${t.id}', body: body);
      return true;
    },
  );
}
