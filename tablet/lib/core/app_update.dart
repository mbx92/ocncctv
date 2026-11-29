import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'api/api_client.dart';
import 'providers.dart';

/// Platform rilis di server (`app_releases.platform`).
const appPlatform = 'android-tablet';

class AppVersion {
  const AppVersion({required this.name, required this.code});

  final String name;
  final int code;

  /// "0.2.0 (build 3)"
  String get label => '$name (build $code)';
}

/// Satu rilis APK dari `GET /api/app-releases/latest`.
class AppRelease {
  const AppRelease({
    required this.id,
    required this.versionName,
    required this.versionCode,
    required this.notes,
    required this.mandatory,
    required this.sizeBytes,
    required this.sha256,
    required this.downloadPath,
    this.createdAt,
  });

  factory AppRelease.fromJson(Map<String, dynamic> j) => AppRelease(
    id: (j['id'] as num?)?.toInt() ?? 0,
    versionName: '${j['versionName'] ?? ''}',
    versionCode: (j['versionCode'] as num?)?.toInt() ?? 0,
    notes: '${j['notes'] ?? ''}'.trim(),
    mandatory: j['mandatory'] == true,
    sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
    sha256: '${j['sha256'] ?? ''}',
    downloadPath: '${j['downloadPath'] ?? ''}',
    createdAt: DateTime.tryParse('${j['createdAt'] ?? ''}')?.toLocal(),
  );

  final int id;
  final String versionName;
  final int versionCode;
  final String notes;
  final bool mandatory;
  final int sizeBytes;
  final String sha256;
  final String downloadPath;
  final DateTime? createdAt;
}

/// "12,4 MB"
String formatBytes(int bytes) {
  if (bytes >= 1024 * 1024) return '${(bytes / 1024 / 1024).toStringAsFixed(1).replaceAll('.', ',')} MB';
  if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
  return '$bytes B';
}

/// Akses native (channel `ocn/app` di MainActivity). Di-override di test.
class PlatformBridge {
  const PlatformBridge();

  static const _channel = MethodChannel('ocn/app');

  /// Versi bawaan bila channel tidak tersedia (test / desktop).
  static const fallback = AppVersion(name: '0.0.0', code: 0);

  Future<AppVersion> currentVersion() async {
    try {
      final m = await _channel.invokeMapMethod<String, Object?>('info');
      return AppVersion(name: '${m?['versionName'] ?? '?'}', code: (m?['versionCode'] as num?)?.toInt() ?? 0);
    } on MissingPluginException {
      return fallback;
    } on PlatformException {
      return fallback;
    }
  }

  Future<bool> canInstall() async {
    try {
      return await _channel.invokeMethod<bool>('canInstall') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> openInstallSettings() => _channel.invokeMethod<void>('openInstallSettings');

  Future<void> install(String path) => _channel.invokeMethod<void>('install', {'path': path});

  Future<void> openFile(String path, String? mime) =>
      _channel.invokeMethod<void>('openFile', {'path': path, 'mime': mime});

  /// Hasil pemasangan yang gagal/dibatalkan dikirim balik oleh Android.
  void onInstallFailed(void Function(String message) handler) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'installFailed') {
        final args = call.arguments;
        handler(args is Map ? '${args['message'] ?? 'Pemasangan gagal'}' : 'Pemasangan gagal');
      }
    });
  }
}

final platformBridgeProvider = Provider<PlatformBridge>((ref) => const PlatformBridge());

final appVersionProvider = FutureProvider<AppVersion>((ref) => ref.watch(platformBridgeProvider).currentVersion());

class UpdateCheck {
  const UpdateCheck({required this.latest, required this.updateAvailable, required this.mandatory});

  final AppRelease? latest;
  final bool updateAvailable;
  final bool mandatory;
}

class UpdateRepository {
  UpdateRepository(this.api);

  final ApiClient api;

  /// Server hanya melayani cek & unduh dari aplikasi ini (header) yang sudah login (cookie sesi).
  static final _appHeader = Options(headers: {'x-ocn-app': appPlatform});

  Future<UpdateCheck> check(int currentCode) async {
    final Map<String, dynamic> j;
    try {
      final res = await api.dio.get<Map<String, dynamic>>(
        '/api/app-releases/latest',
        queryParameters: {'current': currentCode},
        options: _appHeader,
      );
      j = res.data ?? const {};
    } on DioException catch (e) {
      throw ApiClient.toApiException(e);
    }
    final latest = j['latest'] is Map<String, dynamic>
        ? AppRelease.fromJson(j['latest'] as Map<String, dynamic>)
        : null;
    return UpdateCheck(
      latest: latest,
      // Dihitung ulang di sini juga, supaya tetap benar bila server lama tidak mengirim flag.
      updateAvailable: latest != null && currentCode > 0 && latest.versionCode > currentCode,
      mandatory: j['mandatory'] == true,
    );
  }

  /// Unduh APK ke cache. Mengembalikan path file yang sudah diverifikasi.
  Future<String> download(AppRelease r, void Function(double progress) onProgress, CancelToken cancel) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/updates/ocn-tablet-${r.versionCode}.apk');
    await file.parent.create(recursive: true);
    if (await file.exists() && await _verify(file, r)) return file.path;

