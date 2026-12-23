import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/json.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/row_menu.dart';
import '../rab/rab_detail_data.dart' show errorText;
import '../rab/rab_share.dart' show openOrWarn;
import '../system/document_share.dart' show runAction;
import 'server_data.dart';
import 'server_parts.dart';

/// Rincian satu aplikasi. [onChanged] dipanggil dengan true bila hasilnya baru tampak beberapa detik lagi.
class AppPanel extends ConsumerStatefulWidget {
  const AppPanel(this.uuid, {super.key, required this.onChanged});

  final String uuid;
  final void Function({bool later}) onChanged;

  @override
  ConsumerState<AppPanel> createState() => _AppPanelState();
}

class _AppPanelState extends ConsumerState<AppPanel> {
  bool _busy = false;

  Future<void> _act(CoolApp a, String action) async {
    setState(() => _busy = true);
    final ok = await runCoolifyAction(context, ref, a, action);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    ref.invalidate(coolAppProvider(a.uuid));
    widget.onChanged(later: true);
  }

  Future<void> _own(CoolApp a) async {
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      () => ref.read(apiClientProvider).put<dynamic>('/api/coolify/apps/${a.uuid}/own', body: {'own': !a.own}),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) widget.onChanged();
  }

  Future<void> _link(CoolApp a) async {
    if (await linkSubscription(context, ref, a) && mounted) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final o = ref.watch(overviewProvider).value;
    final a = o?.apps.where((x) => x.uuid == widget.uuid).firstOrNull;
    if (o == null || a == null) {
      return const SidePanelBody(
        title: 'Aplikasi',
        badge: SizedBox.shrink(),
        subtitle: Hint('Aplikasi ini tidak ada lagi di Coolify.'),
        children: [],
      );
    }
    final t = context.tokens;
    final moreAsync = ref.watch(coolAppProvider(a.uuid));
    final more = moreAsync.value;
    final deploys = asMaps(more?['deployments']);
    final path = deploys.map((d) => asStr(d['path'])).where((p) => p.isNotEmpty).firstOrNull;
    final failed = asStr((deploys.firstOrNull ?? a.lastDeploy)?['status']) == 'failed';
    final l = a.limits;
    final invoice = invoiceBadge(a);
    final sub = a.subscription;
    final dbs = o.databasesOf(a);
    final logs = asMaps(more?['logs']);
    Uri at(String p) => Uri.parse('${o.baseUrl}$p');

    Widget info(String label, Widget value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Text(label, style: AppFonts.sans(color: t.textMuted)),
          const SizedBox(width: 16),
          Expanded(
            child: Align(alignment: Alignment.centerRight, child: value),
          ),
        ],
      ),
    );

    return SidePanelBody(
      title: a.name,
      badge: StatusBadge(a.stateLabel, tone: appStateTone(a.stateKey)),
      subtitle: a.uri == null
          ? const Hint('Tanpa domain')
          : LinkAction(a.domain, flush: true, onTap: () => openOrWarn(context, ref, a.uri!, 'situs')),
      children: [
        if (failed) ...[
          const NoteBox(
            'Deploy terakhir gagal. Lihat log di Coolify sebelum me-restart. Restart tidak memperbaiki env '
            'atau kode yang salah.',
            tone: Tone.amber,
          ),
          const SizedBox(height: 20),
        ],
        const PanelTitle('Info'),
        const SizedBox(height: 8),
        SumRow('Server', o.serverName(a.serverUuid).isEmpty ? 'Tidak diketahui' : o.serverName(a.serverUuid)),
        SumRow('Status di Coolify', a.status.isEmpty ? 'tidak terbaca' : a.status),
        if (l != null)
          SumRow(
            'Batas pemakaian',
            '${asNum(l['cpus']) > 0 ? '${decimal(asNum(l['cpus']))} core' : 'CPU tanpa batas'}, '
                '${asStr(l['memory']).isNotEmpty ? 'RAM ${asStr(l['memory'])}' : 'RAM tanpa batas'}',
          ),
        info(
          'Langganan',
          sub != null
              ? LinkAction(
                  '${sub.customer}, ${sub.name}',
                  flush: true,
                  onTap: () {
                    Navigator.pop(context);
                    context.go('/subscriptions/${sub.id}');
                  },
                )
              : a.own
              ? const StatusBadge('Milik sendiri', tone: Tone.gray)
              : o.connected
              ? LinkAction('Hubungkan langganan', flush: true, key: const Key('side-link'), onTap: () => _link(a))
              : const Text('-'),
        ),
        if (invoice != null) info('Tagihan', StatusBadge(invoice.$1, tone: invoice.$2)),
        if (o.connected && sub == null && !a.self)
          Align(
            alignment: Alignment.centerLeft,
            child: LinkAction(
              flush: true,
              a.own ? 'Bukan milik sendiri' : 'Tandai milik sendiri',
              key: const Key('app-own'),
              onTap: _busy ? null : () => _own(a),
            ),
          ),
        if (o.connected) ...[
          const SizedBox(height: 24),
          const PanelTitle('Tindakan'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!a.locked && a.stateKey == 'down')
                FilledButton.icon(
                  key: const Key('app-start'),
                  onPressed: _busy ? null : () => _act(a, 'start'),
                  icon: const Icon(HeroiconsOutline.play),
                  label: const Text('Nyalakan'),
                )
              else if (!a.locked) ...[
                FilledButton.icon(
                  key: const Key('app-restart'),
                  onPressed: _busy ? null : () => _act(a, 'restart'),
                  icon: const Icon(HeroiconsOutline.arrowPath),
                  label: const Text('Restart'),
                ),
                OutlinedButton(
                  key: const Key('app-stop'),
                  onPressed: _busy ? null : () => _act(a, 'stop'),
                  style: OutlinedButton.styleFrom(foregroundColor: dangerText(context)),
                  child: const Text('Hentikan'),
                ),
              ],
              OutlinedButton.icon(
                onPressed: () =>
                    openOrWarn(context, ref, at((path ?? '').replaceFirst(RegExp(r'/deployment/.*$'), '')), 'Coolify'),
                icon: const Icon(HeroiconsOutline.arrowTopRightOnSquare),
                label: const Text('Buka di Coolify'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Hint(
            a.self
                ? 'Ini aplikasi OCN sendiri, jadi hanya bisa dihentikan atau di-restart dari Coolify.'
                : a.locked
                ? 'Aplikasi ini ditangguhkan. Aktifkan lagi dari halaman langganannya.'
                : 'Setiap tindakan minta konfirmasi dan tercatat di Log aktivitas.',
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              const Expanded(child: PanelTitle('Deploy terakhir')),
              if (path != null)
                LinkAction('Log di Coolify', onTap: () => openOrWarn(context, ref, at(path), 'Coolify')),
            ],
          ),
          if (moreAsync.hasError || asStr(more?['deployError']).isNotEmpty)
            NoteBox(
              'Riwayat deploy tidak terbaca. '
              '${moreAsync.hasError ? errorText(moreAsync.error!) : asStr(more?['deployError'])}',
              tone: Tone.red,
            )
          else if (more == null)
            const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: LoadingView())
          else if (deploys.isEmpty)
            const Padding(padding: EdgeInsets.only(top: 8), child: Hint('Belum pernah di-deploy.')),
          for (final (i, d) in deploys.indexed)
            ListLine(
              title: asBool(d['restartOnly'])
                  ? 'Restart'
                  : asStr(d['message']).isNotEmpty
                  ? asStr(d['message'])
                  : asStr(d['commit']).isNotEmpty
                  ? 'Commit ${asStr(d['commit'])}'
                  : 'Deploy',
              subtitle: whenText(asTime(d['createdAt'])),
              trailing: StatusBadge(deployBadge(asStr(d['status'])).$1, tone: deployBadge(asStr(d['status'])).$2),
              last: i == deploys.length - 1,
            ),
        ],
        if (dbs.isNotEmpty) ...[
          const SizedBox(height: 24),
          const PanelTitle('Backup database'),
          for (final (i, d) in dbs.indexed)
            ListLine(
              title: d.name,
              subtitle: d.lastSuccess == null
                  ? 'Belum ada backup berhasil'
                  : joinText(['Terakhir berhasil ${whenText(d.lastSuccess)}', bytesText(d.size)]),
              trailing: StatusBadge(backupBadge(d.state).$1, tone: backupBadge(d.state).$2),
              last: i == dbs.length - 1,
            ),
          const Hint('Database di environment Coolify yang sama dengan aplikasi ini.'),
        ],
        if (logs.isNotEmpty) ...[
          const SizedBox(height: 24),
          const PanelTitle('Riwayat'),
          for (final (i, l) in logs.indexed)
            ListLine(
              title: plainText(asStr(l['text'])),
              subtitle: whenText(asTime(l['at'])),
              last: i == logs.length - 1,
            ),
        ],
      ],
    );
  }
}

