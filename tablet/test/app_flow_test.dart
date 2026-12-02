import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ocn_tablet/features/auth/auth.dart';
import 'package:ocn_tablet/features/rab/rab_data.dart';

import 'helpers.dart';

void main() {
  testWidgets('login gagal menampilkan pesan server, login benar membuka dashboard', (tester) async {
    await pumpApp(tester);
    expect(find.text('Selamat datang kembali.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('login-username')), 'wayan');
    await tester.enterText(find.byKey(const Key('login-password')), 'salah');
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Username atau password salah'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('login-password')), 'benar');
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Rp 84.250.000'), findsOneWidget);
    expect(find.text('1 – 28 Nov 2026 · dibanding periode sama bulan lalu'), findsOneWidget);
    expect(find.text('1 jadwal hari ini'), findsOneWidget);
    expect(find.text('Klinik Sehat Waru'), findsOneWidget);
    expect(find.text('44,0%'), findsOneWidget);
    expect(find.text('Habis'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('login kosong ditolak tanpa memanggil server', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Isi username dan password.'), findsOneWidget);
  });

  testWidgets('daftar RAB: filter status dan pencarian', (tester) async {
    await pumpApp(
      tester,
      user: const AppUser(id: 1, username: 'wayan', role: 'admin'),
    );
    await tester.tap(find.byKey(const Key('nav-/rab')));
    await tester.pumpAndSettle();

    expect(find.text('Lobby & Parkir'), findsOneWidget);
    expect(find.byKey(const ValueKey('rab-5')), findsOneWidget);
    expect(find.text('26.420.000'), findsOneWidget);

    await tester.tap(find.widgetWithText(InkWell, 'Deal').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rab-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('rab-4')), findsOneWidget);
    expect(find.byKey(const ValueKey('rab-1')), findsNothing);

    await tester.enterText(find.byKey(const Key('rab-search')), 'ruko');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rab-4')), findsOneWidget);
    expect(find.byKey(const ValueKey('rab-2')), findsNothing);

    await tester.enterText(find.byKey(const Key('rab-search')), 'tidak ada');
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada RAB yang cocok dengan filter.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('daftar RAB: filter tanggal kosong secara bawaan dan bisa dihapus', (tester) async {
    await pumpApp(
      tester,
      user: const AppUser(id: 1, username: 'wayan', role: 'admin'),
    );
    await tester.tap(find.byKey(const Key('nav-/rab')));
    await tester.pumpAndSettle();

    expect(find.text('Dari tanggal'), findsOneWidget);
    expect(find.text('Sampai tanggal'), findsOneWidget);
    expect(find.byKey(const Key('rab-range-clear')), findsNothing);

    final container = ProviderScope.containerOf(tester.element(find.byKey(const Key('rab-range-start'))));
    container
        .read(rabRangeProvider.notifier)
        .set(DateTimeRange(start: DateTime(2026, 11, 1), end: DateTime(2026, 11, 30)));
    await tester.pumpAndSettle();
    expect(find.text('Dari tanggal'), findsNothing);

    await tester.tap(find.byKey(const Key('rab-range-clear')));
    await tester.pumpAndSettle();
    expect(container.read(rabRangeProvider), isNull);
    expect(find.text('Dari tanggal'), findsOneWidget);
    expect(find.byKey(const Key('rab-range-clear')), findsNothing);
  });

  testWidgets('teknisi hanya melihat 3 menu (+ pengaturan) dan tidak bisa membuka RAB', (tester) async {
    await pumpApp(
      tester,
      user: const AppUser(id: 2, username: 'pande', role: 'technician', technicianId: 3),
    );
    expect(find.text('Proyek saya'), findsOneWidget);
    expect(find.text('Upah'), findsOneWidget);
    expect(find.byKey(const Key('nav-/rab')), findsNothing);
    expect(find.byKey(const Key('nav-/settings')), findsOneWidget);
    expect(find.byKey(const Key('nav-/catalog')), findsNothing);
    expect(find.text('Dashboard'), findsNothing);
  });

  testWidgets('potret 800×1280: masuk, dashboard, RAB tanpa overflow', (tester) async {
    await pumpApp(tester);
    tester.view.physicalSize = const Size(800, 1280);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('login-username')), 'wayan');
    await tester.enterText(find.byKey(const Key('login-password')), 'benar');
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Rp 84.250.000'), findsOneWidget);
    await tester.tap(find.byKey(const Key('nav-/rab')));
    await tester.pumpAndSettle();
    expect(find.text('Lobby & Parkir'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keluar lewat menu avatar kembali ke layar Masuk', (tester) async {
    final auth = await pumpApp(
      tester,
      user: const AppUser(id: 1, username: 'wayan', role: 'admin'),
    );
    await tester.tap(find.byKey(const Key('nav-avatar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('menu-logout')));
    await tester.pumpAndSettle();
    expect(auth.logouts, 1);
    expect(find.text('Selamat datang kembali.'), findsOneWidget);
  });
}
