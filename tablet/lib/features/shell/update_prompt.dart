import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_update.dart';
import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../auth/auth.dart';

/// Memeriksa pembaruan saat aplikasi dibuka & kembali aktif, lalu menampilkan dialog bila ada versi baru.
class UpdateWatcher extends ConsumerStatefulWidget {
  const UpdateWatcher({super.key, required this.navigatorKey, required this.child});

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  ConsumerState<UpdateWatcher> createState() => _UpdateWatcherState();
}

class _UpdateWatcherState extends ConsumerState<UpdateWatcher> {
  late final AppLifecycleListener _lifecycle;
  bool _open = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Cek & unduh butuh sesi login, jadi hanya berjalan setelah masuk.
  void _check() {
    if (!mounted || ref.read(authControllerProvider).value == null) return;
    ref.read(updateControllerProvider.notifier).check();
  }

  Future<void> _prompt() async {
    final ctx = widget.navigatorKey.currentContext;
    if (_open || ctx == null) return;
    _open = true;
    await showUpdateDialog(ctx);
    _open = false;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authControllerProvider, (prev, next) {
      if (prev?.value == null && next.value != null) _check();
    });
    ref.listen<UpdateState>(updateControllerProvider, (prev, next) {
      final newlyFound = next.shouldPrompt && next.phase == UpdatePhase.available && !(prev?.shouldPrompt ?? false);
      if (newlyFound) WidgetsBinding.instance.addPostFrameCallback((_) => _prompt());
    });
    return widget.child;
  }
}

Future<void> showUpdateDialog(BuildContext context) =>
    showDialog<void>(context: context, barrierDismissible: false, builder: (_) => const UpdateDialog());

class UpdateDialog extends ConsumerStatefulWidget {
  const UpdateDialog({super.key});

  @override
  ConsumerState<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends ConsumerState<UpdateDialog> {
  bool _needsPermission = false;

  Future<void> _update() async {
    final ok = await ref.read(updateControllerProvider.notifier).downloadAndInstall();
    if (mounted) setState(() => _needsPermission = !ok);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final s = ref.watch(updateControllerProvider);
    final r = s.release;
    final ctrl = ref.read(updateControllerProvider.notifier);
    // Saat penginstal sistem terbuka, tombol tetap aktif: pengguna bisa menutup layar sistem lalu mencoba lagi.
    final busy = s.phase == UpdatePhase.downloading;
    final installing = s.phase == UpdatePhase.installing;
    final canLater = !s.mandatory && !busy;

    return PopScope(
      canPop: canLater,
      child: AlertDialog(
        key: const Key('update-dialog'),
        titlePadding: EdgeInsets.zero,
        contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
        title: Container(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
          decoration: BoxDecoration(
            color: t.navBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: t.navActiveBg, borderRadius: BorderRadius.circular(12)),
                child: Image.asset('assets/logo-mark.png'),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.mandatory ? 'Pembaruan wajib' : 'Versi baru tersedia',
                      style: AppFonts.sans(size: 18, weight: FontWeight.w600, color: Palette.white),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${s.current?.name ?? '?'}  →  ${r?.versionName ?? '?'}',
                      key: const Key('update-versions'),
                      style: AppFonts.mono(size: 13, color: t.navText),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440, minWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                [
                  if (r?.sizeBytes != null && r!.sizeBytes > 0) 'Ukuran ${formatBytes(r.sizeBytes)}',
                  if (r?.createdAt != null) 'dirilis ${formatDate(r!.createdAt!)}',
                ].join(' · '),
                style: AppFonts.sans(size: 12, color: t.textMuted),
              ),
              if (r != null && r.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Yang baru',
                  style: AppFonts.sans(size: 13, weight: FontWeight.w600, color: t.text),
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: SingleChildScrollView(
                    child: Text(r.notes, style: AppFonts.sans(size: 13, color: t.text, height: 1.45)),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (busy || installing) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    key: const Key('update-progress'),
                    value: installing ? 1 : s.progress,
                    minHeight: 8,
                    backgroundColor: t.surfaceMuted,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  installing
                      ? 'Unduhan selesai. Ketuk "Perbarui" di layar penginstal Android.'
                      : 'Mengunduh… ${(s.progress * 100).round()}%',
                  style: AppFonts.sans(size: 12, color: t.textMuted),
                ),
              ] else if (_needsPermission) ...[
                _Note(
                  icon: Icons.shield_outlined,
                  text: 'Izinkan aplikasi OCN memasang pembaruan: buka pengaturan, aktifkan "Izinkan dari sumber ini", lalu kembali dan ketuk Perbarui.',
                ),
              ] else if (s.phase == UpdatePhase.error && s.error != null) ...[
                _Note(icon: Icons.error_outline, text: s.error!, error: true),
              ] else
                Text(
                  'Data tidak hilang: pembaruan hanya mengganti aplikasi. Sesi login tetap tersimpan.',
                  style: AppFonts.sans(size: 12, color: t.textMuted),
                ),
            ],
          ),
        ),
        actions: [
          if (canLater)
            TextButton(
              key: const Key('update-later'),
              onPressed: () {
                ctrl.dismiss();
                Navigator.pop(context);
              },
              child: const Text('Nanti'),
            ),
          if (s.phase == UpdatePhase.downloading)
            TextButton(onPressed: ctrl.cancelDownload, child: const Text('Batal')),
          if (_needsPermission && !busy)
            OutlinedButton.icon(
              key: const Key('update-permission'),
              onPressed: () => ref.read(platformBridgeProvider).openInstallSettings(),
              icon: const Icon(Icons.settings_outlined, size: 18),
              label: const Text('Buka pengaturan'),
            ),
          FilledButton.icon(
            key: const Key('update-now'),
            onPressed: busy ? null : _update,
            icon: const Icon(Icons.system_update_alt, size: 18),
            label: Text(
              installing
                  ? 'Pasang lagi'
                  : s.phase == UpdatePhase.error || _needsPermission
                  ? 'Coba lagi'
                  : 'Perbarui sekarang',
            ),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, this.error = false});

  final IconData icon;
  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fg = error ? Palette.red700 : Palette.amber800;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: error ? Palette.red100 : Palette.amber100,
        borderRadius: BorderRadius.circular(t.radiusControl),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: AppFonts.sans(size: 13, color: fg)),
          ),
        ],
      ),
    );
  }
}
