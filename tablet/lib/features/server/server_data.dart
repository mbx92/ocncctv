import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/json.dart';
import '../../core/providers.dart';
import '../../widgets/common.dart';

// Aturan halaman Server Coolify, sama dengan utils/coolifyMonitor.js di web.

const diskWarnPercent = 80;

/// Titik di topologi. [off] = sengaja mati atau tidak diketahui.
enum Dot { ok, warn, bad, off }

Tone appStateTone(String key) => switch (key) {
  'running' => Tone.green,
  'check' => Tone.amber,
  'down' || 'suspended' => Tone.red,
  _ => Tone.gray,
};

(String, Tone) backupBadge(String s) => switch (s) {
  'failed' => ('Gagal', Tone.red),
  'none' => ('Tidak dijadwalkan', Tone.amber),
  'waiting' => ('Belum pernah jalan', Tone.amber),
  'running' => ('Sedang jalan', Tone.gray),
  'ok' => ('Berhasil', Tone.green),
  _ => ('Tidak didukung', Tone.gray),
};

(String, Tone) deployBadge(String s) => switch (s) {
  'queued' => ('Antre', Tone.gray),
  'in_progress' => ('Berjalan', Tone.amber),
  'finished' => ('Berhasil', Tone.green),
  'failed' => ('Gagal', Tone.red),
  'cancelled-by-user' => ('Dibatalkan', Tone.gray),
  'skipped' => ('Dilewati', Tone.gray),
  _ => (s, Tone.gray),
};

String engineName(String e) => switch (e) {
  'postgresql' => 'PostgreSQL',
  'mysql' => 'MySQL',
  'mariadb' => 'MariaDB',
  'mongodb' => 'MongoDB',
  'clickhouse' => 'ClickHouse',
  'redis' => 'Redis',
  'sqlite' => 'SQLite',
  _ => e,
};

extension type CoolApp(Json j) {
  String get uuid => asStr(j['uuid']);
  String get name => asStr(j['name']);
  String get domain => asStr(j['domain']);
  Uri? get uri => asStr(j['url']).isEmpty ? null : Uri.tryParse(asStr(j['url']));
  String get status => asStr(j['status']);
  String get stateKey => asStr(asMap(j['state'])['key']);
  String get stateLabel => asStr(asMap(j['state'])['label']);
  String get serverUuid => asStr(j['serverUuid']);
  String get environmentId => asStr(j['environmentId']);
  String get suspendedMode => asStr(j['suspendedMode']);
  bool get own => asBool(j['own']);

  /// Aplikasi OCN sendiri: tidak boleh dimatikan dari sini.
  bool get self => asBool(j['self']);
  bool get locked => self || suspendedMode == 'stop';
  Json? get limits => j['limits'] == null ? null : asMap(j['limits']);
  Json? get lastDeploy => j['lastDeploy'] == null ? null : asMap(j['lastDeploy']);
  AppSubscription? get subscription => j['subscription'] == null ? null : AppSubscription(asMap(j['subscription']));

  /// Berjalan, tidak terhubung ke langganan, dan bukan milik sendiri.
  bool get unbilled => (stateKey == 'running' || stateKey == 'check') && subscription == null && !own;

  Dot get dot => switch (stateKey) {
    'running' => Dot.ok,
    'check' => Dot.warn,
    'suspended' => Dot.bad,
    'down' => own ? Dot.off : Dot.bad,
    _ => Dot.off,
  };
}

extension type AppSubscription(Json j) {
  int get id => asInt(j['id']);
  String get name => asStr(j['name']);
  String get customer => asStr(j['customerName']);
  String get status => asStr(j['status']);
  bool get hasInvoice => j['invoice'] != null;
  int get lateDays => asInt(asMap(j['invoice'])['lateDays']);
  DateTime? get dueDate => asDay(asMap(j['invoice'])['dueDate']);
}

