import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/app_update.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../auth/auth.dart';
import 'more_panel.dart';
import 'profile_panel.dart';

class NavDestination {
  const NavDestination(this.path, this.label, this.icon);

  final String path;
  final String label;
  final IconData icon;
}

/// Kelompok menu di panel "Lainnya".
class NavGroup {
  const NavGroup(this.label, this.items);

  final String label;
  final List<NavDestination> items;
}

/// Isi rel menu: tombol yang selalu tampil dan kelompok di panel "Lainnya".
class NavMenu {
  const NavMenu({required this.rail, this.more = const []});

  final List<NavDestination> rail;
  final List<NavGroup> more;

  List<NavDestination> get all => [...rail, for (final g in more) ...g.items];
}

const settingsDestination = NavDestination('/settings', 'Pengaturan', HeroiconsOutline.cog6Tooth);

/// Admin dan staf: 7 menu harian + "Lainnya". Teknisi: 3 menu + Pengaturan, semuanya di rel.
NavMenu navMenuFor(AppUser? user) {
  if (user?.isTechnician ?? false) {
    return const NavMenu(
      rail: [
        NavDestination('/', 'Beranda', HeroiconsOutline.squares2x2),
        NavDestination('/projects', 'Proyek saya', HeroiconsOutline.folder),
        NavDestination('/wages', 'Upah', HeroiconsOutline.banknotes),
        settingsDestination,
      ],
    );
  }
  return const NavMenu(
    rail: [
      NavDestination('/', 'Beranda', HeroiconsOutline.squares2x2),
      NavDestination('/calendar', 'Kalender', HeroiconsOutline.calendar),
      NavDestination('/rab', 'RAB', HeroiconsOutline.clipboardDocumentList),
      NavDestination('/projects', 'Proyek', HeroiconsOutline.folder),
      NavDestination('/sales', 'Penjualan', HeroiconsOutline.shoppingCart),
      NavDestination('/stock', 'Stok', HeroiconsOutline.cube),
      NavDestination('/finance', 'Keuangan', HeroiconsOutline.chartBar),
    ],
    more: [
      NavGroup('Penawaran', [
        NavDestination('/packages', 'Paket', HeroiconsOutline.archiveBox),
        NavDestination('/catalog', 'Katalog', HeroiconsOutline.listBullet),
      ]),
      NavGroup('Teknis', [
        NavDestination('/access', 'Akses', HeroiconsOutline.key),
        NavDestination('/system-projects', 'Sistem', HeroiconsOutline.codeBracketSquare),
        NavDestination('/server', 'Server', HeroiconsOutline.server),
      ]),
      NavGroup('Aplikasi', [settingsDestination]),
    ],
  );
}

/// Lokasi aktif → path tujuan rail (mis. "/rab/12" → "/rab").
String activeDestination(String location, List<NavDestination> dests) {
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
    final menu = navMenuFor(user);
    final active = activeDestination(location, menu.all);
    final hasMore = menu.more.isNotEmpty;

    return Container(
      width: 96,
      color: t.navBg,
      child: SafeArea(
        right: false,
        child: LayoutBuilder(
          builder: (context, c) {
            final m = railMetrics(c.maxHeight, menu.rail.length + (hasMore ? 1 : 0));
            final column = Column(
              children: [
                SizedBox(height: m.tight ? 10 : 16),
                Image.asset('assets/logo-mark.png', width: m.tight ? 26 : 32, height: m.tight ? 26 : 32),
                SizedBox(height: m.tight ? 6 : 12),
                for (final d in menu.rail)
                  _RailItem(
                    key: Key('nav-${d.path}'),
                    label: d.label,
                    icon: d.icon,
                    active: d.path == active,
                    height: m.itemHeight,
                    onTap: () => context.go(d.path),
                  ),
                if (hasMore) _MoreItem(groups: menu.more, active: active, height: m.itemHeight),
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

/// Ukuran rel agar semua menu muat setinggi layar: tinggi item 44 sampai 72 px,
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
  final item = h.clamp(44.0, 72.0);
  final chrome = tight ? tightChrome : roomyChrome;
  return (itemHeight: item, tight: tight, fits: chrome + item * count <= height + 0.5);
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    super.key,
    required this.label,
    required this.icon,
    required this.active,
    required this.height,
    required this.onTap,
    this.semanticLabel,
  });

  final String label;
  final IconData icon;
  final bool active;
  final double height;
  final VoidCallback onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = active ? t.navActiveText : t.navText;
    final roomy = height >= 60;
    return Semantics(
      selected: active,
      button: true,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      child: SizedBox(
        width: 96,
        height: height,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 8, vertical: roomy ? 3 : 1),
          child: Material(
            color: active ? t.navActiveBg : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onTap,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: roomy ? 24 : 21, color: color),
                  SizedBox(height: roomy ? 4 : 1),
                  Text(
                    label,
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

/// Tombol "Lainnya". Bila halaman aktif ada di panelnya, tombol menyala dan memakai nama halaman itu.
class _MoreItem extends StatelessWidget {
  const _MoreItem({required this.groups, required this.active, required this.height});

  final List<NavGroup> groups;
  final String active;
  final double height;

  @override
  Widget build(BuildContext context) {
    final current = [for (final g in groups) ...g.items].where((d) => d.path == active).firstOrNull;
    return _RailItem(
      key: const Key('nav-more'),
      label: current?.label ?? 'Lainnya',
      semanticLabel: current == null ? 'Menu lainnya' : 'Menu lainnya, ${current.label}',
      icon: HeroiconsOutline.ellipsisHorizontalCircle,
      active: current != null,
      height: height,
      onTap: () {
        final box = context.findRenderObject()! as RenderBox;
        showMorePanel(context, groups: groups, active: active, anchor: box.localToGlobal(Offset.zero) & box.size);
      },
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
