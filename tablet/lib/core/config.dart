import 'dart:convert';
import 'dart:io';

/// Alamat server bawaan. Bisa diganti saat build:
/// `flutter run --dart-define=API_BASE_URL=https://ocn.example.com`
/// atau oleh pengguna dari layar Masuk ("Ubah server").
/// 10.0.2.2 = localhost komputer dari emulator Android.
const defaultServerUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:3000');

/// Rapikan input alamat server: tambah skema, buang slash di akhir.
String normalizeServerUrl(String input) {
  var s = input.trim();
  if (s.isEmpty) return defaultServerUrl;
  if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'https://$s';
  while (s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

/// Pengaturan lokal kecil (alamat server, tema) di satu file JSON.
class LocalSettings {
  LocalSettings(this._file, this._data);

  final File? _file;
  final Map<String, dynamic> _data;

  static Future<LocalSettings> load(Directory dir) async {
    final file = File('${dir.path}${Platform.pathSeparator}settings.json');
    try {
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) return LocalSettings(file, decoded);
      }
    } catch (_) {
      // File rusak — mulai dari kosong.
    }
    return LocalSettings(file, {});
  }

  /// Untuk test: tanpa file.
  factory LocalSettings.memory([Map<String, dynamic>? data]) => LocalSettings(null, {...?data});

  String get serverUrl => (_data['serverUrl'] as String?) ?? defaultServerUrl;
  String get themeName => (_data['theme'] as String?) ?? 'Workshop';

  Future<void> setServerUrl(String url) => _put('serverUrl', url);
  Future<void> setThemeName(String name) => _put('theme', name);

  Future<void> _put(String key, Object value) async {
    _data[key] = value;
    final f = _file;
    if (f != null) await f.writeAsString(jsonEncode(_data));
  }
}
