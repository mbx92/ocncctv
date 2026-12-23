import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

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
  account('Akun & server'),
  business('Usaha & harga');

  const _Section(this.label);

  final String label;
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
    final user = ref.watch(authControllerProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Pengaturan',
          subtitle: 'Akun, tampilan, aplikasi, dan data usaha',
          bottom: user?.isTechnician ?? false
              ? null
              : SegmentedTabs<_Section>(
                  values: _Section.values,
                  value: _section,
                  label: (s) => s.label,
                  keyPrefix: 'settings',
                  onChanged: (s) => setState(() => _section = s),
                ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
            child: _section == _Section.account ? const _AccountSection() : const _BusinessSection(),
          ),
        ),
      ],
    );
  }
}

/// Dua kolom di lanskap, satu kolom di potret.
class _TwoColumns extends StatelessWidget {
  const _TwoColumns({required this.left, required this.right});

  final List<Widget> left;
  final List<Widget> right;

  @override
  Widget build(BuildContext context) {
    Widget column(List<Widget> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, w) in items.indexed) ...[if (i > 0) const SizedBox(height: 20), w],
      ],
    );
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < 900
          ? column([...left, ...right])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: column(left)),
                const SizedBox(width: 20),
                Expanded(child: column(right)),
              ],
            ),
    );
  }
}

class _AccountSection extends ConsumerWidget {
  const _AccountSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final user = ref.watch(authControllerProvider).value;
    final server = Uri.tryParse(ref.watch(serverUrlProvider))?.authority ?? ref.watch(serverUrlProvider);
    final version = ref.watch(appVersionProvider).value;
    final s = ref.watch(updateControllerProvider);
    final r = s.release;
    final checking = s.phase == UpdatePhase.checking;
    return _TwoColumns(
      left: [
        Panel(
          title: 'Akun',
          child: Column(
            children: [
              SumRow('Username', user?.username ?? '-'),
              SumRow('Peran', user?.roleLabel ?? '-'),
              const SumRow('Sesi', 'Tersimpan, berlaku 30 hari'),
            ],
          ),
        ),
        Panel(
          title: 'Server',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SumRow('Alamat', server ?? '-'),
              const SizedBox(height: 8),
              Text(
                'Untuk mengganti server, keluar lalu pilih Ubah server di layar Masuk.',
                style: AppFonts.sans(size: 12, color: t.textMuted, height: 1.4),
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const Key('settings-logout'),
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
            icon: const Icon(HeroiconsOutline.arrowRightStartOnRectangle),
            label: const Text('Keluar'),
          ),
        ),
      ],
      right: [
        const Panel(title: 'Tampilan', child: ThemePicker()),
        Panel(
          title: 'Aplikasi',
          trailing: s.hasUpdate
              ? null
              : LinkAction(
                  checking ? 'Memeriksa' : 'Periksa pembaruan',
                  key: const Key('settings-check-update'),
                  onTap: checking ? null : () => ref.read(updateControllerProvider.notifier).check(manual: true),
                ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SumRow('Versi terpasang', version?.label ?? '-', valueKey: const Key('settings-version')),
              if (r != null) SumRow('Rilis terbaru', '${r.versionName}, build ${r.versionCode}'),
              SumRow('Status', switch (s.phase) {
                _ when s.hasUpdate => 'Versi ${r!.versionName} tersedia',
                UpdatePhase.checking => 'Memeriksa',
                UpdatePhase.upToDate => 'Sudah versi terbaru',
                UpdatePhase.error => s.error ?? 'Gagal memeriksa',
                _ => 'Belum diperiksa',
              }),
              SumRow('Terakhir diperiksa', s.lastChecked == null ? 'Belum pernah' : formatDateTime(s.lastChecked!)),
              if (s.hasUpdate) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('settings-update'),
                  onPressed: () => showUpdateDialog(context),
                  icon: const Icon(HeroiconsOutline.arrowDownTray),
                  label: Text('Perbarui ke ${r!.versionName}'),
                ),
              ],
              if (r != null && r.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: t.surfaceMuted, borderRadius: BorderRadius.circular(12)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Yang baru di ${r.versionName}',
                        style: AppFonts.sans(weight: FontWeight.w600, color: t.text),
                      ),
                      const SizedBox(height: 4),
                      Text(r.notes, style: AppFonts.sans(color: t.textMuted, height: 1.5)),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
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
      AsyncValue(hasValue: true) => _TwoColumns(
        left: [
          Panel(
            title: 'Kop dokumen',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Labeled(
                  'Nama usaha',
                  TextField(
                    key: const Key('biz-name'),
                    controller: _name,
                    enabled: isAdmin,
                    decoration: const InputDecoration(),
                  ),
                ),
                const SizedBox(height: 12),
                Labeled(
                  'Alamat',
                  TextField(
                    controller: _address,
                    enabled: isAdmin,
                    minLines: 2,
                    maxLines: 3,
                    decoration: const InputDecoration(),
                  ),
                ),
                const SizedBox(height: 12),
                Labeled(
                  'Telepon',
                  TextField(
                    controller: _phone,
                    enabled: isAdmin,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(),
                  ),
                ),
              ],
            ),
          ),
        ],
        right: [
          Panel(
            title: 'Harga dan tautan',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Labeled(
                        'Margin bawaan',
                        TextField(
                          controller: _margin,
                          enabled: isAdmin,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: const InputDecoration(suffixText: '%'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AppSelect<int>(
                        value: _rounding,
                        label: 'Pembulatan harga jual',
                        options: [
                          for (final r in const [0, 100, 500, 1000, 5000])
                            SelectOption(r, r == 0 ? 'Tanpa pembulatan' : 'Ke atas Rp ${formatNumber(r)}'),
                        ],
                        onChanged: isAdmin ? (v) => setState(() => _rounding = v ?? 500) : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Labeled(
                        'Masa berlaku tautan',
                        TextField(
                          controller: _ttl,
                          enabled: isAdmin,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: const InputDecoration(suffixText: 'hari'),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Teks surat resmi penawaran dan invoice diatur di versi web, di Pengaturan bagian Dokumen.',
                  style: AppFonts.sans(size: 12, color: t.textMuted),
                ),
              ],
            ),
          ),
          if (isAdmin)
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: const Key('biz-save'),
                onPressed: _saving ? null : _save,
                icon: const Icon(HeroiconsOutline.check, size: 18),
                label: Text(_saving ? 'Menyimpan' : 'Simpan'),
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