/// Grafik CPU, RAM, dan disk satu server.
class ServerPanel extends ConsumerStatefulWidget {
  const ServerPanel(this.uuid, {super.key});

  final String uuid;

  @override
  ConsumerState<ServerPanel> createState() => _ServerPanelState();
}

class _ServerPanelState extends ConsumerState<ServerPanel> {
  String _range = '24h';

  static String _of(double? used, double? total) =>
      used == null || total == null || total == 0 ? '' : '${bytesText(used)} dari ${bytesText(total)}';

  @override
  Widget build(BuildContext context) {
    final o = ref.watch(overviewProvider).value;
    final s = o?.servers.where((x) => x.uuid == widget.uuid).firstOrNull;
    if (o == null || s == null) {
      return const SidePanelBody(
        title: 'Server',
        badge: SizedBox.shrink(),
        subtitle: Hint('Server ini tidak ada lagi di Coolify.'),
        children: [],
      );
    }
    final async = ref.watch(serverMetricsProvider((uuid: s.uuid, range: _range)));
    final m = async.value;
    final days = _range == '7d';
    final dbs = o.databases?.where((d) => d.serverUuid == s.uuid).length;
    return SidePanelBody(
      title: s.name,
      badge: StatusBadge(s.badge.$1, tone: s.badge.$2),
      subtitle: Hint('${s.apps} aplikasi${dbs == null ? '' : ', $dbs database'}'),
      children: [
        TabStrip<String>(
          value: _range,
          onChanged: (v) => setState(() => _range = v),
          items: const [
            TabItem('24h', '24 jam'),
            TabItem('7d', '7 hari', key: Key('metrics-7d')),
          ],
        ),
        const SizedBox(height: 24),
        if (async.hasError)
          ErrorView(
            error: async.error!,
            onRetry: () => ref.invalidate(serverMetricsProvider((uuid: s.uuid, range: _range))),
          )
        else if (m == null)
          const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: LoadingView())
        else if (!m.ok)
          MetricsOff(m)
        else ...[
          MetricChart('CPU', m.series('cpu'), current: m.cpu, days: days),
          MetricChart('RAM', m.series('memory'), current: m.memory, days: days, note: _of(m.memoryUsed, m.memoryTotal)),
          MetricChart(
            'Disk',
            m.series('disk'),
            current: m.disk,
            days: days,
            note: _of(m.diskUsed, m.diskTotal),
            limit: diskWarnPercent,
          ),
          const Hint(
            'Diukur oleh Sentinel di server dan dibaca lewat Coolify. Lama riwayat mengikuti pengaturan '
            'Sentinel, bawaannya 7 hari.',
          ),
        ],
      ],
    );
  }
}