extension type CoolServer(Json j) {
  String get uuid => asStr(j['uuid']);
  String get name => asStr(j['name']);

  /// null = Coolify belum tahu.
  bool? get reachable => j['reachable'] as bool?;
  bool get lost => reachable == false;
  int get apps => asInt(j['apps']);
  String get traefik => asStr(asMap(j['traefik'])['status']);
  int get traefikAgo => asInt(asMap(j['traefik'])['secondsAgo']);

  (String, Tone) get badge => switch (reachable) {
    false => ('Tidak terjangkau', Tone.red),
    true => ('Tersambung', Tone.green),
    null => ('Tidak diketahui', Tone.gray),
  };

  /// "Server utama" tidak perlu ditulis "server Server utama".
  String get titled => name.toLowerCase().startsWith('server') ? name : 'Server $name';

  String get traefikNote => switch (traefik) {
    '' => 'Traefik belum dipasang',
    'waiting' => 'Traefik menunggu dipasang',
    'down' => 'Traefik terputus ${agoText(traefikAgo)}',
    _ => 'Traefik mengambil daftar ${agoText(traefikAgo)} lalu',
  };
}

extension type CoolDatabase(Json j) {
  String get uuid => asStr(j['uuid']);
  String get name => asStr(j['name']);
  String get engine => engineName(asStr(j['engine']));
  String get customer => asStr(j['customerName']);
  String get serverUuid => asStr(j['serverUuid']);
  String get environmentId => asStr(j['environmentId']);
  Json get _backup => asMap(j['backup']);
  String get state => asStr(_backup['state']);
  DateTime? get lastSuccess => asTime(_backup['lastSuccessAt']);
  num? get size => _backup['size'] == null ? null : asNum(_backup['size']);
}

extension type Overview(Json j) {
  bool get configured => asBool(j['configured']);
  bool get connected => asBool(j['connected']);
  String get baseUrl => asStr(j['baseUrl']);
  String get version => asStr(j['version']);
  String get error => asStr(j['error']);
  DateTime? get checkedAt => asTime(j['checkedAt']);
  List<String> get warnings => [for (final w in (j['warnings'] as List? ?? const [])) asStr(w)];
  Json get block => asMap(j['block']);
  List<CoolApp> get apps => asMaps(j['apps']).cast();
  List<CoolServer> get servers => asMaps(j['servers']).cast();

  /// null = daftar database tidak terbaca.
  List<CoolDatabase>? get databases => j['databases'] == null ? null : asMaps(j['databases']).cast();
  String serverName(String uuid) => servers.where((s) => s.uuid == uuid).firstOrNull?.name ?? '';
  List<CoolDatabase> databasesOf(CoolApp a) => a.environmentId.isEmpty
      ? const []
      : (databases ?? const []).where((d) => d.environmentId == a.environmentId).toList();
}

typedef Series = List<(DateTime, double)>;

extension type ServerMetrics(Json j) {
  bool get ok => asStr(j['state']) == 'ok';
  Json get _now => asMap(j['current']);
  double? _num(String k) => _now[k] == null ? null : asNum(_now[k]);
  double? get cpu => _num('cpuPercent');
  double? get memory => _num('memoryPercent');
  double? get disk => _num('diskPercent');
  double? get memoryUsed => _num('memoryUsed');
  double? get memoryTotal => _num('memoryTotal');
  double? get diskUsed => _num('diskUsed');
  double? get diskTotal => _num('diskTotal');

  Series series(String key) => [
    for (final p in (asMap(j['series'])[key] as List? ?? const []))
      if (p is List && p.length > 1) (DateTime.fromMillisecondsSinceEpoch(asInt(p[0])), asNum(p[1])),
  ];

  List<Usage> get usage => [
    (label: 'CPU', percent: cpu, note: '', warn: false),
    (label: 'RAM', percent: memory, note: bytesText(memoryUsed), warn: false),
    (label: 'Disk', percent: disk, note: bytesText(diskUsed), warn: (disk ?? 0) >= diskWarnPercent),
  ];

