import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import 'core/providers.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/tokens.dart';
import 'features/access/access_screen.dart';
import 'features/access/access_tab.dart' show AccessAction;
import 'features/auth/auth.dart';
import 'features/auth/login_screen.dart';
import 'features/calendar/calendar_screen.dart';
import 'features/catalog/catalog_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/finance/finance_screen.dart';
import 'features/packages/package_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/stock/stock_screen.dart';
import 'features/server/server_screen.dart';
import 'features/subscriptions/subscription_detail_screen.dart';
import 'features/subscriptions/subscription_list_screen.dart';
import 'features/system/system_detail_screen.dart';
import 'features/system/system_list_screen.dart';
import 'features/system/system_quote_screen.dart';
import 'features/system/system_templates_screen.dart';
import 'features/technician/technician_screens.dart';
import 'features/projects/projects_screen.dart';
import 'features/rab/rab_editor_screen.dart';
import 'features/sales/invoice_screen.dart';
import 'features/sales/sales_screen.dart';
import 'features/rab/rab_list_screen.dart';
import 'features/rab/rab_present_screen.dart';
import 'features/shell/app_shell.dart';
import 'features/shell/system_frame.dart';
import 'features/shell/update_prompt.dart';
import 'widgets/common.dart';
import 'widgets/toast.dart';

/// Path yang boleh dibuka teknisi (server juga membatasi API-nya).
const technicianPaths = {'/', '/projects', '/wages', '/settings'};

/// Navigator akar — dipakai dialog global (pembaruan aplikasi).
final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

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
    navigatorKey: rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: listenable,
    errorBuilder: (context, _) => Scaffold(
      body: Center(
        child: EmptyState(
          icon: HeroiconsOutline.magnifyingGlass,
          title: 'Halaman tidak ditemukan',
          text: 'Alamat ini tidak ada di aplikasi.',
          action: FilledButton(onPressed: () => context.go('/'), child: const Text('Ke Beranda')),
        ),
      ),
    ),
    redirect: (context, state) => authRedirect(ref.read(authControllerProvider), state.matchedLocation),
    routes: [
      GoRoute(path: '/splash', pageBuilder: (_, _) => page(const _Splash())),
      GoRoute(path: '/login', pageBuilder: (_, _) => page(const LoginScreen())),
      // T2 tampil penuh tanpa nav rail (untuk pelanggan).
      GoRoute(
        path: '/rab/:id/present',
        pageBuilder: (_, s) => MaterialPage(child: _withId(s, (id) => RabPresentScreen(id: id))),
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(
            path: '/',
            pageBuilder: (_, _) => page(
              Consumer(
                builder: (context, ref, _) => (ref.watch(authControllerProvider).value?.isTechnician ?? false)
                    ? const TechnicianHomeScreen()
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
            path: '/packages',
            pageBuilder: (_, _) => page(const PackagesScreen(key: ValueKey('packages'))),
          ),
          GoRoute(
            path: '/packages/:id',
            pageBuilder: (_, s) =>
                page(_withId(s, (id) => PackagesScreen(key: const ValueKey('packages'), selectedId: id))),
          ),
          GoRoute(path: '/calendar', pageBuilder: (_, _) => page(const CalendarScreen())),
          GoRoute(path: '/projects', pageBuilder: (_, _) => page(const _ProjectsOrTechnician())),
          GoRoute(
            path: '/projects/:id',
            pageBuilder: (_, s) => page(
              _withId(
                s,
                (id) => _ProjectsOrTechnician(
                  selectedId: id,
                  tab: s.uri.queryParameters['tab'],
                  action: s.uri.queryParameters['aksi'],
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/sales/:id/invoice',
            pageBuilder: (_, s) => page(_withId(s, (id) => InvoiceScreen(id: id))),
          ),
          GoRoute(
            path: '/sales',
            pageBuilder: (_, _) => page(const SalesScreen(key: ValueKey('sales'))),
          ),
          GoRoute(
            path: '/sales/:id',
            pageBuilder: (_, s) => page(_withId(s, (id) => SalesScreen(key: const ValueKey('sales'), selectedId: id))),
          ),
          GoRoute(path: '/access', pageBuilder: (_, _) => page(const AccessScreen())),
          GoRoute(path: '/system-projects', pageBuilder: (_, _) => page(const SystemListScreen())),
          GoRoute(path: '/system-projects/templates', pageBuilder: (_, _) => page(const SystemTemplatesScreen())),
          GoRoute(
            path: '/system-projects/quotes/:id',
            onExit: (context, _) => confirmLeaveQuote(context, ref),
            pageBuilder: (_, s) => page(_withId(s, (id) => SystemQuoteScreen(key: ValueKey('quote-$id'), id: id))),
          ),
          GoRoute(
            path: '/system-projects/:id',
            pageBuilder: (_, s) => page(
              _withId(
                s,
                (id) =>
                    SystemDetailScreen(key: ValueKey('system-$id'), id: id, initialTab: s.uri.queryParameters['tab']),
              ),
            ),
          ),
          GoRoute(
            path: '/subscriptions',
            pageBuilder: (_, s) {
              final tab = s.uri.queryParameters['tab'];
              return page(SubscriptionListScreen(key: ValueKey('subs-$tab'), initialTab: tab));
            },
          ),
          GoRoute(
            path: '/subscriptions/:id',
            pageBuilder: (_, s) => page(
              _withId(
                s,
                (id) => SubscriptionDetailScreen(
                  key: ValueKey('sub-$id'),
                  id: id,
                  initialTab: s.uri.queryParameters['tab'],
                ),
              ),
            ),
          ),
          GoRoute(path: '/server', pageBuilder: (_, _) => page(const ServerScreen())),
          GoRoute(path: '/stock', pageBuilder: (_, _) => page(const StockScreen())),
          GoRoute(path: '/catalog', pageBuilder: (_, _) => page(const CatalogScreen())),
          GoRoute(path: '/finance', pageBuilder: (_, _) => page(const FinanceScreen())),
          GoRoute(path: '/settings', pageBuilder: (_, _) => page(const SettingsScreen())),
          GoRoute(path: '/wages', pageBuilder: (_, _) => page(const TechnicianWagesScreen())),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

/// Admin/staf: K5–K7. Teknisi: "Proyek saya" (R2).
class _ProjectsOrTechnician extends ConsumerWidget {
  const _ProjectsOrTechnician({this.selectedId, this.tab, this.action});

  final int? selectedId;
  final String? tab;
  final String? action;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tech = ref.watch(authControllerProvider).value?.isTechnician ?? false;
    if (tech) return TechnicianProjectsScreen(key: const ValueKey('tech-projects'), selectedId: selectedId);
    return ProjectsScreen(
      key: const ValueKey('projects'),
      selectedId: selectedId,
      initialTab: tab,
      action: AccessAction.values.asNameMap()[action],
    );
  }
}

Widget _withId(GoRouterState s, Widget Function(int id) build) {
  final id = int.tryParse(s.pathParameters['id'] ?? '');
  return id == null ? const NotFoundView() : build(id);
}

class OcnApp extends ConsumerWidget {
  const OcnApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = OcnTokens.of(ref.watch(appearanceProvider), MediaQuery.platformBrightnessOf(context));
    return MaterialApp.router(
      title: 'OCN',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(tokens),
      themeAnimationDuration: Duration.zero,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => SystemFrame(
        child: ToastHost(
          child: UpdateWatcher(navigatorKey: rootNavigatorKey, child: child ?? const SizedBox.shrink()),
        ),
      ),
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
