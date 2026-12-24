import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/json.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/row_menu.dart';
import '../rab/rab_share.dart' show openOrWarn;
import 'server_data.dart';
import 'server_parts.dart';

typedef _Node = ({CoolServer server, List<CoolApp> apps, Dot dot, int count, bool dim});

/// Peta OCN, Coolify, server, lalu aplikasi. Aplikasi baru tampil setelah servernya diketuk.
class ServerTopology extends ConsumerStatefulWidget {
  const ServerTopology({
    super.key,
    required this.overview,
    required this.metrics,
    required this.matches,
    required this.filtering,
    required this.onServer,
    required this.onApp,
    required this.onList,
    required this.onChanged,
  });

  final Overview overview;
  final Map<String, ServerMetrics> metrics;

  /// Aplikasi yang lolos saringan; sisanya diredupkan.
  final bool Function(CoolApp) matches;
  final bool filtering;
  final void Function(String uuid) onServer;
  final void Function(String uuid) onApp;
  final void Function(CoolServer) onList;
  final VoidCallback onChanged;

  @override
  ConsumerState<ServerTopology> createState() => _ServerTopologyState();
}

class _ServerTopologyState extends ConsumerState<ServerTopology> {
  static const _unknown = 'tanpa-server';
  static const _line = InkColor.c700;

  String _server = '';
  String _app = '';
  bool _busy = false;

  Overview get o => widget.overview;

  static Color _color(Dot d) => switch (d) {
    Dot.ok => Palette.green400,
    Dot.warn => Palette.amber400,
    Dot.bad => Palette.red500,
    Dot.off => InkColor.c500,
  };

  List<_Node> _nodes() {
    final known = {for (final s in o.servers) s.uuid};
    final loose = o.apps.where((a) => !known.contains(a.serverUuid)).toList();
    return [
      for (final (s, apps) in [
        for (final s in o.servers) (s, o.apps.where((a) => a.serverUuid == s.uuid).toList()),
        if (loose.isNotEmpty) (CoolServer({'uuid': _unknown, 'name': 'Server tidak diketahui'}), loose),
      ])
        () {
          final tone = serverTone(s, apps);
          return (
            server: s,
            apps: apps,
            dot: tone.dot,
            count: tone.count,
            dim: widget.filtering && !apps.any(widget.matches),
          );
        }(),
    ];
  }

  void _toggle(String uuid) => setState(() {
    _server = _server == uuid ? '' : uuid;
    _app = '';
  });

