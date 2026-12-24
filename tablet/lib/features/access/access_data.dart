import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/providers.dart';
import '../../widgets/common.dart' show Tone;

int _int(Object? v) => (v is num) ? v.round() : (num.tryParse('${v ?? ''}')?.round() ?? 0);
String _str(Object? v) => v == null ? '' : '$v'.trim();
DateTime? _date(Object? v) => DateTime.tryParse(_str(v))?.toLocal();
List<Map<String, dynamic>> _maps(Object? v) => [
  for (final r in v is List ? v : const []) (r as Map).cast<String, dynamic>(),
];

/// Jenis akses, urutannya sama dengan versi web.
enum AccessKind {
  recorder('NVR atau DVR', 'NVR Hikvision 16 channel', HeroiconsOutline.server),
  camera('Kamera IP', 'Kamera IP, 16 unit', HeroiconsOutline.camera),
  wifi('WiFi atau router', 'WiFi kantor', HeroiconsOutline.wifi),
  app('Aplikasi', 'Aplikasi Hik-Connect', HeroiconsOutline.devicePhoneMobile),
  server('Server', 'Server lokal', HeroiconsOutline.serverStack),
  technician('Akun teknisi', 'Akun teknisi NVR', HeroiconsOutline.lockClosed),
  other('Lainnya', 'Nama perangkat', HeroiconsOutline.key);

  const AccessKind(this.label, this.example, this.icon);

  final String label;
  final String example;
  final IconData icon;

  static AccessKind of(Object? v) => values.asNameMap()['$v'] ?? other;
}

const unlockReasons = ['Servis di lokasi', 'Bantuan jarak jauh', 'Pelanggan minta ulang', 'Pemeriksaan data'];

/// Satu perangkat atau akun di sebuah proyek. Passwordnya tidak pernah ikut di sini.
class DeviceAccess {
  const DeviceAccess({
    required this.id,
    required this.name,
    this.kind = AccessKind.other,
    this.address = '',
    this.port = '',
    this.username = '',
    this.serialNumber = '',
    this.location = '',
    this.notes = '',
    this.handover = true,
    this.hasPassword = false,
    this.passwordWeak = false,
    this.passwordCleared = false,
    this.oldPasswords = 0,
  });

  factory DeviceAccess.fromJson(Map<String, dynamic> j) => DeviceAccess(
    id: _int(j['id']),
    name: _str(j['name']),
    kind: AccessKind.of(j['kind']),
    address: _str(j['address']),
    port: _str(j['port']),
    username: _str(j['username']),
    serialNumber: _str(j['serialNumber']),
    location: _str(j['location']),
    notes: _str(j['notes']),
    handover: j['handover'] != false,
    hasPassword: j['hasPassword'] == true,
    passwordWeak: j['passwordWeak'] == true,
    passwordCleared: j['passwordClearedAt'] != null,
    oldPasswords: _int(j['oldPasswords']),
  );

  final int id;
  final String name;
  final AccessKind kind;
  final String address;
  final String port;
  final String username;
  final String serialNumber;
  final String location;
  final String notes;

  /// Ikut diserahkan ke pelanggan.
  final bool handover;
  final bool hasPassword;
  final bool passwordWeak;
  final bool passwordCleared;
  final int oldPasswords;

  /// "192.168.1.64, user admin"
  String get place {
    final a = [address, port].where((s) => s.isNotEmpty).join(':');
    return [
      a,
      if (username.isNotEmpty) a.isNotEmpty || kind != AccessKind.app ? 'user $username' : username,
    ].where((s) => s.isNotEmpty).join(', ');
  }

  String get details =>
      [location, if (serialNumber.isNotEmpty) 'SN $serialNumber', notes].where((s) => s.isNotEmpty).join(', ');

  /// Alamat yang bisa dibuka di browser.
  Uri? get url {
    if (address.isEmpty || address.contains(RegExp(r'\s'))) return null;
    if (address.startsWith(RegExp('https?://'))) return Uri.tryParse(address);
    return Uri.tryParse('http://$address${RegExp(r'^\d+$').hasMatch(port) ? ':$port' : ''}');
  }
}

enum HandoverStatus {
  pending('Belum diserahkan', Tone.red),
  waiting('Menunggu', Tone.amber),
  accepted('Diterima', Tone.green),
  none('Belum ada akses', Tone.gray);

  const HandoverStatus(this.label, this.tone);

  final String label;
  final Tone tone;

  static HandoverStatus of(Object? v) => values.asNameMap()['$v'] ?? none;
}

