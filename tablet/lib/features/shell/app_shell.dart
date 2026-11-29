import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_update.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../auth/auth.dart';
import 'profile_panel.dart';

class NavDestination {
  const NavDestination(this.path, this.label, this.icon);

  final String path;
  final String label;
  final IconData icon;
}

/// Tujuan rail (U0): 9 untuk admin/staff, 3 untuk teknisi.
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
    NavDestination('/packages', 'Paket', Icons.layers_outlined),
    NavDestination('/projects', 'Proyek', Icons.folder_outlined),
    NavDestination('/sales', 'Penjualan', Icons.shopping_cart_outlined),
    NavDestination('/stock', 'Stok', Icons.inventory_2_outlined),
    NavDestination('/catalog', 'Katalog', Icons.storefront_outlined),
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
          Expanded(child: SafeArea(left: false, top: false, child: child)),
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
          builder: (context, c) {
            final m = railMetrics(c.maxHeight, dests.length + 1);
            final column = Column(
              children: [
                SizedBox(height: m.tight ? 12 : 20),
                Image.asset('assets/logo-mark.png', width: m.tight ? 28 : 32, height: m.tight ? 28 : 32),
                SizedBox(height: m.tight ? 8 : 16),
                for (final d in dests) _RailItem(dest: d, active: d.path == active, height: m.itemHeight),
                if (m.fits) const Spacer() else const SizedBox(height: 8),
                _RailItem(dest: settingsDestination, active: active == settingsDestination.path, height: m.itemHeight),
                SizedBox(height: m.tight ? 8 : 12),
                _Avatar(user: user),
                SizedBox(height: m.tight ? 12 : 20),
              ],
            );
            // Normalnya semua menu muat tanpa scroll; scroll hanya cadangan untuk layar yang sangat pendek.
            return m.fits
                ? SizedBox(height: c.maxHeight, child: column)
                : SingleChildScrollView(key: const Key('nav-scroll'), child: column);
          },
        ),
      ),
    );
  }
}

/// Ukuran rail agar semua menu muat setinggi layar: tinggi item 44–64 px,
/// logo & avatar dirapatkan bila ruang sempit.
({double itemHeight, bool tight, bool fits}) railMetrics(double height, int count) {
  const roomyChrome = 20 + 32 + 16 + 12 + 44 + 20; // logo + avatar
  const tightChrome = 12 + 28 + 8 + 8 + 44 + 12;
  var tight = false;
  var h = (height - roomyChrome) / count;
  if (h < 56) {
    tight = true;
    h = (height - tightChrome) / count;
  }
  final item = h.clamp(44.0, 64.0);
  final chrome = tight ? tightChrome : roomyChrome;
  return (itemHeight: item, tight: tight, fits: chrome + item * count <= height + 0.5);
}

class _RailItem extends StatelessWidget {
  const _RailItem({required this.dest, required this.active, required this.height});

  final NavDestination dest;
  final bool active;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = active ? t.navActiveText : t.navText;
    final compact = height < 54;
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
          height: height,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 56,
                height: compact ? 26 : 32,
                decoration: BoxDecoration(
                  color: active ? t.navActiveBg : null,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(dest.icon, size: 20, color: color),
              ),
              SizedBox(height: compact ? 2 : 4),
              Text(
                dest.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.sans(
                  size: compact ? 11 : 12,
                  weight: active ? FontWeight.w600 : FontWeight.w400,
                  color: color,
                ),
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
    final hasUpdate = ref.watch(updateControllerProvider.select((s) => s.hasUpdate));
    return Semantics(
      button: true,
      label: 'Akun ${user?.username ?? ''}',
      child: InkWell(
        key: const Key('nav-avatar'),
        customBorder: const CircleBorder(),
        onTap: () => showProfilePanel(context),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(colors: [Accent.c400, Accent.c700]),
                border: Border.all(color: t.navActiveBg, width: 2),
              ),
              child: Text(
                user?.initial ?? '?',
                style: AppFonts.sans(size: 15, weight: FontWeight.w600, color: Palette.white),
              ),
            ),
            if (hasUpdate)
              Positioned(
                right: -1,
                top: -1,
                child: Container(
                  key: const Key('nav-update-dot'),
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: Palette.amber600,
                    shape: BoxShape.circle,
                    border: Border.all(color: t.navBg, width: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
