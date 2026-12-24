import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/json.dart';
import '../../core/providers.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/row_menu.dart';
import '../../widgets/stage_panel.dart';
import '../access/access_dialogs.dart' show SwitchLine;
import '../auth/auth.dart';
import '../rab/rab_share.dart' show openOrWarn;
import '../system/document_share.dart' show runAction;
import 'subscription_data.dart';
import 'subscription_dialogs.dart';

/// Server dan blokir: alur tagihan, aplikasi yang terhubung, dan pengaturannya.
class SubscriptionServiceTab extends ConsumerStatefulWidget {
  const SubscriptionServiceTab(this.subscription, this.saved, {super.key, required this.onChanged, this.onOpenInvoice});

  final Subscription subscription;

  /// Status dari database, dipakai sampai keadaan di Coolify selesai dibaca.
  final ServiceInfo saved;
  final VoidCallback onChanged;
  final VoidCallback? onOpenInvoice;

  @override
  ConsumerState<SubscriptionServiceTab> createState() => _SubscriptionServiceTabState();
}

class _SubscriptionServiceTabState extends ConsumerState<SubscriptionServiceTab> {
  bool _busy = false;
  bool _allLogs = false;
  int _polls = 0;
  Timer? _timer;
  Json? _seen;

  Subscription get s => widget.subscription;
  ApiClient get _api => ref.read(apiClientProvider);
  String get _base => '/api/subscriptions/${s.id}/service';

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _reload() => ref.invalidate(subscriptionServiceLiveProvider(s.id));

  /// Perubahan rute berlaku dalam beberapa detik: cek ulang sebentar.
  void _poll(ServiceInfo sv) {
    if (identical(_seen, sv.j)) return;
    _seen = sv.j;
    _timer?.cancel();
    if (!sv.apps.any((a) => a.pending)) {
      _polls = 0;
    } else if (_polls < 10) {
      _polls++;
      _timer = Timer(const Duration(seconds: 3), _reload);
    }
  }

  Future<bool> _act(Future<void> Function() action, {String? done}) async {
    setState(() => _busy = true);
    final ok = await runAction(context, action, done: done);
    if (mounted) {
      setState(() => _busy = false);
      widget.onChanged();
    }
    return ok;
  }

  Future<bool> _ask(String title, String message, String confirm, {bool danger = false}) async =>
      await confirmDialog(context, title: title, message: message, confirmText: confirm, danger: danger) && mounted;

  Future<void> _link() async {
    List<Json>? apps;
    setState(() => _busy = true);
    await runAction(context, () async => apps = asMaps(await _api.get<dynamic>('/api/coolify/applications')));
    if (!mounted) return;
    setState(() => _busy = false);
    if (apps == null || await showLinkApp(context, ref, s, apps!) != true || !mounted) return;
    showMessage(context, 'Aplikasi terhubung');
    widget.onChanged();
  }

  Future<void> _unlink(ServiceApp a) async {
    if (!await _ask(
      'Lepas aplikasi',
      'Lepas "${a.name}" dari langganan ini? Aplikasinya tetap berjalan di Coolify, tapi tidak lagi diblokir otomatis.',
      'Ya, lepas',
      danger: true,
    )) {
      return;
    }
    await _act(() => _api.delete<dynamic>('$_base/apps/${a.id}'), done: 'Aplikasi dilepas');
  }

  Future<void> _suspend(ServiceInfo sv) async {
    final names = sv.apps.where((a) => !a.suspended).map((a) => a.name).join(', ');
    if (!await _ask(
      'Tangguhkan sekarang',
      'Tangguhkan $names sekarang? Klien langsung tidak bisa memakainya. Penangguhan manual tidak dibuka '
          'otomatis walau invoice sudah lunas.',
      'Ya, tangguhkan',
      danger: true,
    )) {
      return;
    }
    await _act(() => _api.post<dynamic>('$_base/suspend'), done: 'Layanan ditangguhkan');
  }

