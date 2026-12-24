import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/app_update.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../auth/auth.dart';
import 'update_prompt.dart';

/// Panel profil yang muncul dari avatar di nav rail (kiri bawah).
Future<void> showProfilePanel(BuildContext context) =>
    showRailPanel(context, barrierLabel: 'Tutup profil', child: const _ProfileAnchor());

/// Dialog yang muncul dari rel menu, dipakai panel profil dan panel "Lainnya".
Future<void> showRailPanel(BuildContext context, {required String barrierLabel, required Widget child}) =>
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: barrierLabel,
      barrierColor: const Color(0x99000000),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (_, _, _) => child,
      transitionBuilder: (context, anim, _, child) {
        final curve = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curve,
          child: SlideTransition(
            position: Tween(begin: const Offset(-0.04, 0.02), end: Offset.zero).animate(curve),
            child: child,
          ),
        );
      },
    );

class _ProfileAnchor extends StatelessWidget {
  const _ProfileAnchor();

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Stack(
      children: [
        Positioned(
          left: 112,
          bottom: 16 + bottom,
          width: 400,
          child: const Material(type: MaterialType.transparency, child: ProfilePanel()),
        ),
      ],
    );
  }
}

class ProfilePanel extends ConsumerWidget {
  const ProfilePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final user = ref.watch(authControllerProvider).value;
    final server = Uri.tryParse(ref.watch(serverUrlProvider))?.host ?? ref.watch(serverUrlProvider);
    final maxH = MediaQuery.sizeOf(context).height - 40;

    return Container(
      key: const Key('profile-panel'),
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(color: Color(0x33000000), blurRadius: 32, offset: Offset(0, 12)),
          BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 1)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              user?.username ?? '-',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.sans(size: 20, weight: FontWeight.w600, color: t.text),
            ),
            const SizedBox(height: 2),
            Text(
              '${user?.roleLabel ?? ''}, terhubung ke $server',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.sans(color: t.textMuted),
            ),
            const SizedBox(height: 20),
            const ThemePicker(),
            const SizedBox(height: 20),
            const _AppVersionRow(),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton.icon(
                  key: const Key('profile-settings'),
                  onPressed: () {
                    Navigator.pop(context);
                    context.go('/settings');
                  },
                  icon: const Icon(HeroiconsOutline.cog6Tooth),
                  label: const Text('Pengaturan'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  key: const Key('menu-logout'),
                  onPressed: () async {
                    Navigator.pop(context);
                    await ref.read(authControllerProvider.notifier).logout();
                  },
                  icon: const Icon(HeroiconsOutline.arrowRightStartOnRectangle),
                  label: const Text('Keluar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Terang, gelap, atau ikut perangkat.
class ThemePicker extends ConsumerWidget {
  const ThemePicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SegmentedTabs<AppearanceMode>(
    values: AppearanceMode.values,
    value: ref.watch(appearanceProvider),
    label: (m) => m.label,
    keyPrefix: 'theme',
    onChanged: ref.read(appearanceProvider.notifier).set,
  );
}

class _AppVersionRow extends ConsumerWidget {
  const _AppVersionRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final version = ref.watch(appVersionProvider).value;
    final s = ref.watch(updateControllerProvider);
    final ctrl = ref.read(updateControllerProvider.notifier);
    final checking = s.phase == UpdatePhase.checking;

    final (String status, Color color) = switch (s.phase) {
      _ when s.hasUpdate => ('Versi ${s.release!.versionName} tersedia', Palette.amber800),
      UpdatePhase.checking => ('Memeriksa', t.textMuted),
      UpdatePhase.upToDate => ('Sudah versi terbaru', Palette.green700),
      UpdatePhase.error => (s.error ?? 'Gagal memeriksa', Palette.red700),
      _ => ('Belum diperiksa', t.textMuted),
    };

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'OCN Tablet ${version?.name ?? ''}',
                key: const Key('profile-version'),
                style: AppFonts.sans(size: 14, weight: FontWeight.w600, color: t.text),
              ),
              const SizedBox(height: 2),
              Text(
                status,
                key: const Key('profile-update-status'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.sans(size: 12, color: color),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (s.hasUpdate)
          FilledButton(
            key: const Key('profile-update'),
            onPressed: () {
              final nav = Navigator.of(context);
              nav.pop();
              showUpdateDialog(nav.context);
            },
            child: const Text('Perbarui'),
          )
        else
          OutlinedButton(
            key: const Key('profile-check-update'),
            onPressed: checking ? null : () => ctrl.check(manual: true),
            child: checking
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Periksa'),
          ),
      ],
    );
  }
}
