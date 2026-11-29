import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../auth/auth.dart';

class NavDestination {
  const NavDestination(this.path, this.label, this.icon);

  final String path;
  final String label;
  final IconData icon;
}

/// Tujuan rail (U0): 7 untuk admin/staff, 3 untuk teknisi.
List<NavDestination> destinationsFor(AppUser? user) {
  if (user?.isTechnician ?? false) {
    return const [
      NavDestination('/', 'Beranda', Icons.home_outlined),
      NavDestination('/projects', 'Proyek saya', Icons.folder_outlined),
      NavDestination('/wages', 'Upah', Icons.payments_outlined),
    ];
  }
  return const [
    NavDestination('/', 'Beranda', Icons.home_outlined),
    NavDestination('/calendar', 'Kalender', Icons.calendar_today_outlined),
    NavDestination('/rab', 'RAB', Icons.assignment_outlined),
    NavDestination('/projects', 'Proyek', Icons.folder_outlined),
    NavDestination('/sales', 'Penjualan', Icons.shopping_cart_outlined),
    NavDestination('/stock', 'Stok', Icons.inventory_2_outlined),
    NavDestination('/finance', 'Keuangan', Icons.bar_chart),
  ];
}

const settingsDestination = NavDestination('/settings', 'Pengaturan', Icons.settings_outlined);

/// Lokasi aktif → path tujuan rail (mis. "/rab/12" → "/rab").
String activeDestination(String location, List<NavDestination> dests) {
  if (location == settingsDestination.path || location.startsWith('${settingsDestination.path}/')) {
    return settingsDestination.path;
  }
  for (final d in dests) {
    if (d.path != '/' && (location == d.path || location.startsWith('${d.path}/'))) return d.path;
  }
  return '/';
}

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _NavRail(location: location),
          Expanded(child: SafeArea(left: false, child: child)),
        ],
      ),
    );
  }
}

class _NavRail extends ConsumerWidget {
  const _NavRail({required this.location});

  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final user = ref.watch(authControllerProvider).value;
    final dests = destinationsFor(user);
    final active = activeDestination(location, dests);

    return Container(
      width: 88,
      color: t.navBg,
      child: SafeArea(
        right: false,
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    const SizedBox(height: 24),
                    Image.asset('assets/logo-mark.png', width: 32, height: 32),
                    const SizedBox(height: 24),
                    for (final d in dests) _RailItem(dest: d, active: d.path == active),
                    const Spacer(),
                    if (!(user?.isTechnician ?? false))
                      _RailItem(dest: settingsDestination, active: active == settingsDestination.path),
                    const SizedBox(height: 16),
                    _Avatar(user: user),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({required this.dest, required this.active});

  final NavDestination dest;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = active ? t.navActiveText : t.navText;
    return Semantics(
      selected: active,
      button: true,
      label: dest.label,
      excludeSemantics: true,
      child: InkWell(
        key: Key('nav-${dest.path}'),
        onTap: () => context.go(dest.path),
        child: SizedBox(
          width: 88,
          height: 70,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 56,
                height: 32,
                decoration: BoxDecoration(
                  color: active ? t.navActiveBg : null,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(dest.icon, size: 20, color: color),
              ),
              const SizedBox(height: 4),
              Text(
                dest.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.sans(size: 12, weight: active ? FontWeight.w600 : FontWeight.w400, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Avatar extends ConsumerWidget {
  const _Avatar({required this.user});

  final AppUser? user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final tokens = ref.watch(themeProvider);
    return PopupMenuButton<String>(
      tooltip: 'Akun',
      position: PopupMenuPosition.over,
      offset: const Offset(72, -120),
      onSelected: (v) async {
        switch (v) {
          case 'theme':
            await ref
                .read(themeProvider.notifier)
                .set(tokens.name == OcnTokens.workshop.name ? OcnTokens.professional : OcnTokens.workshop);
          case 'logout':
            await ref.read(authControllerProvider.notifier).logout();
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: Text(
            '${user?.username ?? '-'} · ${user?.roleLabel ?? ''}',
            style: AppFonts.sans(size: 13, weight: FontWeight.w600, color: t.text),
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'theme',
          child: Text('Tema: ${tokens.name} → ${tokens.name == OcnTokens.workshop.name ? 'Professional' : 'Workshop'}'),
        ),
        const PopupMenuItem(value: 'logout', key: Key('menu-logout'), child: Text('Keluar')),
      ],
      child: CircleAvatar(
        key: const Key('nav-avatar'),
        radius: 20,
        backgroundColor: Accent.c800,
        child: Text(
          user?.initial ?? '?',
          style: AppFonts.sans(size: 14, weight: FontWeight.w600, color: Palette.white),
        ),
      ),
    );
  }
}