  /// Kenapa pemakaian belum tampil, dan cara menyalakannya di Coolify.
  (String, String) get offText => asStr(j['state']) == 'off'
      ? (
          'Metrik belum aktif.',
          asStr(j['reason']) == 'mcp'
              ? 'Nyalakan MCP Server di Coolify: Settings, lalu Advanced. Kalau sudah, cek juga di pengaturan Team.'
              : 'Nyalakan di Coolify: Servers, pilih server ini, Metrics, Enable Metrics.',
        )
      : ('Metrik tidak terbaca.', asStr(j['message']));
}

typedef Usage = ({String label, double? percent, String note, bool warn});

// ---------------------------------------------------------------------------
// Saringan dan masalah

final appFilters = <(String, String, bool Function(CoolApp))>[
  ('all', 'Semua', (_) => true),
  ('running', 'Berjalan', (a) => a.stateKey == 'running'),
  ('check', 'Perlu dicek', (a) => a.stateKey == 'check'),
  ('down', 'Mati', (a) => a.stateKey == 'down'),
  ('suspended', 'Ditangguhkan', (a) => a.stateKey == 'suspended'),
  ('unbilled', 'Belum ditagih', (a) => a.unbilled),
];

/// Tingkat dan jumlah masalah satu server: server putus atau aplikasi mati = merah.
({Dot dot, int count}) serverTone(CoolServer s, List<CoolApp> apps) {
  final count = apps.where((a) => a.dot == Dot.warn || a.dot == Dot.bad).length;
  if (s.lost) return (dot: Dot.bad, count: count > 0 ? count : 1);
  if (count == 0) return (dot: s.reachable == null ? Dot.off : Dot.ok, count: 0);
  return (dot: apps.any((a) => a.stateKey == 'down' && !a.own) ? Dot.bad : Dot.warn, count: count);
}

enum AttentionGo { app, server, backup, settings, unbilled }

typedef Attention = ({Tone tone, String title, String text, String action, AttentionGo go, String id});

String _names(List<CoolDatabase> l) => l.length > 2
    ? '${l.take(2).map((d) => d.name).join(', ')}, dan ${l.length - 2} lainnya'
    : l.map((d) => d.name).join(' dan ');

