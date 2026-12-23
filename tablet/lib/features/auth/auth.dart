import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/providers.dart';

class AppUser {
  const AppUser({required this.id, required this.username, required this.role, this.technicianId});

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
    id: (j['id'] as num).toInt(),
    username: j['username'] as String,
    role: j['role'] as String,
    technicianId: (j['technicianId'] as num?)?.toInt(),
  );

  final int id;
  final String username;
  final String role;
  final int? technicianId;

  bool get isAdmin => role == 'admin';
  bool get isTechnician => role == 'technician';

  String get roleLabel => switch (role) {
    'admin' => 'Admin',
    'technician' => 'Teknisi',
    _ => 'Staff',
  };

  /// "wayan" → "WA" (lingkaran avatar di rel menu).
  String get initials => username.isEmpty ? '?' : String.fromCharCodes(username.runes.take(2)).toUpperCase();
}

class AuthRepository {
  AuthRepository(this._api);

  final ApiClient _api;

  Future<AppUser> login(String username, String password) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/api/auth/login',
      body: {'username': username.trim(), 'password': password},
    );
    return AppUser.fromJson(res['user'] as Map<String, dynamic>);
  }

  /// `null` kalau belum login / sesi kedaluwarsa.
  Future<AppUser?> me() async {
    try {
      return AppUser.fromJson(await _api.get<Map<String, dynamic>>('/api/auth/me'));
    } on ApiException catch (e) {
      if (e.isUnauthorized) return null;
      rethrow;
    }
  }

  Future<void> logout() async {
    try {
      await _api.post<Object?>('/api/auth/logout');
    } on ApiException {
      // Tetap logout lokal walau server tidak terjangkau.
    }
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) => AuthRepository(ref.watch(apiClientProvider)));

/// Pengguna yang sedang login. `AsyncData(null)` = belum login.
/// `AsyncError` = server tidak terjangkau saat membuka aplikasi.
class AuthController extends AsyncNotifier<AppUser?> {
  @override
  Future<AppUser?> build() => ref.read(authRepositoryProvider).me();

  /// Melempar [ApiException] berisi pesan dari server bila gagal.
  Future<void> login(String username, String password) async {
    final user = await ref.read(authRepositoryProvider).login(username, password);
    state = AsyncData(user);
  }

  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
    await ref.read(cookieJarProvider).deleteAll();
    state = const AsyncData(null);
  }

  /// Dipanggil klien API saat server membalas 401 di tengah pemakaian.
  void sessionExpired() {
    if (state.value == null) return;
    ref.read(cookieJarProvider).deleteAll();
    state = const AsyncData(null);
  }

  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => ref.read(authRepositoryProvider).me());
  }
}

final authControllerProvider = AsyncNotifierProvider<AuthController, AppUser?>(AuthController.new);
