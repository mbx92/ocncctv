import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_update.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../auth/auth.dart';
import 'update_prompt.dart';

/// Panel profil yang muncul dari avatar di nav rail (kiri bawah).
Future<void> showProfilePanel(BuildContext context) => showGeneralDialog<void>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Tutup profil',
  barrierColor: const Color(0x52000000),
  transitionDuration: const Duration(milliseconds: 180),
  pageBuilder: (context, _, _) => const _ProfileAnchor(),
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
          left: 96,
          bottom: 16 + bottom,
          width: 360,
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
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(color: Color(0x33000000), blurRadius: 32, offset: Offset(0, 12)),
          BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 1)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Kartu identitas
            Container(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [t.navBg, t.navActiveBg],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(colors: [Accent.c400, Accent.c700]),
                          border: Border.all(color: Palette.white.withValues(alpha: 0.25), width: 2),
                        ),
                        child: Text(
                          user?.initial ?? '?',
                          style: AppFonts.sans(size: 22, weight: FontWeight.w700, color: Palette.white),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user?.username ?? '-',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.sans(size: 18, weight: FontWeight.w600, color: Palette.white),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Palette.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                user?.roleLabel ?? '',
                                style: AppFonts.sans(size: 12, weight: FontWeight.w600, color: t.navActiveText),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(color: Color(0xFF34D399), shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Terhubung ke $server',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.sans(size: 12, color: t.navText),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const _Section(title: 'Tampilan', child: ThemePicker()),
            const Divider(),
            const _Section(title: 'Aplikasi', child: _AppVersionRow()),
            const Divider(),
            _MenuRow(
              key: const Key('profile-settings'),
              icon: Icons.settings_outlined,
              label: 'Pengaturan',
              onTap: () {
                Navigator.pop(context);
                context.go('/settings');
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: OutlinedButton.icon(
                key: const Key('menu-logout'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Palette.red700,
                  side: const BorderSide(color: Palette.red300),
                  minimumSize: const Size.fromHeight(44),
                ),
                onPressed: () async {
                  Navigator.pop(context);
                  await ref.read(authControllerProvider.notifier).logout();
                },
                icon: const Icon(Icons.logout, size: 18),
                label: const Text('Keluar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t.label(title),
            style: AppFonts.sans(
              size: 11,
              weight: FontWeight.w600,
              color: t.textMuted,
              letterSpacing: t.uppercaseLabels ? 0.8 : 0,
            ),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class ThemePicker extends ConsumerWidget {
  const ThemePicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(themeProvider);
    return Row(
      children: [
        for (final (i, theme) in [OcnTokens.workshop, OcnTokens.professional].indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: _ThemeTile(
              theme: theme,
              selected: current.name == theme.name,
              onTap: () => ref.read(themeProvider.notifier).set(theme),
            ),
          ),
        ],
      ],
    );
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile({required this.theme, required this.selected, required this.onTap});

  final OcnTokens theme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return InkWell(
      key: Key('theme-${theme.name}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? t.primary : t.border, width: selected ? 2 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Miniatur: rail gelap + panel + tombol warna primer.
            ClipRRect(
              borderRadius: BorderRadius.circular(theme.radiusControl),
              child: SizedBox(
                height: 44,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(width: 14, color: theme.navBg),
                    Expanded(
                      child: Container(
                        color: theme.bg,
                        padding: const EdgeInsets.all(6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(height: 6, width: 40, color: theme.border),
                            const Spacer(),
                            Container(
                              height: 10,
                              width: 28,
                              decoration: BoxDecoration(
                                color: theme.primary,
                                borderRadius: BorderRadius.circular(theme.radiusControl / 2),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    theme.name,
                    style: AppFonts.sans(size: 13, weight: selected ? FontWeight.w600 : FontWeight.w400, color: t.text),
                  ),
                ),
                if (selected) Icon(Icons.check_circle, size: 16, color: t.primary),
              ],
            ),
          ],
        ),
      ),
    );
  }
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
      UpdatePhase.checking => ('Memeriksa…', t.textMuted),
      UpdatePhase.upToDate => ('Sudah versi terbaru', Palette.green700),
      UpdatePhase.error => (s.error ?? 'Gagal memeriksa', Palette.red700),
      _ => ('Belum diperiksa', t.textMuted),
    };

    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: t.navBg, borderRadius: BorderRadius.circular(10)),
          child: Image.asset('assets/logo-mark.png'),
        ),
        const SizedBox(width: 12),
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

class _MenuRow extends StatelessWidget {
  const _MenuRow({super.key, required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 20, color: t.textMuted),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label, style: AppFonts.sans(size: 14, color: t.text)),
            ),
            Icon(Icons.chevron_right, size: 20, color: t.textMuted),
          ],
        ),
      ),
    );
  }
}