  Future<void> _start(CoolApp a) async {
    setState(() => _busy = true);
    final ok = await runCoolifyAction(context, ref, a, 'start');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final nodes = _nodes();
    final open = nodes.where((n) => n.server.uuid == _server).firstOrNull;
    final app = open?.apps.where((a) => a.uuid == _app).firstOrNull;
    return NightPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: _root('OCN', Image.asset('assets/logo-mark.png', width: 30, height: 30), Dot.ok)),
          Center(child: Container(width: 1, height: 16, color: _line)),
          Center(
            child: _root(
              'Coolify',
              const Icon(HeroiconsOutline.cloud, size: 24, color: NightPanel.text),
              o.connected ? Dot.ok : Dot.bad,
            ),
          ),
          if (nodes.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Hint('Belum ada server.', night: true)),
            )
          else ...[
            Center(child: Container(width: 1, height: 16, color: _line)),
            LayoutBuilder(
              builder: (context, c) {
                final width = (c.maxWidth / nodes.length).clamp(136.0, double.infinity);
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (i, n) in nodes.indexed)
                        SizedBox(
                          width: width,
                          child: _serverNode(n, first: i == 0, last: i == nodes.length - 1),
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
          if (open != null) _detail(open, app),
          const SizedBox(height: 20),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 24,
            runSpacing: 10,
            children: [
              Hint(
                open == null ? 'Ketuk server untuk melihat aplikasinya' : 'Ketuk aplikasi untuk melihat rincian',
                night: true,
              ),
              Wrap(
                spacing: 16,
                runSpacing: 8,
                children: [
                  for (final (d, label) in const [
                    (Dot.ok, 'Berjalan'),
                    (Dot.warn, 'Perlu dicek'),
                    (Dot.bad, 'Mati atau ditangguhkan'),
                    (Dot.off, 'Sengaja mati atau tidak diketahui'),
                  ])
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [_dot(d), const SizedBox(width: 6), Hint(label, night: true)],
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  static Widget _dot(Dot d, [double size = 8]) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: _color(d), shape: BoxShape.circle),
  );

  /// Kotak ikon dengan titik status atau jumlah masalah di sudutnya.
  static Widget _box(
    Widget icon,
    Dot dot, {
    int count = 0,
    Color border = _line,
    double stroke = 1,
    double size = 52,
  }) => Stack(
    clipBehavior: Clip.none,
    children: [
      Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: InkColor.c800,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border, width: stroke),
        ),
        child: icon,
      ),
      if (count > 0)
        Positioned(
          right: -8,
          top: -8,
          child: Container(
            height: 22,
            constraints: const BoxConstraints(minWidth: 22),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: _color(dot), borderRadius: BorderRadius.circular(11)),
            child: Text(
              '$count',
              style: AppFonts.sans(size: 12, weight: FontWeight.w600, color: InkColor.c950, height: 1),
            ),
          ),
        )
      else
        Positioned(right: -4, top: -4, child: _dot(dot, 11)),
    ],
  );

  static Widget _root(String label, Widget icon, Dot dot) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      // Imbangi label di kanan supaya kotaknya tepat di tengah garis.
      const SizedBox(width: 84),
      _box(icon, dot),
      SizedBox(
        width: 84,
        child: Padding(
          padding: const EdgeInsets.only(left: 14),
          child: Text(
            label,
            style: AppFonts.sans(weight: FontWeight.w600, color: NightPanel.text),
          ),
        ),
      ),
    ],
  );

  Widget _serverNode(_Node n, {required bool first, required bool last}) {
    final open = n.server.uuid == _server;
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Container(height: 1, color: first ? null : _line)),
            Expanded(child: Container(height: 1, color: last ? null : _line)),
          ],
        ),
        Container(width: 1, height: 16, color: _line),
        Opacity(
          opacity: n.dim ? 0.4 : 1,
          child: InkWell(
            key: Key('topo-server-${n.server.uuid}'),
            borderRadius: BorderRadius.circular(14),
            onTap: () => _toggle(n.server.uuid),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              child: Column(
                children: [
                  _box(
                    Icon(HeroiconsOutline.server, size: 24, color: n.server.lost ? Palette.red500 : NightPanel.text),
                    n.dot,
                    count: n.count,
                    border: open
                        ? Accent.c400
                        : n.server.lost
                        ? Palette.red500
                        : _line,
                    stroke: open ? 2 : 1,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    n.server.name,
                    textAlign: TextAlign.center,
                    style: AppFonts.sans(weight: FontWeight.w600, color: NightPanel.text),
                  ),
                  Hint(n.server.lost ? 'Tidak terjangkau' : '${n.apps.length} aplikasi', night: true),
                ],
              ),
            ),
          ),
        ),
        if (_server.isNotEmpty) Container(width: 1, height: 16, color: open ? Accent.c400 : null),
      ],
    );
  }

  Widget _detail(_Node n, CoolApp? app) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      border: Border.all(color: _line),
      borderRadius: BorderRadius.circular(20),
    ),
    child: LayoutBuilder(
      builder: (context, c) {
        final side = c.maxWidth >= 860;
        final apps = n.apps.isEmpty
            ? const Hint('Belum ada aplikasi di server ini.', night: true)
            : Wrap(spacing: 8, runSpacing: 20, children: [for (final a in n.apps) _appNode(a)]);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 280, child: !side && app != null ? _appCard(n, app) : _serverCard(n)),
            const SizedBox(width: 20),
            Expanded(
              child: Padding(padding: const EdgeInsets.only(top: 8), child: apps),
            ),
            if (side && app != null) ...[const SizedBox(width: 20), SizedBox(width: 300, child: _appCard(n, app))],
          ],
        );
      },
    ),
  );

  Widget _appNode(CoolApp a) => Opacity(
    opacity: widget.matches(a) ? 1 : 0.4,
    child: Semantics(
      label: '${a.name}, ${a.stateLabel}',
      child: InkWell(
        key: Key('topo-app-${a.uuid}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _app = _app == a.uuid ? '' : a.uuid),
        child: SizedBox(
          width: 88,
          child: Padding(
            padding: const EdgeInsets.only(top: 5, bottom: 4),
            child: Column(
              children: [
                _box(
                  const Icon(HeroiconsOutline.cube, size: 22, color: NightPanel.text),
                  a.dot,
                  size: 48,
                  stroke: 2,
                  border: _app == a.uuid
                      ? Accent.c400
                      : a.dot == Dot.warn || a.dot == Dot.bad
                      ? _color(a.dot)
                      : _line,
                ),
                const SizedBox(height: 8),
                Text(
                  a.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(size: 12, color: NightPanel.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _card({
    required String title,
    required (String, Tone) badge,
    required VoidCallback onClose,
    required List<Widget> children,
    required List<Widget> buttons,
  }) => Material(
    color: context.tokens.surface,
    borderRadius: BorderRadius.circular(16),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: PanelTitle(title)),
              IconButton(tooltip: 'Tutup', onPressed: onClose, icon: const Icon(HeroiconsOutline.xMark, size: 20)),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: StatusBadge(badge.$1, tone: badge.$2),
          ),
          const SizedBox(height: 10),
          ...children,
          const SizedBox(height: 14),
          Row(
            children: [
              for (final (i, b) in buttons.indexed) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: b)],
            ],
          ),
        ],
      ),
    ),
  );

  static final _tight = OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6));

  Widget _serverCard(_Node n) {
    final s = n.server;
    final m = widget.metrics[s.uuid];
    final dbs = (o.databases ?? const <CoolDatabase>[]).where((d) => d.serverUuid == s.uuid).toList();
    int count(Iterable<String> states) => dbs.where((d) => states.contains(d.state)).length;
    final failed = count(const ['failed']);
    final missing = count(const ['none', 'waiting']);
    final down = n.apps.where((a) => a.stateKey == 'down' && !a.own).length;
    final check = n.apps.where((a) => a.stateKey == 'check').length;
    final traefik = s.traefikNote.replaceFirst(RegExp('^Traefik (mengambil daftar )?'), '');
    return _card(
      title: s.name,
      badge: s.badge,
      onClose: () => _toggle(s.uuid),
      buttons: [
        OutlinedButton(
          key: const Key('topo-metrics'),
          style: _tight,
          onPressed: m?.ok ?? false ? () => widget.onServer(s.uuid) : null,
          child: const Text('Lihat grafik'),
        ),
        OutlinedButton(
          key: const Key('topo-list'),
          style: _tight,
          onPressed: () => widget.onList(s),
          child: const Text('Buka daftar'),
        ),
      ],
      children: [
        if (m != null && m.ok)
          for (final u in m.usage) UsageBar(u)
        else if (m != null)
          MetricsOff(m)
        else if (o.connected && s.reachable == true)
          const Hint('Membaca pemakaian'),
        const SizedBox(height: 6),
        SumRow(
          'Aplikasi',
          '${n.apps.length}${down > 0
              ? ', $down mati'
              : check > 0
              ? ', $check perlu dicek'
              : ''}',
        ),
        if (o.databases != null)
          SumRow(
            'Database',
            dbs.isEmpty
                ? 'Tidak ada'
                : '${dbs.length}, ${failed > 0
                      ? '$failed backup gagal'
                      : missing > 0
                      ? '$missing belum dibackup'
                      : 'semua aman'}',
            color: failed > 0
                ? dangerText(context)
                : missing > 0
                ? noteColor(context, Tone.amber)
                : null,
          ),
        if (s.uuid != _unknown)
          SumRow(
            'Traefik',
            traefik.replaceRange(0, 1, traefik[0].toUpperCase()),
            color: s.traefik == 'down' ? dangerText(context) : null,
          ),
      ],
    );
  }

  Widget _appCard(_Node n, CoolApp a) {
    final sub = a.subscription;
    final invoice = invoiceBadge(a);
    final deploy = a.lastDeploy;
    final deployFailed = asStr(deploy?['status']) == 'failed';
    final db = o.databasesOf(a).firstOrNull;
    final red = dangerText(context);
    return _card(
      title: a.name,
      badge: (a.stateLabel, appStateTone(a.stateKey)),
      onClose: () => setState(() => _app = ''),
      buttons: [
        if (o.connected && a.stateKey == 'down' && !a.locked)
          FilledButton(
            key: const Key('topo-start'),
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
            onPressed: _busy ? null : () => _start(a),
            child: const Text('Nyalakan'),
          ),
        OutlinedButton(
          key: const Key('topo-detail'),
          style: _tight,
          onPressed: () => widget.onApp(a.uuid),
          child: const Text('Detail lengkap'),
        ),
      ],
      children: [
        if (a.uri != null)
          Align(
            alignment: Alignment.centerLeft,
            child: LinkAction(a.domain, flush: true, onTap: () => openOrWarn(context, ref, a.uri!, 'situs')),
          ),
        SumRow('Server', n.server.name),
        SumRow('Langganan', sub?.customer ?? (a.own ? 'Milik sendiri' : 'Belum terhubung')),
        if (invoice != null) SumRow('Tagihan', invoice.$1, color: (sub?.lateDays ?? 0) > 0 ? red : null),
        if (deploy != null)
          SumRow(
            'Deploy terakhir',
            '${whenText(asTime(deploy['createdAt']))}${deployFailed ? ', gagal' : ''}',
            color: deployFailed ? red : null,
          ),
        if (db != null)
          SumRow(
            'Backup',
            db.lastSuccess == null ? 'Belum pernah berhasil' : whenText(db.lastSuccess),
            color: db.state == 'failed' ? red : null,
          ),
      ],
    );
  }
}