  Future<void> _resume(bool temporary) async {
    if (!await _ask(
      'Aktifkan layanan',
      temporary
          ? 'Aktifkan layanan sekarang? Masih ada tagihan belum lunas, jadi layanan tidak diblokir selama '
                '$tempActiveDays hari ke depan saja.'
          : 'Aktifkan layanan sekarang?',
      'Ya, aktifkan',
    )) {
      return;
    }
    DateTime? until;
    final ok = await _act(() async => until = asDay(asMap(await _api.post<dynamic>('$_base/resume'))['until']));
    if (ok && mounted) {
      showMessage(context, until == null ? 'Layanan aktif lagi' : 'Aktif lagi sampai ${formatDate(until!)}');
    }
  }

  Future<void> _config(ServiceInfo sv, Json change, String done) =>
      _act(() => _api.put<dynamic>(_base, body: {...sv.config.body, ...change}), done: done);

  Future<void> _toggle(ServiceInfo sv, bool on) async {
    if (on && sv.invoice != null && sv.lateDays >= sv.config.warnDays) {
      if (!await _ask(
        'Nyalakan blokir otomatis',
        '${asStr(sv.invoice!['number'])} sudah telat ${sv.lateDays} hari, jadi peringatan langsung berjalan'
            '${sv.dryRun ? '' : ' dan layanan bisa ditangguhkan paling cepat besok'}. Nyalakan blokir otomatis?',
        'Ya, nyalakan',
      )) {
        return;
      }
    }
    await _config(sv, {'enabled': on}, on ? 'Blokir otomatis menyala' : 'Blokir otomatis dimatikan');
  }

  Future<void> _exempt(ServiceInfo sv, bool on) async {
    if (!on) return _config(sv, {'exemptUntil': ''}, 'Pengecualian dihapus');
    final d = await showDatePicker(
      context: context,
      helpText: 'Jangan blokir sampai',
      initialDate: addDays(sv.now, tempActiveDays),
      firstDate: sv.now,
      lastDate: addDays(sv.now, 365),
    );
    if (d != null && mounted) await _config(sv, {'exemptUntil': toYmd(d)}, 'Tidak diblokir sampai ${formatDate(d)}');
  }

  // -------------------------------------------------------------------------

  String _statusNote(ServiceInfo sv) {
    switch (sv.key) {
      case 'suspended':
        final since = asTime(s.j['suspendedAt']);
        final domains = sv.apps
            .where((a) => a.mode == 'traefik')
            .fold(0, (n, a) => n + (a.domains.isEmpty ? 1 : a.domains.length));
        final how = domains > 0
            ? 'Traefik membelokkan $domains domain ke halaman pemberitahuan, aplikasinya tetap berjalan.'
            : sv.apps.any((a) => a.mode == 'stop')
            ? 'Aplikasinya dihentikan di Coolify.'
            : 'Aplikasinya diberi env SUSPENDED di Coolify.';
        final overdue = {
          for (final p in s.periods)
            if (p.late) p.invoiceId,
        }.length;
        final reopen = sv.suspendedBy == 'manual'
            ? 'Ditangguhkan manual, jadi hanya terbuka lewat tombol Aktifkan.'
            : !sv.autoResume
            ? 'Aktif lagi otomatis dimatikan di Pengaturan, jadi buka lewat tombol Aktifkan.'
            : 'Terbuka lagi otomatis setelah '
                  '${overdue > 1 ? '$overdue invoice yang telat lunas' : 'invoice ditandai lunas'}.';
        return '${sv.partial ? 'Sebagian aplikasi' : 'Layanan'} ditangguhkan sejak '
            '${since != null ? dayTimeText(since) : dayText(sv.suspendedOn)}. $how $reopen';
      case 'warning':
        final next = sv.dryRun
            ? 'Mode uji menyala, jadi aplikasi tidak akan benar-benar ditangguhkan.'
            : sv.suspendOn != null
            ? 'Layanan ditangguhkan otomatis ${formatDate(sv.suspendOn!)} kalau belum lunas.'
            : '';
        final grace = sv.graceShown ? ' Pengunjung situs melihat halaman masa tenggang sekali sehari.' : '';
        return '$next$grace'.trim();
      case 'exempt':
        return 'Tidak diblokir sampai ${dayText(sv.config.exemptUntil)}. Setelah tanggal itu sistem mengecek lagi.';
    }
    return '';
  }

