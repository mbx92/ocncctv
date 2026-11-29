import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/auth.dart';
import 'api/api_client.dart';
import 'config.dart';
import 'theme/tokens.dart';

/// Di-override di `main()` dengan versi yang tersimpan ke disk.
final localSettingsProvider = Provider<LocalSettings>((ref) => LocalSettings.memory());

/// Di-override di `main()` dengan `PersistCookieJar` agar sesi bertahan setelah aplikasi ditutup.
final cookieJarProvider = Provider<CookieJar>((ref) => CookieJar());

class ServerUrlNotifier extends Notifier<String> {
  @override
  String build() => ref.read(localSettingsProvider).serverUrl;

  Future<void> set(String input) async {
    final url = normalizeServerUrl(input);
    if (url == state) return;
    await ref.read(localSettingsProvider).setServerUrl(url);
    await ref.read(cookieJarProvider).deleteAll();
    state = url;
  }
}

final serverUrlProvider = NotifierProvider<ServerUrlNotifier, String>(ServerUrlNotifier.new);

class ThemeNotifier extends Notifier<OcnTokens> {
  @override
  OcnTokens build() => ref.read(localSettingsProvider).themeName == OcnTokens.professional.name
      ? OcnTokens.professional
      : OcnTokens.workshop;

  Future<void> set(OcnTokens tokens) async {
    await ref.read(localSettingsProvider).setThemeName(tokens.name);
    state = tokens;
  }
}

final themeProvider = NotifierProvider<ThemeNotifier, OcnTokens>(ThemeNotifier.new);

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient.create(
    baseUrl: ref.watch(serverUrlProvider),
    cookieJar: ref.watch(cookieJarProvider),
    onUnauthorized: () => ref.read(authControllerProvider.notifier).sessionExpired(),
  );
});
