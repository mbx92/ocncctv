import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_update.dart';
import '../../core/format.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../auth/auth.dart';
import '../rab/rab_detail_data.dart' show errorText;
import '../shell/profile_panel.dart' show ThemePicker;
import '../shell/update_prompt.dart';

enum _Section {
  account('Akun & server', Icons.person_outline),
  appearance('Tampilan', Icons.palette_outlined),
  app('Aplikasi', Icons.system_update_alt),
  business('Usaha & harga', Icons.storefront_outlined);

  const _Section(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// `GET /api/settings` — disimpan utuh karena `PUT` mengganti semua kolom.
final businessSettingsProvider = FutureProvider.autoDispose<Map<String, dynamic>>(
  (ref) => ref.watch(apiClientProvider).get<Map<String, dynamic>>('/api/settings'),
);

/// U5–U12 · Pengaturan.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  _Section _section = _Section.account;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final user = ref.watch(authControllerProvider).value;
    final sections = [
      for (final s in _Section.values)
        if (s != _Section.business || !(user?.isTechnician ?? false)) s,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PageHeader(title: 'Pengaturan', subtitle: 'Akun, tampilan, aplikasi, dan data usaha'),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 240,
                  child: Panel(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      children: [
                        for (final s in sections)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Material(
                              color: s == _section ? t.primarySoft : Colors.transparent,
                              borderRadius: BorderRadius.circular(t.radiusControl),
                              child: InkWell(
                                key: Key('settings-${s.name}'),
                                borderRadius: BorderRadius.circular(t.radiusControl),
                                onTap: () => setState(() => _section = s),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                                  child: Row(
                                    children: [
                                      Icon(s.icon, size: 20, color: s == _section ? t.primaryText : t.textMuted),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          s.label,
                                          style: AppFonts.sans(
                                            size: 14,
                                            weight: s == _section ? FontWeight.w600 : FontWeight.w400,
                                            color: s == _section ? t.primaryText : t.text,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: switch (_section) {
                        _Section.account => const _AccountSection(),
                        _Section.appearance => const Panel(title: 'Tema', child: ThemePicker()),
                        _Section.app => const _AppSection(),
                        _Section.business => const _BusinessSection(),
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

Widget _kv(BuildContext context, String k, String v, {bool mono = false}) {
  final t = context.tokens;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        SizedBox(
          width: 160,
          child: Text(k, style: AppFonts.sans(size: 13, color: t.textMuted)),
        ),
        Expanded(
          child: Text(
            v,
            style: mono ? AppFonts.mono(size: 13, color: t.text) : AppFonts.sans(size: 14, color: t.text),
          ),
        ),
      ],
    ),
  );
}

class _AccountSection extends ConsumerWidget {
  const _AccountSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final user = ref.watch(authControllerProvider).value;
    final server = ref.watch(serverUrlProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          title: 'Akun',
          child: Column(
            children: [
              _kv(context, 'Username', user?.username ?? '-'),
              _kv(context, 'Peran', user?.roleLabel ?? '-'),
              _kv(context, 'Sesi', 'Tersimpan di perangkat, berlaku 30 hari'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Panel(
          title: 'Server',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _kv(context, 'Alamat', server, mono: true),
              const SizedBox(height: 8),
              Text(
                'Untuk mengganti server, keluar lalu pilih "Ubah server" di layar Masuk.',
                style: AppFonts.sans(size: 12, color: t.textMuted),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const Key('settings-logout'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Palette.red700,
                    side: const BorderSide(color: Palette.red300),
                  ),
                  onPressed: () => ref.read(authControllerProvider.notifier).logout(),
                  icon: const Icon(Icons.logout, size: 18),
                  label: const Text('Keluar'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AppSection extends ConsumerWidget {
  const _AppSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final version = ref.watch(appVersionProvider).value;
    final s = ref.watch(updateControllerProvider);
    final r = s.release;
    final checking = s.phase == UpdatePhase.checking;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          title: 'Versi aplikasi',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: t.navBg, borderRadius: BorderRadius.circular(14)),
                    child: Image.asset('assets/logo-mark.png'),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'OCN Tablet',
                          style: AppFonts.sans(size: 16, weight: FontWeight.w600, color: t.text),
                        ),
                        Text(
                          version == null ? '…' : 'Versi ${version.label}',
                          key: const Key('settings-version'),
                          style: AppFonts.mono(size: 13, color: t.textMuted),
                        ),
                      ],
                    ),
                  ),
                  if (s.hasUpdate)
                    FilledButton.icon(
                      key: const Key('settings-update'),
                      onPressed: () => showUpdateDialog(context),
                      icon: const Icon(Icons.system_update_alt, size: 18),
                      label: Text('Perbarui ke ${r!.versionName}'),
                    )
                  else
                    OutlinedButton.icon(
                      key: const Key('settings-check-update'),
                      onPressed: checking
                          ? null
                          : () => ref.read(updateControllerProvider.notifier).check(manual: true),
                      icon: checking
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.refresh, size: 18),
                      label: const Text('Periksa pembaruan'),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 8),
              _kv(context, 'Status', switch (s.phase) {
                _ when s.hasUpdate => 'Versi ${r!.versionName} tersedia',
                UpdatePhase.checking => 'Memeriksa…',
                UpdatePhase.upToDate => 'Sudah versi terbaru',
                UpdatePhase.error => s.error ?? 'Gagal memeriksa',
                _ => 'Belum diperiksa',
              }),
              _kv(context, 'Terakhir diperiksa', s.lastChecked == null ? '—' : formatDateTime(s.lastChecked!)),
              if (r != null) _kv(context, 'Rilis terbaru di server', '${r.versionName} (build ${r.versionCode})'),
              const SizedBox(height: 8),
              Text(
                'Aplikasi memeriksa pembaruan saat dibuka dan saat kembali aktif. Admin merilis versi baru '
                'dari web: Pengaturan → Aplikasi tablet.',
                style: AppFonts.sans(size: 12, color: t.textMuted),
              ),
            ],
          ),
        ),
        if (r != null && r.notes.isNotEmpty) ...[
          const SizedBox(height: 16),
          Panel(
            title: 'Catatan rilis ${r.versionName}',
            child: Text(r.notes, style: AppFonts.sans(size: 14, color: t.text, height: 1.5)),
          ),
        ],
      ],
    );
  }
}

class _BusinessSection extends ConsumerStatefulWidget {
  const _BusinessSection();

  @override
  ConsumerState<_BusinessSection> createState() => _BusinessSectionState();
}

class _BusinessSectionState extends ConsumerState<_BusinessSection> {
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _margin = TextEditingController();
  final _ttl = TextEditingController();
  int _rounding = 500;
  Map<String, dynamic>? _loaded;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _address, _phone, _margin, _ttl]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(Map<String, dynamic> j) {
    _loaded = j;
    _name.text = '${j['invoiceBusinessName'] ?? 'OCN'}';
    _address.text = '${j['invoiceAddress'] ?? ''}';
    _phone.text = '${j['invoicePhone'] ?? ''}';
    _margin.text = '${(j['defaultMarginPercent'] as num?)?.round() ?? 40}';
    _ttl.text = '${j['invoiceShareTtlDays'] ?? 7}';
    _rounding = (j['salePriceRounding'] as num?)?.round() ?? 500;
  }

  Future<void> _save() async {
    final base = _loaded;
    if (base == null) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(apiClientProvider)
          .put<Object?>(
            '/api/settings',
            body: {
              ...base,
              'invoiceBusinessName': _name.text.trim(),
              'invoiceAddress': _address.text.trim(),
              'invoicePhone': _phone.text.trim(),
              'defaultMarginPercent': int.tryParse(_margin.text) ?? 40,
              'salePriceRounding': _rounding,
              'invoiceShareTtlDays': int.tryParse(_ttl.text) ?? 7,
            },
          );
      ref.invalidate(businessSettingsProvider);
      if (mounted) showMessage(context, 'Pengaturan tersimpan');
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final isAdmin = ref.watch(authControllerProvider).value?.isAdmin ?? false;
    final async = ref.watch(businessSettingsProvider);
    if (async.value != null && !identical(async.value, _loaded)) _fill(async.value!);
    return switch (async) {
      AsyncValue(:final error?) when !async.hasValue => ErrorView(
        error: error,
        onRetry: () => ref.invalidate(businessSettingsProvider),
      ),
      AsyncValue(hasValue: true) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Panel(
            title: 'Kop dokumen',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const Key('biz-name'),
                  controller: _name,
                  enabled: isAdmin,
                  decoration: const InputDecoration(labelText: 'Nama usaha'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _address,
                  enabled: isAdmin,
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Alamat'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _phone,
                  enabled: isAdmin,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Telepon'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Panel(
            title: 'Harga & tautan',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _margin,
                        enabled: isAdmin,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(labelText: 'Margin bawaan', suffixText: '%'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: _rounding,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Pembulatan harga jual'),
                        items: [
                          for (final r in const [0, 100, 500, 1000, 5000])
                            DropdownMenuItem(
                              value: r,
                              child: Text(
                                r == 0 ? 'Tanpa pembulatan' : 'Ke atas Rp ${formatNumber(r)}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: isAdmin ? (v) => setState(() => _rounding = v ?? 500) : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _ttl,
                        enabled: isAdmin,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(labelText: 'Masa berlaku tautan', suffixText: 'hari'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Teks surat resmi (penawaran & invoice) diatur di versi web: Pengaturan → Dokumen.',
                  style: AppFonts.sans(size: 12, color: t.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (isAdmin)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                key: const Key('biz-save'),
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.check, size: 18),
                label: Text(_saving ? 'Menyimpan…' : 'Simpan'),
              ),
            )
          else
            Text(
              'Hanya admin yang bisa mengubah pengaturan usaha.',
              style: AppFonts.sans(size: 13, color: t.textMuted),
            ),
        ],
      ),
      _ => const Padding(padding: EdgeInsets.all(40), child: LoadingView()),
    };
  }
}