/// Daftar "Perlu perhatian", yang paling mendesak dulu.
List<Attention> attentionItems(Overview o, Map<String, ServerMetrics> metrics) {
  final items = <Attention>[];
  void add(Tone tone, String title, String text, String action, AttentionGo go, [String id = '']) =>
      items.add((tone: tone, title: title, text: text, action: action, go: go, id: id));
  for (final s in o.servers) {
    if (s.lost) {
      add(
        Tone.red,
        '${s.titled} tidak terjangkau',
        'Coolify tidak bisa menghubungi server ini.',
        'Lihat server',
        AttentionGo.server,
        s.uuid,
      );
    }
    if (s.traefik == 'down') {
      add(
        Tone.red,
        'Traefik di ${s.name} terputus',
        'Blokir dan pembukaan blokir di server ini tertunda.',
        'Atur server di web',
        AttentionGo.settings,
      );
    }
  }
  for (final a in o.apps) {
    if (a.stateKey == 'down' && a.subscription?.status == 'active') {
      add(
        Tone.red,
        '${a.name} mati, langganannya aktif',
        'Klien membayar tapi aplikasinya tidak jalan.',
        'Lihat detail',
        AttentionGo.app,
        a.uuid,
      );
    } else if (a.stateKey == 'check') {
      add(
        Tone.amber,
        '${a.name} ${a.stateLabel.toLowerCase()}',
        asStr(a.lastDeploy?['status']) == 'failed'
            ? 'Deploy terakhir gagal. Cek env dan log di Coolify.'
            : 'Cek log di Coolify bila tidak pulih sendiri.',
        'Lihat detail',
        AttentionGo.app,
        a.uuid,
      );
    }
  }
  final dbs = o.databases ?? const <CoolDatabase>[];
  for (final d in dbs.where((d) => d.state == 'failed')) {
    add(
      Tone.red,
      'Backup ${d.name} gagal',
      d.lastSuccess == null
          ? 'Belum pernah ada backup yang berhasil.'
          : 'Terakhir berhasil ${whenText(d.lastSuccess)}.',
      'Lihat backup',
      AttentionGo.backup,
    );
  }
  for (final s in o.servers) {
    final disk = metrics[s.uuid]?.disk ?? 0;
    if (disk >= diskWarnPercent) {
      add(
        disk >= 90 ? Tone.red : Tone.amber,
        'Disk ${s.titled} sudah ${disk.round()}%',
        'Hapus image lama atau tambah kapasitas sebelum penuh.',
        'Lihat grafik',
        AttentionGo.server,
        s.uuid,
      );
    }
  }
  final none = dbs.where((d) => d.state == 'none').toList();
  if (none.isNotEmpty) {
    add(Tone.amber, '${none.length} database tanpa jadwal backup', _names(none), 'Lihat backup', AttentionGo.backup);
  }
  final unbilled = o.apps.where((a) => a.unbilled).length;
  if (unbilled > 0) {
    add(
      Tone.accent,
      '$unbilled aplikasi jalan tanpa langganan',
      'Hubungkan ke langganan, atau tandai milik sendiri.',
      'Tampilkan',
      AttentionGo.unbilled,
    );
  }
  return [
    for (final tone in const [Tone.red, Tone.amber, Tone.accent]) ...items.where((i) => i.tone == tone),
  ];
}

// ---------------------------------------------------------------------------
// Tulisan

String agoText(int s) => s < 90
    ? '$s detik'
    : s < 5400
    ? '${(s / 60).round()} menit'
    : s < 172800
    ? '${(s / 3600).round()} jam'
    : '${(s / 86400).round()} hari';

String bytesText(num? n) {
  if (n == null) return '';
  var v = n.toDouble();
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v.toStringAsFixed(v < 10 && i > 1 ? 1 : 0).replaceAll('.', ',')} ${units[i]}';
}

String clockText(DateTime d) => '${d.hour.toString().padLeft(2, '0')}.${d.minute.toString().padLeft(2, '0')}';

/// "Hari ini 02.00", "Kemarin 02.00", "19 Des 02.00", "19 Des 2025".
String whenText(DateTime? d) {
  if (d == null) return '-';
  return switch (daysBetween(d, today())) {
    0 => 'Hari ini ${clockText(d)}',
    1 => 'Kemarin ${clockText(d)}',
    _ => d.year == DateTime.now().year ? '${dayText(d)} ${clockText(d)}' : dayText(d),
  };
}

// ---------------------------------------------------------------------------
// Pengambilan data

/// Dibaca langsung dari Coolify, jadi bisa butuh beberapa detik.
final overviewProvider = FutureProvider.autoDispose<Overview>(
  (ref) async => Overview(asMap(await ref.watch(apiClientProvider).get<dynamic>('/api/coolify/overview'))),
);

/// Pemakaian sekarang dan riwayatnya. Kunci: server dan rentang ('24h' atau '7d').
final serverMetricsProvider = FutureProvider.autoDispose.family<ServerMetrics, ({String uuid, String range})>(
  (ref, k) async => ServerMetrics(
    asMap(await ref.watch(apiClientProvider).get<dynamic>('/api/coolify/metrics/${k.uuid}', query: {'range': k.range})),
  ),
);

/// Riwayat deploy dan catatan satu aplikasi.
final coolAppProvider = FutureProvider.autoDispose.family<Json, String>(
  (ref, uuid) async => asMap(await ref.watch(apiClientProvider).get<dynamic>('/api/coolify/apps/$uuid')),
);
