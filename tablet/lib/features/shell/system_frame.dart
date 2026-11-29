import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';

/// Pita status bar penuh selebar layar, warna gelap nav + ikon terang.
///
/// Android 15 menggambar aplikasi di belakang status bar (edge-to-edge). Daripada tiap layar
/// mengurus `SafeArea` sendiri (dan ikon jam/baterai menumpuk di atas header putih), seluruh
/// aplikasi — termasuk dialog dan sheet — dimulai tepat di bawah pita ini.
class SystemFrame extends ConsumerWidget {
  const SystemFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarColor: t.navBg,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarContrastEnforced: false,
      ),
      child: ColoredBox(
        color: t.navBg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(key: const Key('status-bar-strip'), height: top),
            Expanded(
              child: MediaQuery.removePadding(context: context, removeTop: true, child: child),
            ),
          ],
        ),
      ),
    );
  }
}
