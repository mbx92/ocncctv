import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ocn_tablet/core/api/api_client.dart';
import 'package:ocn_tablet/core/providers.dart';
import 'package:ocn_tablet/features/auth/auth.dart';
import 'package:flutter/material.dart';

import 'helpers.dart';

/// Server palsu: jawaban per alamat, dan catatan semua perubahan yang dikirim.
class FakeApi extends ApiClient {
  FakeApi(this.routes) : super(Dio());

  final Map<String, Object?> routes;
  final sent = <(String, Object?)>[];

  Object? body(String call) => sent.lastWhere((s) => s.$1 == call, orElse: () => fail('$call tidak dikirim')).$2;
  List<String> get calls => [for (final s in sent) s.$1];

  T _answer<T>(String call) {
    if (!routes.containsKey(call)) throw ApiException('Tidak ada jawaban untuk $call', statusCode: 404);
    final v = routes[call];
    if (v is ApiException) throw v;
    return v as T;
  }

  T _change<T>(String call, Object? body) {
    sent.add((call, body));
    return routes.containsKey(call) ? _answer<T>(call) : <String, dynamic>{} as T;
  }

  @override
  Future<T> get<T>(String path, {Map<String, dynamic>? query}) async => _answer<T>(path);

  @override
  Future<T> post<T>(String path, {Object? body}) async => _change<T>('POST $path', body);

  @override
  Future<T> put<T>(String path, {Object? body}) async => _change<T>('PUT $path', body);

  @override
  Future<T> delete<T>(String path) async => _change<T>('DELETE $path', null);
}

/// Buka satu rute sebagai admin (atau staf) dengan server palsu.
Future<void> openRoute(
  WidgetTester tester,
  FakeApi api,
  String route, {
  bool admin = true,
  List<Uri>? opened,
  Size? size,
}) async {
  await pumpApp(
    tester,
    user: AppUser(id: 1, username: 'wayan', role: admin ? 'admin' : 'staff'),
    opened: opened,
    overrides: [apiClientProvider.overrideWithValue(api)],
  );
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go(route);
  await tester.pumpAndSettle();
  if (size != null) {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }
}