/// Grafik garis satu seri dalam persen. Sentuh untuk membaca satu titik.
class MetricChart extends StatefulWidget {
  const MetricChart(this.title, this.points, {super.key, this.current, this.note = '', this.limit, this.days = false});

  final String title;
  final Series points;
  final double? current;
  final String note;
  final int? limit;
  final bool days;

  @override
  State<MetricChart> createState() => _MetricChartState();
}

class _MetricChartState extends State<MetricChart> {
  (DateTime, double)? _picked;

  Series get _points => widget.points;
  String _stamp(DateTime d) => widget.days ? dayText(d) : clockText(d);

  void _pick(double x, double width) {
    final from = _points.first.$1.millisecondsSinceEpoch;
    final span = _points.last.$1.millisecondsSinceEpoch - from;
    final at = from + x / width * span;
    double gap((DateTime, double) p) => (p.$1.millisecondsSinceEpoch - at).abs();
    setState(() => _picked = _points.reduce((a, b) => gap(b) < gap(a) ? b : a));
  }

  @override
  void didUpdateWidget(MetricChart old) {
    super.didUpdateWidget(old);
    if (old.points.length != _points.length || old.days != widget.days) _picked = null;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final now = widget.current;
    final warn = widget.limit != null && now != null && now >= widget.limit!;
    final amber = noteColor(context, Tone.amber)!;
    var side = widget.note;
    if (_points.isNotEmpty && side.isEmpty) {
      final peak = _points.reduce((a, b) => b.$2 > a.$2 ? b : a);
      side = 'puncak ${peak.$2.round()}% ${widget.days ? '${_stamp(peak.$1)} ' : ''}pukul ${clockText(peak.$1)}';
    }
    if (_picked case final p?) {
      side = '${decimal(p.$2, digits: 1)}%, ${widget.days ? '${_stamp(p.$1)} ' : ''}pukul ${clockText(p.$1)}';
    }
    final small = AppFonts.sans(size: 12, color: t.textMuted);
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PanelTitle(widget.title),
              if (now != null) ...[
                const SizedBox(width: 10),
                Text(
                  '${now.round()}%',
                  style: AppFonts.sans(size: 20, weight: FontWeight.w600, color: warn ? amber : t.text),
                ),
              ],
              if (warn) ...[const SizedBox(width: 10), const StatusBadge('Hampir penuh', tone: Tone.amber)],
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  side,
                  textAlign: TextAlign.right,
                  style: AppFonts.sans(size: 13, color: _picked == null ? t.textMuted : t.text),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_points.length < 2)
            const Hint('Riwayat belum terkumpul.')
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 40,
                  height: 120,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final g in const [100, 50, 0]) Text('$g%', style: small),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      LayoutBuilder(
                        builder: (context, c) => Semantics(
                          label:
                              '${widget.title}, sekarang ${now == null ? 'tidak diketahui' : '${now.round()}%'}, $side',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (d) => _pick(d.localPosition.dx, c.maxWidth),
                            onHorizontalDragUpdate: (d) => _pick(d.localPosition.dx.clamp(0, c.maxWidth), c.maxWidth),
                            child: CustomPaint(
                              size: Size(c.maxWidth, 120),
                              painter: _ChartPainter(
                                _points,
                                picked: _picked,
                                limit: widget.limit,
                                line: Accent.c500,
                                grid: t.border,
                                amber: amber,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          for (final p in const [0.0, 0.25, 0.5, 0.75])
                            Text(
                              _stamp(_points.first.$1.add(_points.last.$1.difference(_points.first.$1) * p)),
                              style: small,
                            ),
                          Text('Terbaru', style: small),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          if (widget.limit != null && _points.length > 1) ...[
            const SizedBox(height: 6),
            Text('Garis putus-putus: batas peringatan ${widget.limit}%', style: AppFonts.sans(size: 13, color: amber)),
          ],
        ],
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(
    this.points, {
    required this.picked,
    required this.limit,
    required this.line,
    required this.grid,
    required this.amber,
  });

  final Series points;
  final (DateTime, double)? picked;
  final int? limit;
  final Color line;
  final Color grid;
  final Color amber;

  @override
  void paint(Canvas canvas, Size size) {
    // Sejajar dengan tengah tulisan 100%, 50%, dan 0% di kiri.
    const pad = 7.0;
    final from = points.first.$1.millisecondsSinceEpoch;
    final span = math.max(1, points.last.$1.millisecondsSinceEpoch - from);
    double x(DateTime d) => (d.millisecondsSinceEpoch - from) / span * size.width;
    double y(double v) => pad + (size.height - pad * 2) * (1 - v.clamp(0, 100) / 100);
    final g = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final v in const [0.0, 50.0, 100.0]) {
      canvas.drawLine(Offset(0, y(v)), Offset(size.width, y(v)), g);
    }
    final path = Path()..moveTo(x(points.first.$1), y(points.first.$2));
    for (final p in points.skip(1)) {
      path.lineTo(x(p.$1), y(p.$2));
    }
    canvas
      ..drawPath(
        Path.from(path)
          ..lineTo(size.width, y(0))
          ..lineTo(0, y(0))
          ..close(),
        Paint()..color = line.withValues(alpha: 0.1),
      )
      ..drawPath(
        path,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      );
    if (limit != null) {
      final p = Paint()
        ..color = amber
        ..strokeWidth = 1;
      for (var dx = 0.0; dx < size.width; dx += 8) {
        canvas.drawLine(Offset(dx, y(limit! * 1.0)), Offset(math.min(dx + 4, size.width), y(limit! * 1.0)), p);
      }
    }
    if (picked case final p?) {
      canvas
        ..drawLine(Offset(x(p.$1), 0), Offset(x(p.$1), size.height), g)
        ..drawCircle(Offset(x(p.$1), y(p.$2)), 5, Paint()..color = line);
    }
  }

  @override
  bool shouldRepaint(_ChartPainter o) => o.points != points || o.picked != picked || o.line != line;
}