  Widget _flow(ServiceInfo sv, List<BillingStep> flow) {
    final inv = sv.invoice;
    final last = flow.lastIndexWhere((t) => t.tone != StepTone.todo);
    String text(BillingStep t) => joinText([dayText(t.date), t.note]);
    final due = asDay(inv?['dueDate']) ?? s.nextDueDate;
    final left = due == null ? null : daysBetween(sv.now, due);
    final late = sv.lateDays;
    return StagePanel(
      steps: [
        for (final t in flow)
          (
            label: t.label,
            note: text(t),
            state: switch (t.tone) {
              StepTone.done => StageState.done,
              StepTone.bad => StageState.current,
              StepTone.todo => StageState.todo,
            },
            onTap: null,
          ),
      ],
      figures: inv == null
          ? [
              (
                label: 'Tagihan berikutnya',
                value: s.nextDueDate == null ? '-' : formatDate(s.nextDueDate!),
                bad: false,
              ),
              (label: 'Jumlah', value: formatIDR(s.amount), bad: false),
            ]
          : [
              (label: 'Invoice', value: asStr(inv['number']), bad: false),
              (label: 'Jumlah', value: formatIDR(asInt(inv['total'])), bad: false),
              (label: 'Terlambat', value: late > 0 ? '$late hari' : 'Belum', bad: late > 0),
            ],
      // Penuh berarti batas penangguhan sudah tercapai.
      outer: late > 0 && sv.config.suspendDays > 0 ? (late / sv.config.suspendDays).clamp(0, 1).toDouble() : 0,
      ringValue: late > 0 ? '$late' : '${left ?? '-'}',
      ringCaption: late > 0
          ? 'hari telat'
          : left == null
          ? 'tidak ada tagihan'
          : 'hari lagi',
      stageText: last < 0
          ? 'Berikutnya ${flow.first.label.toLowerCase()}, ${text(flow.first)}'
          : 'Tahap ${last + 1} dari ${flow.length}, ${flow[last].label.toLowerCase()}',
    );
  }

  static String _ago(Object? sec) {
    if (sec == null) return 'belum pernah mengambil daftar';
    final n = asInt(sec);
    final t = n < 90
        ? '$n detik'
        : n < 5400
        ? '${(n / 60).round()} menit'
        : '${(n / 3600).round()} jam';
    return 'terakhir mengambil daftar $t lalu';
  }

