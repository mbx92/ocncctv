import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';

/// Error API yang sudah diterjemahkan jadi pesan untuk pengguna.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => message;
}

/// Klien tipis ke server Nuxt OCN. Login memakai cookie `ocn_session`
/// (httpOnly) yang disimpan [CookieJar] lalu dikirim ulang otomatis.
class ApiClient {
  ApiClient(this.dio);

  factory ApiClient.create({required String baseUrl, required CookieJar cookieJar, void Function()? onUnauthorized}) {
    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 30),
        headers: {'Accept': 'application/json'},
      ),
    );
    dio.interceptors.add(CookieManager(cookieJar));
    if (onUnauthorized != null) {
      dio.interceptors.add(
        InterceptorsWrapper(
          onError: (e, handler) {
            final path = e.requestOptions.path;
            if (e.response?.statusCode == 401 && !path.startsWith('/api/auth/')) onUnauthorized();
            handler.next(e);
          },
        ),
      );
    }
    return ApiClient(dio);
  }

  final Dio dio;

  Future<T> get<T>(String path, {Map<String, dynamic>? query}) =>
      _run(() => dio.get<T>(path, queryParameters: _clean(query)));

  Future<T> post<T>(String path, {Object? body}) => _run(() => dio.post<T>(path, data: body));

  Future<T> delete<T>(String path) => _run(() => dio.delete<T>(path));

  Future<T> put<T>(String path, {Object? body}) => _run(() => dio.put<T>(path, data: body));

  Future<T> _run<T>(Future<Response<T>> Function() call) async {
    try {
      final res = await call();
      return res.data as T;
    } on DioException catch (e) {
      throw toApiException(e);
    }
  }

  static Map<String, dynamic>? _clean(Map<String, dynamic>? q) {
    if (q == null) return null;
    return {
      for (final e in q.entries)
        if (e.value != null && e.value.toString().isNotEmpty) e.key: e.value,
    };
  }

  /// Nuxt `createError` mengirim `{ statusCode, statusMessage, message }`.
  static ApiException toApiException(DioException e) {
    final res = e.response;
    if (res == null) {
      return switch (e.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.sendTimeout => ApiException('Server tidak merespons. Cek koneksi internet.'),
        _ => ApiException('Tidak bisa terhubung ke server. Cek alamat server dan koneksi.'),
      };
    }
    final data = res.data;
    String? msg;
    if (data is Map) {
      msg = (data['statusMessage'] ?? data['message'])?.toString();
    }
    if (msg == null || msg.trim().isEmpty) {
      msg = switch (res.statusCode) {
        401 => 'Sesi berakhir. Silakan masuk lagi.',
        403 => 'Anda tidak punya akses ke data ini.',
        404 => 'Data tidak ditemukan.',
        _ => 'Terjadi kesalahan di server (${res.statusCode}).',
      };
    }
    return ApiException(msg, statusCode: res.statusCode);
  }
}
