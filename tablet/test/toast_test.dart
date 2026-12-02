import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocn_tablet/core/theme/app_theme.dart';
import 'package:ocn_tablet/widgets/common.dart';
import 'package:ocn_tablet/widgets/toast.dart';

/// Host toast + satu tombol per pesan, tanpa seluruh aplikasi.
Future<void> pumpHost(WidgetTester tester) async {
  AppFonts.useGoogleFonts = false;
  ToastHost.animateProgress = false;
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => ToastHost(child: child!),
      home: Scaffold(
        body: Builder(
          builder: (context) => Column(
            children: [
              for (final (key, text, error, info) in const [
                ('ok', 'Pengeluaran dicatat', false, false),
                ('bad', 'Gagal menyimpan', true, false),
                ('info', 'Tautan disalin', false, true),
                ('ok2', 'Item proyek tersimpan', false, false),
              ])
                TextButton(
                  key: Key('btn-$key'),
                  onPressed: () => showMessage(context, text, error: error, info: info),
                  child: Text(key),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('jenis toast: sukses, gagal, info', (tester) async {
    await pumpHost(tester);
    await tester.tap(find.byKey(const Key('btn-ok')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('toast-success')), findsOneWidget);
    expect(find.text('Pengeluaran dicatat'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);

    await tester.tap(find.byKey(const Key('toast-close')));
    await tester.pumpAndSettle();
    expect(find.text('Pengeluaran dicatat'), findsNothing);

    await tester.tap(find.byKey(const Key('btn-bad')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('toast-error')), findsOneWidget);
    await tester.tap(find.byKey(const Key('toast-close')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('btn-info')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('toast-info')), findsOneWidget);
  });

  testWidgets('hilang sendiri: sukses 3 detik, gagal 5 detik', (tester) async {
    await pumpHost(tester);
    await tester.tap(find.byKey(const Key('btn-ok')));
    await tester.pumpAndSettle();
    expect(find.text('Pengeluaran dicatat'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 3200));
    await tester.pumpAndSettle();
    expect(find.text('Pengeluaran dicatat'), findsNothing);

    await tester.tap(find.byKey(const Key('btn-bad')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 3200));
    await tester.pumpAndSettle();
    expect(find.text('Gagal menyimpan'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Gagal menyimpan'), findsNothing);
  });

  testWidgets('tanpa tumpukan: pesan baru menggantikan yang lama', (tester) async {
    await pumpHost(tester);
    for (final k in ['ok', 'bad', 'info', 'ok2']) {
      await tester.tap(find.byKey(Key('btn-$k')));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(find.text('Item proyek tersimpan'), findsOneWidget);
    expect(find.text('Tautan disalin'), findsNothing);
    expect(find.text('Gagal menyimpan'), findsNothing);
    expect(find.byKey(const Key('toast-close')), findsOneWidget);
    expect(find.byKey(const Key('toast-behind')), findsNothing);

    // pesan pengganti mendapat umurnya sendiri: 3 detik sejak muncul
    await tester.pump(const Duration(milliseconds: 3200));
    await tester.pumpAndSettle();
    expect(find.text('Item proyek tersimpan'), findsNothing);
  });
}