  String _place(ServiceInfo sv, ServiceApp a) {
    final srv = a.server;
    final server = srv == null
        ? (sv.config.mode == 'traefik' ? 'server belum dipasang' : '')
        : '${asStr(srv['name'])}${switch (asStr(srv['status'])) {
            'ok' => '',
            'down' => ', Traefik terputus',
            _ => ', belum tersambung',
          }}';
    final text = joinText([a.domains.map((d) => d.replaceFirst(RegExp('^https?://'), '')).join(', '), server]);
    return text.isEmpty ? 'tanpa domain' : text;
  }

  (String, bool) _appNote(ServiceApp a) {
    if (asStr(a.j['liveError']).isNotEmpty) return (asStr(a.j['liveError']), true);
    final notice = asMap(a.j['notice']);
    if (notice.isNotEmpty && !a.pending) return (asStr(notice['detail']), !asBool(notice['ok']));
    if (a.live.isNotEmpty) return ('status Coolify ${a.live}', false);
    return (a.pending ? 'Traefik belum mengambil perubahan' : '', false);
  }

  Widget _apps(ServiceInfo sv, bool admin, bool loading) {
    final servers = {
      for (final a in sv.apps)
        if (a.server != null) asInt(a.server!['id']): a.server!,
    }.values;
    return Panel(
      title: 'Aplikasi dan domain',
      badge: sv.dryRun && sv.apps.isNotEmpty ? const StatusBadge('Mode uji', tone: Tone.gray) : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (admin) LinkAction('Hubungkan aplikasi', key: const Key('app-link'), onTap: _busy ? null : _link),
          if (sv.apps.isNotEmpty)
            IconButton(
              tooltip: 'Muat ulang status',
              onPressed: loading ? null : _reload,
              icon: const Icon(HeroiconsOutline.arrowPath, size: 20),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sv.apps.isEmpty)
            const Hint(
              'Belum ada aplikasi terhubung. Hubungkan aplikasi klien di Coolify supaya bisa ditangguhkan '
              'otomatis saat tagihan lewat masa tenggang.',
            ),
          for (final (i, a) in sv.apps.indexed)
            ListLine(
              title: a.name,
              subtitle: joinText([_place(sv, a), _appNote(a).$1]),
              subtitleColor: _appNote(a).$2 ? dangerText(context) : null,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (a.pending)
                    const StatusBadge('Menunggu server', tone: Tone.amber)
                  else if (a.suspended)
                    const StatusBadge('Ditangguhkan', tone: Tone.amber)
                  else
                    const StatusBadge('Berjalan', tone: Tone.green),
                  const SizedBox(width: 12),
                  if (a.uri != null)
                    OutlinedButton(
                      onPressed: () => openOrWarn(context, ref, a.uri!, 'situs'),
                      child: const Text('Buka'),
                    ),
                  if (admin && !a.suspended)
                    RowMenu(tooltip: 'Aksi ${a.name}', [
                      MenuAction('Lepas dari langganan', _busy ? null : () => _unlink(a), danger: true),
                    ]),
                ],
              ),
              last: i == sv.apps.length - 1,
            ),
          if (servers.isNotEmpty) ...[
            const SizedBox(height: 8),
            Hint([for (final x in servers) 'Traefik di ${asStr(x['name'])} ${_ago(x['secondsAgo'])}.'].join(' ')),
          ],
        ],
      ),
    );
  }

  static String _logLabel(String action) => switch (action) {
    'warn' => 'Peringatan',
    'suspend' => 'Ditangguhkan',
    'resume' => 'Aktif lagi',
    'simulate' => 'Simulasi',
    'error' => 'Gagal',
    _ => action,
  };

  Widget _history(ServiceInfo sv) {
    final logs = _allLogs ? sv.logs : sv.logs.take(5).toList();
    return Panel(
      title: 'Riwayat',
      trailing: sv.logs.length > 5
          ? LinkAction(_allLogs ? 'Ringkas' : 'Semua', onTap: () => setState(() => _allLogs = !_allLogs))
          : null,
      child: Column(
        children: [
          for (final (i, l) in logs.indexed)
            ListLine(
              title: _logLabel(asStr(l['action'])),
              subtitle: joinText([
                plainText(asStr(l['detail'])),
                dayTimeText(asTime(l['createdAt'])),
                asStr(l['actor']),
                if (l['appliedSeconds'] != null) 'berlaku dalam ${asInt(l['appliedSeconds'])} detik',
              ]),
              last: i == logs.length - 1,
            ),
        ],
      ),
    );
  }

  Widget _settings(ServiceInfo sv, bool admin) {
    final c = sv.config;
    final can = admin && !_busy;
    final until = c.exemptUntil != null && !c.exemptUntil!.isBefore(sv.now) ? c.exemptUntil : null;
    return Panel(
      title: 'Pengaturan',
      trailing: admin
          ? LinkAction(
              'Ubah',
              key: const Key('block-config'),
              onTap: () async {
                if (await showBlockConfig(context, ref, s, sv) != true || !mounted) return;
                showMessage(context, 'Pengaturan blokir disimpan');
                widget.onChanged();
              },
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchLine(
            switchKey: const Key('block-enabled'),
            title: 'Tangguhkan otomatis',
            text: '${c.suspendDays} hari setelah jatuh tempo',
            value: c.enabled,
            onChanged: can ? (v) => _toggle(sv, v) : null,
          ),
          const SizedBox(height: 16),
          SwitchLine(
            title: 'Halaman peringatan',
            text: 'Tampil sekali sehari mulai ${c.warnDays} hari telat',
            value: c.graceNotice,
            onChanged: can && c.enabled
                ? (v) =>
                      _config(sv, {'graceNotice': v}, v ? 'Halaman peringatan menyala' : 'Halaman peringatan dimatikan')
                : null,
          ),
          const SizedBox(height: 16),
          SwitchLine(
            switchKey: const Key('block-exempt'),
            title: 'Jangan blokir dulu',
            text: until == null ? 'Untuk klien yang sudah janji bayar' : 'Sampai ${formatDate(until)}',
            value: until != null,
            onChanged: can ? (v) => _exempt(sv, v) : null,
          ),
          Divider(height: 28, color: context.tokens.border),
          SumRow('Cara', blockModes[c.mode]!.$1),
          SumRow('Aktif lagi', sv.autoResume ? 'Otomatis saat lunas' : 'Manual'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final live = ref.watch(subscriptionServiceLiveProvider(s.id));
    final sv = live.value ?? widget.saved;
    _poll(sv);
    final admin = ref.watch(authControllerProvider).value?.isAdmin ?? false;
    final flow = billingSteps(
      sv,
      nextDueDate: s.nextDueDate,
      warnedOn: s.j['warnedInvoiceId'] == sv.invoice?['id'] ? asDay(s.j['warnedOn']) : null,
    );
    final note = _statusNote(sv);
    final temporary = sv.invoice != null && sv.lateDays >= sv.config.warnDays;
    final linked = sv.apps.isNotEmpty;
    return SplitColumns.stack([
      if (linked && flow.isNotEmpty) _flow(sv, flow),
      if (note.isNotEmpty)
        Row(
          children: [
            Expanded(child: NoteBox(note, tone: sv.key == 'exempt' ? Tone.accent : Tone.amber)),
            if (sv.invoice != null && widget.onOpenInvoice != null) ...[
              const SizedBox(width: 12),
              OutlinedButton(onPressed: widget.onOpenInvoice, child: const Text('Buka invoice')),
            ],
          ],
        ),
      SplitColumns(
        left: [_apps(sv, admin, live.isLoading), if (sv.logs.isNotEmpty) _history(sv)],
        right: [
          if (linked) ...[
            _settings(sv, admin),
            if (admin && sv.anySuspended) ...[
              FilledButton.icon(
                key: const Key('service-resume'),
                onPressed: _busy ? null : () => _resume(temporary),
                icon: const Icon(HeroiconsOutline.arrowPath),
                label: Text(temporary ? 'Aktifkan sementara' : 'Aktifkan'),
              ),
              if (temporary) const Hint('Invoice masih telat, jadi layanan hanya dibuka $tempActiveDays hari.'),
            ],
            if (admin && sv.anyRunning)
              OutlinedButton.icon(
                key: const Key('service-suspend'),
                onPressed: _busy ? null : () => _suspend(sv),
                style: OutlinedButton.styleFrom(foregroundColor: dangerText(context)),
                icon: const Icon(HeroiconsOutline.pause),
                label: const Text('Tangguhkan sekarang'),
              ),
          ],
        ],
      ),
    ]);
  }
}