/// Satu serah terima (tautan atau tanda tangan di tempat).
class Handover {
  const Handover({
    required this.id,
    this.number = '',
    this.recipientName = '',
    this.recipientRole = '',
    this.phone = '',
    this.phoneMasked = '',
    this.signerName = '',
    this.signedAt,
    this.sentAt,
    this.linkExpiresAt,
    this.keepCopy = true,
    this.canResend = false,
    this.resendCount = 0,
    this.itemCount = 0,
  });

  factory Handover.fromJson(Map<String, dynamic> j) => Handover(
    id: _int(j['id']),
    number: _str(j['number']),
    recipientName: _str(j['recipientName']),
    recipientRole: _str(j['recipientRole']),
    phone: _str(j['phone']),
    phoneMasked: _str(j['phoneMasked']),
    signerName: _str(j['signerName']),
    signedAt: _date(j['signedAt']),
    sentAt: _date(j['sentAt']),
    linkExpiresAt: _date(j['linkExpiresAt']),
    keepCopy: j['keepCopy'] != false,
    canResend: j['canResend'] == true,
    resendCount: _int(j['resendCount']),
    itemCount: _int(j['itemCount']),
  );

  static Handover? maybe(Object? j) => j is Map ? Handover.fromJson(j.cast<String, dynamic>()) : null;

  final int id;
  final String number;
  final String recipientName;
  final String recipientRole;
  final String phone;
  final String phoneMasked;
  final String signerName;
  final DateTime? signedAt;
  final DateTime? sentAt;
  final DateTime? linkExpiresAt;
  final bool keepCopy;
  final bool canResend;
  final int resendCount;
  final int itemCount;
}

/// Baris daftar Akses Perangkat, satu proyek satu baris.
class AccessProject {
  const AccessProject({
    required this.id,
    required this.name,
    this.customerName = '',
    this.done = false,
    this.completedAt,
    this.accessCount = 0,
    this.weakCount = 0,
    this.search = '',
    this.status = HandoverStatus.none,
    this.reason = '',
    this.latest,
    this.open,
  });

  factory AccessProject.fromJson(Map<String, dynamic> j) => AccessProject(
    id: _int(j['id']),
    name: _str(j['name']),
    customerName: _str(j['customerName']),
    done: j['projectStatus'] == 'done',
    completedAt: _date(j['completedAt']),
    accessCount: _int(j['accessCount']),
    weakCount: _int(j['weakCount']),
    search: _str(j['search']),
    status: HandoverStatus.of(j['status']),
    reason: _str(j['reason']),
    latest: Handover.maybe(j['latest']),
    open: Handover.maybe(j['open']),
  );

  final int id;
  final String name;
  final String customerName;
  final bool done;
  final DateTime? completedAt;
  final int accessCount;
  final int weakCount;
  final String search;
  final HandoverStatus status;
  final String reason;
  final Handover? latest;
  final Handover? open;

  String get who => customerName.isEmpty ? name : customerName;
  bool get late => status == HandoverStatus.pending && done;

  String get note => switch (status) {
    HandoverStatus.accepted => [
      latest?.signerName ?? '',
      if (latest?.signedAt != null) shortDate(latest!.signedAt!),
    ].where((s) => s.isNotEmpty).join(', '),
    HandoverStatus.waiting => open?.sentAt == null ? '' : 'Dibuat ${shortDate(open!.sentAt!)}',
    HandoverStatus.none => 'Semua khusus OCN',
    HandoverStatus.pending => switch (reason) {
      'locked' => 'Tautan terkunci',
      'expired' => 'Tautan kedaluwarsa',
      'changed' => 'Akses berubah',
      _ => completedAt == null ? 'Proyek belum selesai' : 'Selesai ${shortDate(completedAt!)}',
    },
  };

  bool matches(String q) => q.isEmpty || '$name $customerName $search'.toLowerCase().contains(q);

  /// Yang perlu dikerjakan dulu di atas, lalu yang terbaru.
  static int compare(AccessProject a, AccessProject b) {
    final s = a.status.index - b.status.index;
    if (s != 0) return s;
    if (a.done != b.done) return a.done ? -1 : 1;
    final da = a.status == HandoverStatus.accepted ? a.latest?.signedAt : a.completedAt;
    final db = b.status == HandoverStatus.accepted ? b.latest?.signedAt : b.completedAt;
    return (db?.millisecondsSinceEpoch ?? 0).compareTo(da?.millisecondsSinceEpoch ?? 0);
  }
}

class AccessLog {
  const AccessLog(this.summary, this.actor, this.at);