    final tmp = File('${file.path}.part');
    try {
      await api.dio.download(
        r.downloadPath,
        tmp.path,
        cancelToken: cancel,
        options: _appHeader.copyWith(receiveTimeout: const Duration(minutes: 10)),
        onReceiveProgress: (got, total) {
          final t = total > 0 ? total : r.sizeBytes;
          if (t > 0) onProgress((got / t).clamp(0, 1));
        },
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) rethrow;
      throw ApiClient.toApiException(e);
    }
    if (!await _verify(tmp, r)) {
      await tmp.delete();
      throw ApiException('File unduhan rusak atau tidak lengkap. Coba lagi.');
    }
    await tmp.rename(file.path);
    return file.path;
  }

  Future<bool> _verify(File f, AppRelease r) async {
    if (r.sizeBytes > 0 && await f.length() != r.sizeBytes) return false;
    if (r.sha256.isEmpty) return true;
    final digest = await sha256.bind(f.openRead()).first;
    return digest.toString() == r.sha256;
  }
}

final updateRepositoryProvider = Provider<UpdateRepository>((ref) => UpdateRepository(ref.watch(apiClientProvider)));

enum UpdatePhase { idle, checking, upToDate, available, downloading, installing, error }

class UpdateState {
  const UpdateState({
    this.phase = UpdatePhase.idle,
    this.current,
    this.release,
    this.mandatory = false,
    this.progress = 0,
    this.error,
    this.lastChecked,
    this.dismissedCode,
  });

  final UpdatePhase phase;
  final AppVersion? current;
  final AppRelease? release;
  final bool mandatory;
  final double progress;
  final String? error;
  final DateTime? lastChecked;

  /// Versi yang dipilih "Nanti" — tidak ditawarkan lagi sampai aplikasi dibuka ulang.
  final int? dismissedCode;

  bool get hasUpdate => release != null && (current?.code ?? 0) > 0 && release!.versionCode > current!.code;

  /// Dialog perlu tampil: ada pembaruan dan belum ditunda (wajib = selalu tampil).
  bool get shouldPrompt =>
      hasUpdate && (mandatory || dismissedCode != release!.versionCode) && phase != UpdatePhase.checking;

  UpdateState copyWith({
    UpdatePhase? phase,
    AppVersion? current,
    AppRelease? release,
    bool? mandatory,
    double? progress,
    String? error,
    DateTime? lastChecked,
    int? dismissedCode,
  }) => UpdateState(
    phase: phase ?? this.phase,
    current: current ?? this.current,
    release: release ?? this.release,
    mandatory: mandatory ?? this.mandatory,
    progress: progress ?? this.progress,
    error: error,
    lastChecked: lastChecked ?? this.lastChecked,
    dismissedCode: dismissedCode ?? this.dismissedCode,
  );
}

/// Cek pembaruan saat aplikasi dibuka, saat kembali aktif (maks. tiap 30 menit), dan manual dari profil.
class UpdateController extends Notifier<UpdateState> {
  static const autoInterval = Duration(minutes: 30);

  CancelToken? _cancel;

  @override
  UpdateState build() {
    ref.onDispose(() => _cancel?.cancel());
    ref.read(platformBridgeProvider).onInstallFailed((msg) {
      state = state.copyWith(phase: UpdatePhase.error, error: msg);
    });
    return const UpdateState();
  }

  Future<void> check({bool manual = false}) async {
    if (state.phase == UpdatePhase.checking ||
        state.phase == UpdatePhase.downloading ||
        state.phase == UpdatePhase.installing) {
      return;
    }
    final last = state.lastChecked;
    if (!manual && last != null && DateTime.now().difference(last) < autoInterval) return;
    state = state.copyWith(phase: UpdatePhase.checking);
    try {
      final AppVersion current = state.current ?? await ref.read(appVersionProvider.future);
      final r = await ref.read(updateRepositoryProvider).check(current.code);
      state = UpdateState(
        phase: r.updateAvailable ? UpdatePhase.available : UpdatePhase.upToDate,
        current: current,
        release: r.latest,
        mandatory: r.mandatory,
        lastChecked: DateTime.now(),
        // Cek manual = pengguna ingin melihat tawaran lagi.
        dismissedCode: manual ? null : state.dismissedCode,
      );
    } catch (e) {
      state = state.copyWith(
        phase: UpdatePhase.error,
        error: e is ApiException ? e.message : 'Gagal memeriksa pembaruan',
        lastChecked: DateTime.now(),
      );
    }
  }

  void dismiss() {
    final r = state.release;
    if (r == null || state.mandatory) return;
    state = state.copyWith(phase: UpdatePhase.available, dismissedCode: r.versionCode);
  }

  void cancelDownload() {
    _cancel?.cancel();
    _cancel = null;
    state = state.copyWith(phase: UpdatePhase.available, progress: 0);
  }

  /// Unduh lalu serahkan ke penginstal Android. Mengembalikan false bila izin pasang belum diberikan.
  Future<bool> downloadAndInstall() async {
    final r = state.release;
    if (r == null) return true;
    final bridge = ref.read(platformBridgeProvider);
    if (!await bridge.canInstall()) return false;
    _cancel = CancelToken();
    state = state.copyWith(phase: UpdatePhase.downloading, progress: 0);
    try {
      final path = await ref.read(updateRepositoryProvider).download(r, (p) {
        state = state.copyWith(phase: UpdatePhase.downloading, progress: p);
      }, _cancel!);
      state = state.copyWith(phase: UpdatePhase.installing, progress: 1);
      await bridge.install(path);
    } on DioException catch (e) {
      if (!CancelToken.isCancel(e)) state = state.copyWith(phase: UpdatePhase.error, error: 'Unduhan gagal');
    } catch (e) {
      state = state.copyWith(
        phase: UpdatePhase.error,
        error: e is ApiException ? e.message : (e is PlatformException ? e.message : '$e'),
      );
    }
    return true;
  }
}

final updateControllerProvider = NotifierProvider<UpdateController, UpdateState>(UpdateController.new);
