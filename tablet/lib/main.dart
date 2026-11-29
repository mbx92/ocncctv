import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'core/config.dart';
import 'core/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final dir = await getApplicationSupportDirectory();
  final settings = await LocalSettings.load(dir);
  final cookies = PersistCookieJar(storage: FileStorage('${dir.path}/cookies/'));

  runApp(
    ProviderScope(
      // Jangan ulangi otomatis permintaan yang gagal — galat ditampilkan dengan tombol "Coba lagi".
      retry: (_, _) => null,
      overrides: [localSettingsProvider.overrideWithValue(settings), cookieJarProvider.overrideWithValue(cookies)],
      child: const OcnApp(),
    ),
  );
}