  final String summary;
  final String actor;
  final DateTime? at;
}

/// Isi tab Akses satu proyek.
class ProjectAccess {
  const ProjectAccess({
    this.accesses = const [],
    this.status = HandoverStatus.none,
    this.reason = '',
    this.latest,
    this.open,
    this.logs = const [],
    this.unlockedUntil,
    this.hideSeconds = 30,
    this.statements = '',
  });

  factory ProjectAccess.fromJson(Map<String, dynamic> j) {
    final until = _int(j['unlockedUntil']);
    return ProjectAccess(
      accesses: [for (final a in _maps(j['accesses'])) DeviceAccess.fromJson(a)],
      status: HandoverStatus.of(j['status']),
      reason: _str(j['reason']),
      latest: Handover.maybe(j['latest']),
      open: Handover.maybe(j['open']),
      logs: [for (final l in _maps(j['logs'])) AccessLog(_str(l['summary']), _str(l['actor']), _date(l['createdAt']))],
      unlockedUntil: until > 0 ? DateTime.fromMillisecondsSinceEpoch(until) : null,
      hideSeconds: _int(j['hideSeconds']) > 0 ? _int(j['hideSeconds']) : 30,
      statements: _str(j['statements']),
    );
  }

  final List<DeviceAccess> accesses;
  final HandoverStatus status;
  final String reason;
  final Handover? latest;
  final Handover? open;
  final List<AccessLog> logs;
  final DateTime? unlockedUntil;

  /// Password tertutup sendiri setelah sekian detik.
  final int hideSeconds;
  final String statements;

  List<DeviceAccess> get due => [
    for (final a in accesses)
      if (a.handover) a,
  ];
}

class OldPassword {
  const OldPassword(this.password, this.username, this.replacedBy, this.replacedAt);

  final String password;
  final String username;
  final String replacedBy;
  final DateTime? replacedAt;
}

/// Isian serah terima.
class HandoverInput {
  const HandoverInput({
    required this.name,
    required this.role,
    required this.phone,
    required this.accessIds,
    required this.keepCopy,
  });

  final String name;
  final String role;
  final String phone;
  final List<int> accessIds;
  final bool keepCopy;

  Map<String, dynamic> toJson() => {
    'recipientName': name,
    'recipientRole': role,
    'recipientPhone': phone,
    'accessIds': accessIds,
    'keepCopy': keepCopy,
  };
}

/// Tautan dan kode baru. Hanya tampil sekali, server tidak menyimpannya.
class HandoverLink {
  const HandoverLink(this.handover, this.token, this.code);

  factory HandoverLink.fromJson(Map<String, dynamic> j) =>
      HandoverLink(Handover.fromJson((j['handover'] as Map).cast()), _str(j['token']), _str(j['code']));

  final Handover handover;
  final String token;
  final String code;

  String get shownCode => code.replaceFirstMapped(RegExp(r'^(\d{3})(\d{3})$'), (m) => '${m[1]} ${m[2]}');
}

class AccessRepository {
  AccessRepository(this.api);

  final ApiClient api;

  Future<List<AccessProject>> list() async => [
    for (final r in _maps(await api.get<dynamic>('/api/device-access'))) AccessProject.fromJson(r),
  ];

  Future<ProjectAccess> project(int id) async =>
      ProjectAccess.fromJson(await api.get<Map<String, dynamic>>('/api/products/$id/access'));

  Future<void> save({int? id, required int projectId, required Map<String, dynamic> body}) => id == null
      ? api.post<dynamic>('/api/products/$projectId/access', body: body)
      : api.put<dynamic>('/api/device-access/$id', body: body);

  Future<void> remove(int id) => api.delete<dynamic>('/api/device-access/$id');

  Future<String> password(int id) async =>
      _str((await api.get<Map<String, dynamic>>('/api/device-access/$id/password'))['password']);

  Future<List<OldPassword>> oldPasswords(int id) async => [
    for (final r in _maps(await api.get<dynamic>('/api/device-access/$id/password', query: {'lama': 1})))
      OldPassword(_str(r['password']), _str(r['username']), _str(r['replacedBy']), _date(r['replacedAt'])),
  ];

  /// Buka password proyek ini dengan password akun. Hasilnya batas waktunya.
  Future<DateTime> unlock(int projectId, String password, String reason) async {
    final j = await api.post<Map<String, dynamic>>(
      '/api/device-access/unlock',
      body: {'productId': projectId, 'password': password, 'reason': reason},
    );
    return DateTime.fromMillisecondsSinceEpoch(_int(j['until']));
  }

