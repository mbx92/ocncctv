import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/json.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart';
import '../../widgets/common.dart';
import '../../widgets/row_menu.dart';
import '../auth/auth.dart';
import '../rab/rab_share.dart' show openOrWarn;
import 'server_data.dart';
import 'server_panels.dart';
import 'server_parts.dart';
import 'server_topology.dart';

/// Status aplikasi, backup, dan pemakaian server klien di Coolify.
class ServerScreen extends ConsumerStatefulWidget {
  const ServerScreen({super.key});

  @override
  ConsumerState<ServerScreen> createState() => _ServerScreenState();
}

class _ServerScreenState extends ConsumerState<ServerScreen> {
  final _search = TextEditingController();
  final _listKey = GlobalKey();
  final _backupKey = GlobalKey();
  final _timers = <Timer>[];
  bool _topology = false;
  String _filter = 'all';

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _search.dispose();
    super.dispose();
  }

  void _refresh() {
    ref.invalidate(overviewProvider);
    ref.invalidate(serverMetricsProvider);
  }

  /// Tindakan di Coolify berjalan di antrean, jadi dibaca ulang sebentar lagi.
  void _changed({bool later = false}) {
    if (!later) return ref.invalidate(overviewProvider);
    for (final s in const [4, 15]) {
      _timers.add(Timer(Duration(seconds: s), () => ref.invalidate(overviewProvider)));
    }
  }

  void _openApp(String uuid) => showSidePanel(context, builder: (_) => AppPanel(uuid, onChanged: _changed));
  void _openServer(String uuid) => showSidePanel(context, builder: (_) => ServerPanel(uuid));

  /// Dari topologi, pindah dulu ke daftar supaya bagiannya ada.
  void _show(GlobalKey key) {
    setState(() => _topology = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = key.currentContext;
      if (at != null) Scrollable.ensureVisible(at, duration: const Duration(milliseconds: 250));
    });
  }

  void _showList({String filter = 'all', String search = ''}) {
    _filter = filter;
    _search.text = search;
    _show(_listKey);
  }

  void _act(Attention a) => switch (a.go) {
    AttentionGo.app => _openApp(a.id),
    AttentionGo.server => _openServer(a.id),
    AttentionGo.backup => _show(_backupKey),
    AttentionGo.settings => openIntegrationSettings(context, ref),
    AttentionGo.unbilled => _showList(filter: 'unbilled'),
  };

  Future<void> _link(CoolApp a) async {
    if (await linkSubscription(context, ref, a) && mounted) _changed();
  }

  @override
  Widget build(BuildContext context) {
    if (!(ref.watch(authControllerProvider).value?.isAdmin ?? false)) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(title: 'Server Coolify'),
          Padding(padding: EdgeInsets.symmetric(horizontal: 32), child: EmptyPanel('Halaman ini khusus admin.')),
        ],
      );
    }
    final async = ref.watch(overviewProvider);
    final o = async.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(o, async.isLoading),
        Expanded(
          child: async.hasError
              ? ErrorView(error: async.error!, onRetry: _refresh)
              : o == null
              ? const LoadingView()
              : !o.configured
              ? EmptyState(
                  icon: HeroiconsOutline.server,
                  title: 'Coolify belum dihubungkan',
                  text:
                      'Alamat panel dan API token diisi lewat web. Setelah itu semua aplikasi klien, backup, '
                      'dan servernya tampil di sini.',
                  action: FilledButton(
                    key: const Key('server-setup'),
                    onPressed: () => openIntegrationSettings(context, ref),
                    child: const Text('Buka pengaturan di web'),
                  ),
                )
              : _content(o),
        ),
      ],
    );
  }

  Widget _header(Overview? o, bool loading) {
    final ready = o != null && o.configured;
    final on = ready && o.connected;
    return PageHeader(
      title: 'Server Coolify',
      subtitle: ready ? null : 'Status aplikasi, backup, dan pemakaian server klien',
      subtitleWidget: !ready
          ? null
          : Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  joinText([
                    o.baseUrl.replaceFirst(RegExp('^https?://'), ''),
                    if (o.version.isNotEmpty) 'versi ${o.version}',
                    '${on ? 'dibaca' : 'dicoba'} ${whenText(o.checkedAt).toLowerCase()}',
                  ]),
                  style: AppFonts.sans(color: context.tokens.textMuted),
                ),
                StatusBadge(on ? 'Terhubung' : 'Terputus', tone: on ? Tone.green : Tone.red),
              ],
            ),
      actions: [
        if (on)
          TabStrip<bool>(
            value: _topology,
            onChanged: (v) => setState(() => _topology = v),
            items: const [
              TabItem(false, 'Daftar', key: Key('server-view-list')),
              TabItem(true, 'Topologi', key: Key('server-view-topology')),
            ],
          ),
        if (ready) ...[
          OutlinedButton.icon(
            key: const Key('server-refresh'),
            onPressed: loading ? null : _refresh,
            icon: const Icon(HeroiconsOutline.arrowPath),
            label: Text(
              loading
                  ? 'Memuat'
                  : on
                  ? 'Muat ulang'
                  : 'Coba lagi',
            ),
          ),
          if (on)
            OutlinedButton.icon(
              onPressed: () => openOrWarn(context, ref, Uri.parse(o.baseUrl), 'Coolify'),
              icon: const Icon(HeroiconsOutline.arrowTopRightOnSquare),
              label: const Text('Buka Coolify'),
            )
          else
            OutlinedButton(
              onPressed: () => openIntegrationSettings(context, ref),
              child: const Text('Cek pengaturan di web'),
            ),
        ],
      ],
    );
  }

  Widget _content(Overview o) {
    final metrics = <String, ServerMetrics>{
      if (o.connected)
        for (final s in o.servers)
          if (!s.lost)
            s.uuid: ?switch (ref.watch(serverMetricsProvider((uuid: s.uuid, range: '24h')))) {
              AsyncValue(:final value?) => value,
              AsyncError() => ServerMetrics({'state': 'error', 'message': 'Gagal memuat'}),
              _ => null,
            },
    };
    final attention = o.connected ? attentionItems(o, metrics) : const <Attention>[];
    final topology = o.connected && _topology;
    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: SingleChildScrollView(
        // Pindah tampilan mulai lagi dari atas.
        key: ValueKey(topology),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
        child: SplitColumns.stack([
          if (!o.connected)
            NoteBox(
              '${o.error}. Status aplikasi tidak terbaca, jadi daftar ini hanya berisi aplikasi yang terhubung '
              'ke langganan. Situs klien bisa saja tetap berjalan normal. Blokir lewat Traefik tetap bekerja '
              'karena server mengambil daftarnya langsung dari OCN.',
              tone: Tone.red,
            )
          else if (o.warnings.isNotEmpty)
            NoteBox('Sebagian data tidak terbaca. ${o.warnings.join('. ')}', tone: Tone.amber),
          if (o.connected && !topology) _summary(o, metrics),
          if (o.connected) _toolbar(o),
          if (topology)
            ServerTopology(
              overview: o,
              metrics: metrics,
              matches: (a) => _matches(o, a),
              filtering: _filter != 'all' || _search.text.trim().isNotEmpty,
              onServer: _openServer,
              onApp: _openApp,
              onList: (s) => _showList(search: s.name),
              onChanged: () => _changed(later: true),
            ),
          SplitColumns(
            left: topology ? [_attention(attention)] : [_apps(o), if (o.connected) _backups(o)],
            right: [if (!topology && o.connected) _attention(attention), if (!o.connected) _servers(o), _block(o)],
          ),
        ]),
      ),
    );
  }

  // -------------------------------------------------------------------------

  Widget _summary(Overview o, Map<String, ServerMetrics> metrics) {
    final running = o.apps.where((a) => a.stateKey == 'running').length;
    final dbs = (o.databases ?? const <CoolDatabase>[]).where((d) => d.state != 'unsupported').toList();
    final safe = dbs.where((d) => d.state == 'ok' || d.state == 'running').length;
    Widget legend(Color c, String label, String value) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 8,
          height: 8,
          margin: const EdgeInsets.only(top: 6, right: 8),
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppFonts.sans(color: NightPanel.muted)),
            Text(
              value,
              style: AppFonts.sans(weight: FontWeight.w600, color: NightPanel.text),
            ),
          ],
        ),
      ],
    );
    final ring = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        RingGauge(
          outer: o.apps.isEmpty ? 0 : running / o.apps.length,
          inner: dbs.isEmpty ? null : safe / dbs.length,
          value: '$running/${o.apps.length}',
          caption: 'berjalan',
        ),
        const SizedBox(width: 24),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            legend(Accent.c400, 'Aplikasi berjalan', '$running dari ${o.apps.length}'),
            if (dbs.isNotEmpty) ...[
              const SizedBox(height: 14),
              legend(Palette.green400, 'Backup aman', '$safe dari ${dbs.length}'),
            ],
          ],
        ),
      ],
    );
    Widget server(CoolServer s) {
      final m = metrics[s.uuid];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  s.name,
                  style: AppFonts.sans(size: 16, weight: FontWeight.w600, color: NightPanel.text),
                ),
              ),
              if (m?.ok ?? false)
                LinkAction(
                  'Lihat grafik',
                  key: Key('server-metrics-${s.uuid}'),
                  night: true,
                  onTap: () => _openServer(s.uuid),
                )
              else if (s.lost)
                StatusBadge(s.badge.$1, tone: s.badge.$2),
            ],
          ),
          const SizedBox(height: 4),
          if (!s.lost)
            if (m == null)
              const Hint('Membaca pemakaian', night: true)
            else if (m.ok)
              for (final u in m.usage) UsageBar(u, night: true)
            else
              MetricsOff(m, night: true),
          const SizedBox(height: 6),
          Text(
            '${s.apps} aplikasi. ${s.traefikNote}',
            style: AppFonts.sans(size: 13, color: s.traefik == 'down' ? Palette.red300 : NightPanel.muted),
          ),
        ],
      );
    }

    final servers = LayoutBuilder(
      builder: (context, c) {
        final two = o.servers.length > 1 && c.maxWidth >= 500;
        final width = two ? (c.maxWidth - 32) / 2 : c.maxWidth;
        return Wrap(
          spacing: 32,
          runSpacing: 24,
          children: [
            if (o.servers.isEmpty) const Hint('Belum ada server.', night: true),
            for (final s in o.servers) SizedBox(width: width, child: server(s)),
          ],
        );
      },
    );
    return NightPanel(
      padding: const EdgeInsets.all(28),
      child: LayoutBuilder(
        builder: (context, c) => c.maxWidth >= 860
            ? Row(
                children: [
                  ring,
                  const SizedBox(width: 40),
                  Expanded(child: servers),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(alignment: Alignment.centerLeft, child: ring),
                  const SizedBox(height: 28),
                  servers,
                ],
              ),
      ),
    );
  }

  bool _matches(Overview o, CoolApp a) {
    final q = _search.text.trim().toLowerCase();
    return appFilters.firstWhere((f) => f.$1 == _filter).$3(a) &&
        '${a.name} ${a.domain} ${o.serverName(a.serverUuid)} ${a.subscription?.customer ?? ''}'.toLowerCase().contains(
          q,
        );
  }

  Widget _toolbar(Overview o) {
    final tabs = TabStrip<String>(
      value: _filter,
      onChanged: (v) => setState(() => _filter = v),
      items: [
        for (final (id, label, test) in appFilters)
          if (id == 'all' || id == 'running' || id == _filter || o.apps.any(test))
            TabItem(id, label, count: o.apps.where(test).length, key: Key('app-filter-$id')),
      ],
    );
    final search = SearchBox(
      controller: _search,
      fieldKey: const Key('server-search'),
      hint: 'Nama, domain, klien',
      width: null,
      onChanged: (_) => setState(() {}),
    );
    return KeyedSubtree(
      key: _listKey,
      child: isNarrow(context)
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [tabs, const SizedBox(height: 12), search])
          : Row(
              children: [
                Expanded(child: tabs),
                const SizedBox(width: 16),
                SizedBox(width: 240, child: search),
              ],
            ),
    );
  }

  Widget _apps(Overview o) {
    final rows = o.connected ? o.apps.where((a) => _matches(o, a)).toList() : o.apps;
    if (rows.isEmpty) {
      return EmptyPanel(
        o.apps.isNotEmpty
            ? 'Tidak ada aplikasi yang cocok.'
            : o.connected
            ? 'Belum ada aplikasi di Coolify.'
            : 'Belum ada aplikasi yang terhubung ke langganan.',
      );
    }
    return AppTable(
      cols: const [
        Col('Aplikasi', flex: 4),
        Col('Status', flex: 3),
        Col('Langganan', flex: 4),
        Col('', width: 96, right: true),
      ],
      rows: [
        for (final a in rows)
          TableLine(key: Key('app-${a.uuid}'), [
            CellTitle(
              a.name,
              subtitle: a.domain.isEmpty && o.serverName(a.serverUuid).isEmpty
                  ? 'Tanpa domain'
                  : joinText([a.domain, o.serverName(a.serverUuid)]),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatusBadge(a.stateLabel, tone: appStateTone(a.stateKey)),
                if (a.suspendedMode.isNotEmpty && a.suspendedMode != 'stop') ...[
                  const SizedBox(height: 4),
                  const Hint('aplikasi tetap jalan'),
                ],
              ],
            ),
            if (a.subscription case final s?)
              InkWell(
                onTap: () => context.go('/subscriptions/${s.id}'),
                child: CellNote(
                  s.customer,
                  s.lateDays > 0 ? 'telat ${s.lateDays} hari' : s.name,
                  noteColor: s.lateDays > 0 ? dangerText(context) : null,
                ),
              )
            else if (a.own)
              const StatusBadge('Milik sendiri', tone: Tone.gray)
            else
              Align(
                alignment: Alignment.centerLeft,
                child: LinkAction(
                  'Hubungkan langganan',
                  key: Key('app-link-${a.uuid}'),
                  flush: true,
                  onTap: () => _link(a),
                ),
              ),
            OutlinedButton(
              key: Key('app-detail-${a.uuid}'),
              onPressed: () => _openApp(a.uuid),
              child: const Text('Detail'),
            ),
          ]),
      ],
    );
  }

  Widget _backups(Overview o) {
    final dbs = o.databases;
    final bad = (dbs ?? const <CoolDatabase>[])
        .where((d) => const ['failed', 'none', 'waiting'].contains(d.state))
        .length;
    return KeyedSubtree(
      key: _backupKey,
      child: dbs == null || dbs.isEmpty
          ? Panel(
              title: 'Backup database',
              child: Hint(dbs == null ? 'Data database tidak terbaca.' : 'Tidak ada database terpisah di Coolify.'),
            )
          : AppTable(
              title: 'Backup database',
              trailing: bad == 0
                  ? null
                  : Text(
                      '$bad dari ${dbs.length} perlu dicek',
                      style: AppFonts.sans(color: noteColor(context, Tone.amber)),
                    ),
              cols: const [
                Col('Database', flex: 4),
                Col('Status', flex: 3),
                Col('Terakhir berhasil', flex: 3),
                Col('Ukuran', flex: 2, right: true),
              ],
              rows: [
                for (final d in dbs)
                  TableLine([
                    CellTitle(d.name, subtitle: joinText([d.customer, d.engine])),
                    StatusBadge(backupBadge(d.state).$1, tone: backupBadge(d.state).$2),
                    d.lastSuccess != null
                        ? whenText(d.lastSuccess)
                        : d.state == 'unsupported'
                        ? '-'
                        : 'Belum pernah',
                    d.size == null ? '-' : bytesText(d.size),
                  ]),
              ],
              footer: const Padding(
                padding: EdgeInsets.fromLTRB(24, 12, 24, 16),
                child: Hint(
                  'Waktu dan ukuran dari backup berhasil terakhir. Database di dalam Docker Compose tidak '
                  'terbaca di sini.',
                ),
              ),
            ),
    );
  }

  Widget _attention(List<Attention> items) => Panel(
    title: 'Perlu perhatian',
    badge: items.isEmpty ? null : StatusBadge('${items.length}', tone: Tone.amber),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (items.isEmpty) const Hint('Tidak ada masalah.'),
        for (final (i, a) in items.indexed) ...[
          if (i > 0) Divider(height: 20, color: context.tokens.border),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 6, right: 12),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: switch (a.tone) {
                    Tone.red => Palette.red600,
                    Tone.amber => Palette.amber600,
                    _ => Accent.c500,
                  },
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.title,
                      style: AppFonts.sans(weight: FontWeight.w600, color: context.tokens.text),
                    ),
                    const SizedBox(height: 2),
                    Hint(a.text),
                    LinkAction(a.action, key: Key('attention-$i'), flush: true, onTap: () => _act(a)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );

  Widget _servers(Overview o) => Panel(
    title: 'Server',
    trailing: LinkAction('Atur di web', onTap: () => openIntegrationSettings(context, ref)),
    child: Column(
      children: [
        if (o.servers.isEmpty) const Hint('Belum ada server.'),
        for (final (i, s) in o.servers.indexed)
          ListLine(
            title: s.name,
            subtitle: s.traefikNote,
            subtitleColor: s.traefik == 'down' ? dangerText(context) : null,
            trailing: StatusBadge(s.badge.$1, tone: s.badge.$2),
            last: i == o.servers.length - 1,
          ),
      ],
    ),
  );

  Widget _block(Overview o) {
    final b = o.block;
    final dry = asBool(b['dryRun']);
    String layanan(String k) => asInt(b[k]) == 0 ? 'Tidak ada' : '${asInt(b[k])} layanan';
    return Panel(
      title: 'Blokir otomatis',
      trailing: LinkAction('Buka langganan', onTap: () => context.go('/subscriptions')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Status', style: AppFonts.sans(color: context.tokens.textMuted)),
              ),
              StatusBadge(dry ? 'Mode uji' : 'Menyala', tone: dry ? Tone.amber : Tone.green),
            ],
          ),
          const SizedBox(height: 4),
          SumRow('Ditangguhkan', layanan('suspended')),
          SumRow('Masa peringatan', layanan('warning')),
          SumRow('Peringatan', '${asInt(b['warnDays'])} hari telat'),
          SumRow('Tangguhkan', '${asInt(b['suspendDays'])} hari telat'),
          if (dry) ...[
            const SizedBox(height: 8),
            const Hint('Mode uji hanya mencatat. Tidak ada aplikasi yang benar-benar diblokir otomatis.'),
          ],
        ],
      ),
    );
  }
}
