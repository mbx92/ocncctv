import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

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

/// Tujuan rel menu: 12 untuk admin dan staf, 3 untuk teknisi.
List<NavDestination> destinationsFor(AppUser? user) {
  if (user?.isTechnician ?? false) {
    return const [
      NavDestination('/', 'Beranda', HeroiconsOutline.squares2x2),
      NavDestination('/projects', 'Proyek saya', HeroiconsOutline.folder),
      NavDestination('/wages', 'Upah', HeroiconsOutline.banknotes),
    ];
  }
  return const [
    NavDestination('/', 'Beranda', HeroiconsOutline.squares2x2),
    NavDestination('/calendar', 'Kalender', HeroiconsOutline.calendar),
    NavDestination('/rab', 'RAB', HeroiconsOutline.clipboardDocumentList),
    NavDestination('/packages', 'Paket', HeroiconsOutline.archiveBox),
    NavDestination('/projects', 'Proyek', HeroiconsOutline.folder),
    NavDestination('/access', 'Akses', HeroiconsOutline.key),
    NavDestination('/system-projects', 'Sistem', HeroiconsOutline.codeBracketSquare),
    NavDestination('/sales', 'Penjualan', HeroiconsOutline.shoppingCart),
    NavDestination('/stock', 'Stok', HeroiconsOutline.cube),
    NavDestination('/catalog', 'Katalog', HeroiconsOutline.listBullet),
    NavDestination('/finance', 'Keuangan', HeroiconsOutline.chartBar),
    NavDestination('/server', 'Server', HeroiconsOutline.server),
  ];
}

const settingsDestination = NavDestination('/settings', 'Pengaturan', HeroiconsOutline.cog6Tooth);

/// Lokasi aktif → path tujuan rail (mis. "/rab/12" → "/rab").
String activeDestination(String location, List<NavDestination> dests) {
  if (location == settingsDestination.path || location.startsWith('${settingsDestination.path}/')) {
    return settingsDestination.path;
  }
  // Langganan dibuka dari Sistem.
  if (location.startsWith('/subscriptions')) return '/system-projects';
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
      width: 96,
      color: t.navBg,
      child: SafeArea(
        right: false,
        child: LayoutBuilder(
          builder: (context, c) {
            final m = railMetrics(c.maxHeight, dests.length + 1);
            final column = Column(
              children: [
                SizedBox(height: m.tight ? 10 : 16),
                Image.asset('assets/logo-mark.png', width: m.tight ? 26 : 32, height: m.tight ? 26 : 32),
                SizedBox(height: m.tight ? 6 : 12),
                for (final d in [...dests, settingsDestination])
                  _RailItem(dest: d, active: d.path == active, height: m.itemHeight),
                if (m.fits) const Spacer() else const SizedBox(height: 8),
                _Avatar(user: user, size: m.tight ? 40 : 44),
                SizedBox(height: m.tight ? 8 : 16),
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

/// Ukuran rel agar semua menu muat setinggi layar: tinggi item 44 sampai 60 px,
/// logo dan avatar dirapatkan bila ruang sempit.
({double itemHeight, bool tight, bool fits}) railMetrics(double height, int count) {
  const roomyChrome = 16 + 32 + 12 + 44 + 16; // logo + avatar
  const tightChrome = 10 + 26 + 6 + 40 + 8;
  var tight = false;
  var h = (height - roomyChrome) / count;
  if (h < 52) {
    tight = true;
    h = (height - tightChrome) / count;
  }
  final item = h.clamp(44.0, count > 6 ? 56.0 : 64.0);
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
    return Semantics(
      selected: active,
      button: true,
      label: dest.label,
      excludeSemantics: true,
      child: SizedBox(
        width: 96,
        height: height,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 8, vertical: height > 60 ? 2 : 1),
          child: Material(
            color: active ? t.navActiveBg : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              key: Key('nav-${dest.path}'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => context.go(dest.path),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(dest.icon, size: 21, color: color),
                  const SizedBox(height: 1),
                  Text(
                    dest.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.sans(size: 12, weight: FontWeight.w500, color: color, height: 1.3),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Avatar extends ConsumerWidget {
  const _Avatar({required this.user, required this.size});

  final AppUser? user;
  final double size;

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
            SizedBox.square(
              dimension: size,
              child: Center(
                child: Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: t.navText, width: 1.2),
                  ),
                  child: Text(
                    user?.initials ?? '?',
                    style: AppFonts.sans(size: 12, weight: FontWeight.w600, color: Palette.white),
                  ),
                ),
              ),
            ),
            if (hasUpdate)
              Positioned(
                right: 3,
                top: 3,
                child: Container(
                  key: const Key('nav-update-dot'),
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: Palette.amber400,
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