  Future<void> lock() => api.post<dynamic>('/api/device-access/lock');

  Future<HandoverLink> createLink(int projectId, HandoverInput input) async => HandoverLink.fromJson(
    await api.post<Map<String, dynamic>>('/api/products/$projectId/access/handover', body: input.toJson()),
  );

  Future<HandoverLink> resend(int handoverId) async =>
      HandoverLink.fromJson(await api.post<Map<String, dynamic>>('/api/handovers/$handoverId/link'));

  Future<Handover> signOnsite(int projectId, HandoverInput input, String signerName, String signature) async {
    final j = await api.post<Map<String, dynamic>>(
      '/api/products/$projectId/access/handover',
      body: {
        ...input.toJson(),
        'onsite': {'signerName': signerName, 'signature': signature, 'agreed': true},
      },
    );
    return Handover.fromJson((j['handover'] as Map).cast());
  }

  /// Unduh bukti serah terima ke cache lalu kembalikan lokasinya.
  Future<String> receiptPdf(Handover h) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/handovers/${h.id}.pdf');
    await file.parent.create(recursive: true);
    try {
      await api.dio.download('/api/handovers/${h.id}/pdf', file.path);
    } on DioException catch (e) {
      throw ApiClient.toApiException(e);
    }
    return file.path;
  }
}

final accessRepositoryProvider = Provider<AccessRepository>((ref) => AccessRepository(ref.watch(apiClientProvider)));

final accessListProvider = FutureProvider.autoDispose<List<AccessProject>>(
  (ref) => ref.watch(accessRepositoryProvider).list(),
);

final projectAccessProvider = FutureProvider.autoDispose.family<ProjectAccess, int>(
  (ref, id) => ref.watch(accessRepositoryProvider).project(id),
);

// ---------------------------------------------------------------------------
// Aturan yang sama dengan versi web

const defaultStatements = [
  'Saya sudah menerima akses di atas.',
  'Menyimpan dan menjaga kerahasiaannya menjadi tanggung jawab saya.',
  'OCN boleh menyimpan salinan untuk perawatan.',
  'Reset perangkat karena password hilang atau diubah dapat dikenai biaya kunjungan.',
];
const _noCopy = 'OCN tidak menyimpan password ini, jadi tidak bisa mengirimnya ulang.';
final _copyLine = RegExp('menyimpan salinan', caseSensitive: false);

/// Pernyataan yang disetujui pelanggan; kalimat soal salinan menyesuaikan pilihan.
List<String> handoverStatements(String text, {bool keepCopy = true}) {
  final typed = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  final lines = typed.isEmpty ? defaultStatements : typed;
  if (keepCopy) return lines;
  return lines.any(_copyLine.hasMatch)
      ? [for (final l in lines) _copyLine.hasMatch(l) ? _noCopy : l]
      : [...lines, _noCopy];
}

const _sets = ['ABCDEFGHJKLMNPQRSTUVWXYZ', 'abcdefghijkmnpqrstuvwxyz', '23456789', '#@!%'];

/// 12 karakter tanpa huruf yang mirip, memuat huruf besar, kecil, angka, dan tanda.
String randomPassword([int length = 12]) {
  final r = Random.secure();
  final all = _sets.join();
  final out = [for (final s in _sets) s[r.nextInt(s.length)]];
  while (out.length < length) {
    out.add(all[r.nextInt(all.length)]);
  }
  out.shuffle(r);
  return out.join();
}

/// Tautan WhatsApp; nomor 08 ditulis 628. Tanpa nomor, pengirim memilih kontak sendiri.
Uri whatsappUri(String phone, String text) =>
    Uri.parse('https://wa.me/${waNumber(phone) ?? ''}?text=${Uri.encodeComponent(text)}');

/// Nomor WhatsApp dari kontak bebas, misalnya "Bu Ratna, 0812 3456 7890". null bila tidak ada.
String? waNumber(String contact) {
  final m = RegExp(r'(?:\+?62|0)[\d\s().-]{7,}').firstMatch(contact);
  if (m == null) return null;
  final d = m[0]!.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp('^0'), '62');
  return d.length >= 10 && d.length <= 15 ? d : null;
}

/// "24 Nov", dengan tahun bila bukan tahun ini.
String shortDate(DateTime d) => d.year == DateTime.now().year ? formatDayMonth(d) : formatDate(d);

/// "24 Nov, 14.05"
String shortDateTime(DateTime? d) =>
    d == null ? '' : '${shortDate(d)}, ${d.hour.toString().padLeft(2, '0')}.${d.minute.toString().padLeft(2, '0')}';
