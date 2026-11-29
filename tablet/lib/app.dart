import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/providers.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/tokens.dart';
import 'features/auth/auth.dart';
import 'features/auth/login_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/projects/projects_screen.dart';
import 'features/rab/rab_editor_screen.dart';
import 'features/sales/invoice_screen.dart';
import 'features/sales/sales_screen.dart';
import 'features/rab/rab_list_screen.dart';
import 'features/rab/rab_present_screen.dart';
import 'features/shell/app_shell.dart';
import 'widgets/common.dart';

/// Path yang boleh dibuka teknisi (server juga membatasi API-nya).
const technicianPaths = {'/', '/projects', '/wages'};

/// Pengalihan berdasarkan status login. Dipisah agar mudah dites.
String? authRedirect(AsyncValue<AppUser?> auth, String location) {
  final loggingIn = location == '/login';
  if (auth.isLoading && !auth.hasValue && !auth.hasError) return location == '/splash' ? null : '/splash';
  final user = auth.value;
  if (user == null) return loggingIn ? null : '/login';
  if (loggingIn || location == '/splash') return '/';
  if (user.isTechnician && !technicianPaths.any((p) => p == location || (p != '/' && location.startsWith('$p/')))) {
    return '/';
  }
  return null;
}

class _AuthListenable extends ChangeNotifier {
  void ping() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final listenable = _AuthListenable();
  ref.listen(authControllerProvider, (_, _) => listenable.ping());
  ref.onDispose(listenable.dispose);

  Page<void> page(Widget child) => NoTransitionPage(child: child);

  final router = GoRouter(
    initialLocation: '/splash',
    refreshListenable: listenable,
    redirect: (context, state) => authRedirect(ref.read(authControllerProvider), state.matchedLocation),
    routes: [
      GoRoute(path: '/splash', pageBuilder: (_, _) => page(const _Splash())),
      GoRoute(path: '/login', pageBuilder: (_, _) => page(const LoginScreen())),
      // T2 tampil penuh tanpa nav rail (untuk pelanggan).
      GoRoute(
        path: '/rab/:id/present',
        pageBuilder: (_, s) => MaterialPage(child: _withId(s, (id) => RabPresentScreen(id: id))),
      ),
      // K10 tampil penuh tanpa nav rail.
      GoRoute(
        path: '/sales/:id/invoice',
        pageBuilder: (_, s) => MaterialPage(child: _withId(s, (id) => InvoiceScreen(id: id))),
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(
            path: '/',
            pageBuilder: (_, _) => page(
              Consumer(
                builder: (context, ref, _) => (ref.watch(authControllerProvider).value?.isTechnician ?? false)
                    ? const ComingSoonView(title: 'Beranda', designRef: 'R1 · Teknisi — beranda')
                    : const DashboardScreen(),
              ),
            ),
          ),
          GoRoute(path: '/rab', pageBuilder: (_, _) => page(const RabListScreen())),
          GoRoute(
            path: '/rab/:id',
            pageBuilder: (_, s) => page(_withId(s, (id) => RabEditorScreen(key: ValueKey('rab-editor-$id'), id: id))),
          ),
          GoRoute(
            path: '/calendar',
            pageBuilder: (_, _) => page(const ComingSoonView(title: 'Kalender', designRef: 'U3–U4')),
          ),
          GoRoute(path: '/projects', pageBuilder: (_, _) => page(const _ProjectsOrTechnician())),
          GoRoute(
            path: '/projects/:id',
            pageBuilder: (_, s) => page(_withId(s, (id) => _ProjectsOrTechnician(selectedId: id))),
          ),
          GoRoute(
            path: '/sales',
            pageBuilder: (_, _) => page(const SalesScreen(key: ValueKey('sales'))),
          ),
          GoRoute(
            path: '/sales/:id',
            pageBuilder: (_, s) => page(_withId(s, (id) => SalesScreen(key: const ValueKey('sales'), selectedId: id))),
          ),
          GoRoute(
            path: '/stock',
            pageBuilder: (_, _) => page(const ComingSoonView(title: 'Stok', designRef: 'S1–S8')),
          ),
          GoRoute(
            path: '/finance',
            pageBuilder: (_, _) => page(const ComingSoonView(title: 'Keuangan', designRef: 'F1–F4')),
          ),
          GoRoute(
            path: '/settings',
            pageBuilder: (_, _) => page(const ComingSoonView(title: 'Pengaturan', designRef: 'U5–U12')),
          ),
          GoRoute(
            path: '/wages',
            pageBuilder: (_, _) => page(const ComingSoonView(title: 'Upah', designRef: 'R3 · Teknisi — upah')),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

/// Admin/staf: K5–K7. Teknisi: "Proyek saya" (R2, belum dibuat).
class _ProjectsOrTechnician extends ConsumerWidget {
  const _ProjectsOrTechnician({this.selectedId});

  final int? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tech = ref.watch(authControllerProvider).value?.isTechnician ?? false;
    if (tech) return const ComingSoonView(title: 'Proyek saya', designRef: 'R2 · Teknisi — proyek');
    return ProjectsScreen(key: const ValueKey('projects'), selectedId: selectedId);
  }
}

Widget _withId(GoRouterState s, Widget Function(int id) build) {
  final id = int.tryParse(s.pathParameters['id'] ?? '');
  return id == null ? const ComingSoonView(title: 'RAB', designRef: 'alamat tidak valid') : build(id);
}

class OcnApp extends ConsumerWidget {
  const OcnApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'OCN',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(ref.watch(themeProvider)),
      routerConfig: ref.watch(routerProvider),
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID'), Locale('en', 'US')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.tokens.navBg,
      body: Center(child: Image.asset('assets/logo-mark.png', width: 64, height: 64)),
    );
  }
}
