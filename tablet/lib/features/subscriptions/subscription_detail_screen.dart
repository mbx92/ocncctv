import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/json.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart';
import '../../widgets/common.dart';
import '../../widgets/row_menu.dart';
import '../access/access_data.dart' show waNumber, whatsappUri;
import '../auth/auth.dart';
import '../rab/rab_share.dart' show openOrWarn;
import '../system/document_share.dart';
import '../system/system_work_tabs.dart' show AmountBadge;
import 'subscription_data.dart';
import 'subscription_dialogs.dart';
import 'subscription_service_tab.dart';

/// Detail satu langganan: tagihan, tarif, biaya, dan blokir layanan.
class SubscriptionDetailScreen extends ConsumerStatefulWidget {
  const SubscriptionDetailScreen({super.key, required this.id, this.initialTab});

  final int id;
  final String? initialTab;

  @override
  ConsumerState<SubscriptionDetailScreen> createState() => _SubscriptionDetailScreenState();
}

class _SubscriptionDetailScreenState extends ConsumerState<SubscriptionDetailScreen> {
  late String _tab = widget.initialTab ?? 'ringkasan';
  final _notes = TextEditingController();
  String? _savedNotes;
  final _timers = <Timer>[];

  @override
  void didUpdateWidget(SubscriptionDetailScreen old) {
    super.didUpdateWidget(old);
    final tab = widget.initialTab;
    if (tab != null && tab != old.initialTab) _tab = tab;
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _notes.dispose();
    super.dispose();
  }

  ApiClient get _api => ref.read(apiClientProvider);
  String get _path => '/api/subscriptions/${widget.id}';

  void _refresh() {
    ref.invalidate(subscriptionProvider(widget.id));
    ref.invalidate(subscriptionServiceProvider(widget.id));
    ref.invalidate(subscriptionServiceLiveProvider(widget.id));
    ref.invalidate(subscriptionsProvider);
    ref.invalidate(subscriptionInvoicesProvider);
  }

  Future<bool> _run(Future<void> Function() action, {String? done}) async {
    final ok = await runAction(context, action, done: done);
    if (ok && mounted) _refresh();
    return ok;
  }

  Future<void> _saved(Future<bool?> dialog, String done) async {
    if (await dialog != true || !mounted) return;
    showMessage(context, done);
    _refresh();
  }

  void _edit(Subscription s) => _saved(showEditSubscription(context, ref, s), 'Langganan disimpan');

  void _rate(Subscription s) =>
      _saved(showRateForm(context, ref, s), 'Perubahan tarif dijadwalkan. Kirim surat pemberitahuan ke klien.');

  Future<void> _setStatus(String status, String title, String message, String confirm, String done) async {
    if (!await confirmDialog(
      context,
      title: title,
      message: message,
      confirmText: confirm,
      danger: status == 'ended',
    )) {
      return;
    }
    if (!mounted) return;
    await _run(
      () => _api.put<dynamic>(_path, body: {'status': status, if (status == 'ended') 'endDate': toYmd(today())}),
      done: done,
    );
  }

  Future<void> _remove(Subscription s) async {
    if (!await confirmDialog(
      context,
      title: 'Hapus langganan',
      message: 'Hapus langganan "${s.name}"?',
      confirmText: 'Hapus',
      danger: true,
    )) {
      return;
    }
    if (!mounted || !await runAction(context, () => _api.delete<dynamic>(_path)) || !mounted) return;
    ref.invalidate(subscriptionsProvider);
    context.go('/subscriptions');
  }

  Future<void> _billNow() async {
    Json r = const {};
    final ok = await _run(() async {
      r = asMap(
        await _api.post<dynamic>(
          '/api/subscriptions/bill-now',
          body: {
            'subscriptionIds': [widget.id],
          },
        ),
      );
    });
    if (!ok || !mounted) return;
    final created = (r['created'] as List? ?? const []).join(', ');
    showMessage(
      context,
      asInt(r['lines']) == 0
          ? 'Belum ada periode yang jatuh tempo dalam 7 hari.'
          : created.isEmpty
          ? 'Tagihan disiapkan, digabung ke invoice klien.'
          : 'Tagihan disiapkan: $created',
    );
  }

  Future<void> _share(Subscription s, SubPeriod p, {bool receipt = false, bool open = false}) => shareDocument(
    context,
    ref,
    '/api/subscription-invoices/${p.invoiceId}/share',
    title: '${receipt ? 'Kwitansi' : 'Invoice'} ${p.number}',
    body: {'kind': receipt ? 'receipt' : 'invoice'},
    contact: s.contact,
    open: open,
  );

  Future<void> _notice(Subscription s, RateChange c, {bool open = false}) => shareDocument(
    context,
    ref,
    '/api/subscription-rate-changes/${c.id}/share',
    title: 'Pemberitahuan perubahan tarif ${s.name}',
    contact: s.contact,
    open: open,
  );

  Future<void> _cancelRate(RateChange c) async {
    if (!await confirmDialog(
      context,
      title: 'Batalkan perubahan tarif',
      message: 'Batalkan perubahan tarif terjadwal ini?',
      confirmText: 'Ya, batalkan',
      danger: true,
    )) {
      return;
    }
    if (mounted) await _run(() => _api.delete<dynamic>('/api/subscription-rate-changes/${c.id}'));
  }

  Future<void> _pay(Subscription s, SubPeriod p, {required bool suspended}) async {
    final receipt = await showSubscriptionPay(
      context,
      ref,
      id: p.invoiceId,
      number: p.number,
      customer: s.customer,
      total: p.invoiceTotal,
    );
    if (receipt == null || !mounted) return;
    showMessage(context, 'Lunas, kwitansi $receipt');
    _refresh();
    // Layanan yang ditangguhkan dibuka di latar belakang, jadi cek lagi sebentar.
    if (suspended) {
      for (final ms in const [1500, 5000]) {
        _timers.add(Timer(Duration(milliseconds: ms), _refresh));
      }
    }
  }

  static int _late(SubPeriod? p) {
    if (p?.dueDate == null) return 0;
    final d = daysBetween(p!.dueDate!, today());
    return d > 0 ? d : 0;
  }

  /// Pesan penagihan ke WhatsApp klien.
  void _remind(Subscription s, SubPeriod p, ServiceInfo? sv) {
    var next = 'Mohon segera diselesaikan.';
    if (sv?.anySuspended ?? false) {
      next = 'Layanan sementara ditangguhkan dan akan aktif kembali setelah pembayaran kami terima.';
    } else if (sv != null && sv.apps.isNotEmpty && sv.suspendOn != null && !sv.dryRun) {
      next = 'Bila belum dibayar, layanan akan ditangguhkan sementara pada ${formatDate(sv.suspendOn!)}.';
    }
    final when = _late(p) > 0 ? 'sudah melewati jatuh tempo' : 'jatuh tempo pada';
    openOrWarn(
      context,
      ref,
      whatsappUri(
        s.contact,
        'Halo ${s.customer}, invoice ${p.number} sebesar ${formatIDR(p.invoiceTotal)} untuk ${s.name} '
        '$when ${p.dueDate == null ? '' : formatDate(p.dueDate!)}. $next Terima kasih.',
      ),
      'WhatsApp',
    );
  }

  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(subscriptionProvider(widget.id));
    final sv = ref.watch(subscriptionServiceProvider(widget.id)).value;
    if (!async.hasValue) {
      final missing = async.error is ApiException && (async.error! as ApiException).statusCode == 404;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(title: 'Langganan', back: 'Langganan', onBack: () => context.go('/subscriptions')),
          Expanded(
            child: missing
                ? const NotFoundView()
                : async.hasError
                ? ErrorView(error: async.error!, onRetry: _refresh)
                : const LoadingView(),
          ),
        ],
      );
    }
    final s = async.requireValue;
    if (_savedNotes != s.notes) {
      _savedNotes = s.notes;
      _notes.text = s.notes;
    }
    final open = s.openPeriod;
    final late = _late(open);
    final suspended = sv?.anySuspended ?? false;
    TabItem<String> item(String id, String label, [int count = 0]) =>
        TabItem(id, label, count: count > 0 ? count : null, key: Key('sub-tab-$id'));
    final tabs = [
      item('ringkasan', 'Ringkasan'),
      item('invoice', 'Invoice', s.periods.length),
      item('tarif', 'Riwayat tarif'),
      item('biaya', 'Biaya'),
      if (sv?.visible ?? false) item('server', 'Server dan blokir'),
      item('catatan', 'Catatan'),
    ];
    final tab = tabs.any((t) => t.value == _tab) ? _tab : 'ringkasan';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: s.customer,
          titleKey: const Key('sub-title'),
          back: 'Langganan',
          onBack: () => context.go('/subscriptions'),
          subtitleWidget: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${s.name}, ${s.yearly ? 'tahunan' : 'bulanan'}',
                style: AppFonts.sans(color: context.tokens.textMuted),
              ),
              if (s.status != 'active')
                StatusBadge(subscriptionStatus(s.status).$1, tone: subscriptionStatus(s.status).$2),
              if (late > 0)
                StatusBadge('Terlambat $late hari', tone: Tone.red)
              else if (s.status == 'active' && !suspended)
                const StatusBadge('Aktif', tone: Tone.green),
              if (suspended)
                const StatusBadge('Aplikasi ditangguhkan', tone: Tone.amber)
              else if (sv?.key == 'exempt')
                StatusBadge('Tidak diblokir sampai ${dayText(sv!.config.exemptUntil)}', tone: Tone.accent),
            ],
          ),
          actions: _actions(s, sv, open, suspended),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
              children: [
                TabStrip<String>(items: tabs, value: tab, onChanged: (v) => setState(() => _tab = v)),
                const SizedBox(height: 20),
                KeyedSubtree(
                  key: ValueKey('sub-$tab'),
                  child: switch (tab) {
                    'invoice' => _invoices(s, suspended),
                    'tarif' => _rates(s),
                    'biaya' => _costs(s),
                    'server' => SubscriptionServiceTab(
                      s,
                      sv!,
                      onChanged: _refresh,
                      onOpenInvoice: open == null ? null : () => _share(s, open, open: true),
                    ),
                    'catatan' => _notesTab(s),
                    _ => _overview(s, sv, open),
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _actions(Subscription s, ServiceInfo? sv, SubPeriod? open, bool suspended) {
    final admin = ref.watch(authControllerProvider).value?.isAdmin ?? false;
    final phone = waNumber(s.contact) != null;
    final ended = s.status == 'ended';
    return [
      if (open != null) ...[
        if (phone)
          OutlinedButton.icon(
            key: const Key('sub-remind'),
            onPressed: () => _remind(s, open, sv),
            icon: const Icon(HeroiconsOutline.bell),
            label: const Text('Kirim pengingat'),
          )
        else
          OutlinedButton.icon(
            onPressed: () => _share(s, open),
            icon: const Icon(HeroiconsOutline.share),
            label: const Text('Bagikan invoice'),
          ),
        FilledButton.icon(
          key: const Key('sub-pay'),
          onPressed: () => _pay(s, open, suspended: suspended),
          icon: const Icon(HeroiconsOutline.check),
          label: const Text('Tandai lunas'),
        ),
      ] else if (!ended)
        FilledButton.icon(
          onPressed: () => _rate(s),
          icon: const Icon(HeroiconsOutline.arrowTrendingUp),
          label: const Text('Ubah tarif'),
        ),
      RowMenu(outlined: true, tooltip: 'Aksi langganan', [
        if (open != null && phone) MenuAction('Bagikan invoice', () => _share(s, open)),
        MenuAction('Ubah langganan', () => _edit(s)),
        if (!ended && open != null) MenuAction('Ubah tarif', () => _rate(s)),
        if (s.status == 'active') ...[
          MenuAction('Tagih sekarang', _billNow),
          MenuAction(
            'Jeda langganan',
            () => _setStatus(
              'paused',
              'Jeda langganan',
              'Jeda langganan? Tagihan baru tidak dibuat selama dijeda.',
              'Ya, jeda',
              'Langganan dijeda',
            ),
          ),
        ],
        if (s.status == 'paused')
          MenuAction(
            'Lanjutkan langganan',
            () => _setStatus(
              'active',
              'Lanjutkan langganan',
              'Lanjutkan langganan? Periode yang terlewat selama jeda akan ikut ditagih.',
              'Ya, lanjutkan',
              'Langganan aktif lagi',
            ),
          ),
        if (!ended)
          MenuAction(
            'Hentikan langganan',
            () => _setStatus(
              'ended',
              'Akhiri langganan',
              'Akhiri langganan mulai hari ini?',
              'Ya, akhiri',
              'Langganan diakhiri',
            ),
            danger: true,
          ),
        if (admin && s.periodsBilled == 0) MenuAction('Hapus langganan', () => _remove(s), danger: true),
      ]),
    ];
  }

  // -------------------------------------------------------------------------
  // Ringkasan

  /// Item setelah perubahan terjadwal dicocokkan dari namanya.
  List<Widget> _items(Subscription s) {
    final change = s.scheduled;
    final pool = [...?change?.newItems];
    final when = change == null ? '' : dayText(change.effectiveFrom);
    final blue = context.tokens.primaryText;
    return [
      for (final it in s.items)
        () {
          var note = '';
          if (change != null) {
            final i = pool.indexWhere((n) => n.name == it.name);
            final next = i < 0 ? null : pool.removeAt(i).amount;
            if (next == null) {
              note = 'berakhir $when';
            } else if (next != it.amount) {
              note = 'jadi ${formatIDR(next)} mulai $when';
            }
          }
          return ListLine(
            title: it.name,
            subtitle: joinText([it.description, note]),
            subtitleColor: note.isEmpty ? null : blue,
            value: formatIDR(it.amount),
          );
        }(),
      for (final it in pool)
        ListLine(title: it.name, subtitle: 'item baru mulai $when', subtitleColor: blue, value: formatIDR(it.amount)),
    ];
  }

  void _changeItems(Subscription s) => s.periodsBilled > 0 ? _rate(s) : _edit(s);

  Widget _overview(Subscription s, ServiceInfo? sv, SubPeriod? open) {
    final change = s.scheduled;
    final ended = s.status == 'ended';
    final late = _late(open);
    final count = {for (final p in s.unpaid) p.invoiceId}.length;
    final next = s.nextDueDate;
    final bill = open != null
        ? [
            ('Nomor', open.number),
            if (open.dueDate != null) ('Jatuh tempo', formatDate(open.dueDate!)),
            if (late > 0) ('Terlambat', '$late hari'),
            ('Jumlah', formatIDR(open.invoiceTotal)),
            if (count > 1) ('Total $count invoice', formatIDR(s.unpaid.fold<int>(0, (t, p) => t + p.amount))),
          ]
        : [
            if (next != null) ...[
              ('Jatuh tempo', formatDate(next)),
              ('Invoice terbit', formatDate(addDays(next, -invoiceLeadDays))),
              (
                'Jumlah',
                formatIDR(
                  change?.effectiveFrom != null && !change!.effectiveFrom!.isAfter(next) ? change.newAmount : s.amount,
                ),
              ),
            ],
          ];
    final anchor = formatDate(s.anchor);
    final hasApps = sv != null && sv.apps.isNotEmpty;
    final projectId = asInt(s.project['id']);
    final handover = asDay(s.project['handoverAt']);
    return SplitColumns(
      left: [
        Panel(
          title: 'Yang ditagih',
          trailing: ended ? null : LinkAction('Ubah', onTap: () => _changeItems(s)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ..._items(s),
              const SizedBox(height: 8),
              SumRow('Total per ${s.cycleWord}', formatIDR(s.amount), strong: true),
            ],
          ),
        ),
        Panel(
          title: 'Perubahan terjadwal',
          trailing: change == null && !ended ? LinkAction('Jadwalkan', onTap: () => _rate(s)) : null,
          child: change == null
              ? Hint('Tidak ada. Tarif tetap ${formatIDR(s.amount)} per ${s.cycleWord}.')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: CellNote(
                            'Tarif ${change.newAmount >= change.oldAmount ? 'naik' : 'turun'} jadi '
                                '${formatIDR(change.newAmount)}',
                            'Berlaku ${change.effectiveFrom == null ? '-' : formatDate(change.effectiveFrom!)}, '
                                'sekarang ${formatIDR(change.oldAmount)}'
                                '${change.reason.isEmpty ? '' : '. ${change.reason}'}',
                            strong: true,
                          ),
                        ),
                        StatusBadge(rateStatus('scheduled').$1, tone: rateStatus('scheduled').$2),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          key: const Key('rate-notice'),
                          onPressed: () => _notice(s, change),
                          icon: const Icon(HeroiconsOutline.share),
                          label: const Text('Kirim pemberitahuan'),
                        ),
                        OutlinedButton(
                          onPressed: () => _notice(s, change, open: true),
                          child: const Text('Lihat surat'),
                        ),
                        OutlinedButton(
                          onPressed: () => _cancelRate(change),
                          style: OutlinedButton.styleFrom(foregroundColor: dangerText(context)),
                          child: const Text('Batalkan'),
                        ),
                      ],
                    ),
                    if (change.effectiveFrom != null) ...[
                      const SizedBox(height: 12),
                      Hint(
                        'Kirim paling lambat ${formatDate(addDays(change.effectiveFrom!, -noticeMinDays))}, '
                        '$noticeMinDays hari sebelum berlaku.',
                      ),
                    ],
                  ],
                ),
        ),
        Panel(
          title: 'Invoice terakhir',
          trailing: s.periods.isEmpty ? null : LinkAction('Semua', onTap: () => setState(() => _tab = 'invoice')),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (s.periods.isEmpty) Hint(_noInvoice(s)),
              for (final (i, p) in s.periods.take(3).indexed)
                ListLine(
                  title: p.number,
                  subtitle: joinText([p.range, 'tempo ${dayText(p.dueDate)}', _dueNote(p)]),
                  subtitleColor: p.late ? dangerText(context) : null,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AmountBadge(formatIDR(p.amount), _badge(p)),
                      RowMenu(_periodActions(s, p), tooltip: 'Aksi ${p.number}'),
                    ],
                  ),
                  last: i == 2 || i == s.periods.length - 1,
                ),
            ],
          ),
        ),
      ],
      right: [
        NightPanel(
          title: open != null ? 'Tagihan berjalan' : 'Tagihan berikutnya',
          trailing: open == null
              ? null
              : LinkAction('Buka invoice', night: true, onTap: () => _share(s, open, open: true)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (bill.isEmpty) const Hint('Tidak ada tagihan baru.', night: true),
              for (final (k, v) in bill) SumRow(k, v, night: true),
            ],
          ),
        ),
        InfoPanel(
          'Aturan',
          [
            ('Siklus', '${s.yearly ? 'Tahunan' : 'Bulanan'}, dibayar di muka'),
            (
              'Jatuh tempo',
              'Setiap ${s.yearly ? anchor.replaceFirst(RegExp(r' \d{4}$'), '') : 'tanggal ${s.anchor.day}'}',
            ),
            ('Terbit sebelum tempo', '$invoiceLeadDays hari'),
            if (hasApps) ...[
              ('Masa tenggang', '${sv.config.suspendDays} hari'),
              ('Tangguhkan otomatis', sv.config.enabled ? 'Ya' : 'Tidak'),
            ],
          ],
          trailing: hasApps ? LinkAction('Ubah', onTap: () => setState(() => _tab = 'server')) : null,
          footer:
              'Perubahan item dan tarif berlaku mulai periode berikutnya. '
              'Invoice yang sudah terbit tidak berubah.',
        ),
        Panel(
          title: 'Info',
          trailing: LinkAction('Ubah', onTap: () => _edit(s)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SumRow('Kontak', s.contact.isEmpty ? '-' : plainText(s.contact)),
              if (projectId > 0) SumRow('Proyek', asStr(s.project['name'])),
              if (handover != null) SumRow('Serah terima', formatDate(handover)),
              SumRow('Jatuh tempo pertama', anchor),
              if (s.endDate != null) SumRow('Berakhir', formatDate(s.endDate!)),
              if (s.reviewDate != null)
                SumRow(
                  'Tinjau tarif',
                  formatDate(s.reviewDate!),
                  color: s.reviewDate!.isAfter(today()) ? null : noteColor(context, Tone.amber),
                ),
              if (projectId > 0) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => context.go('/system-projects/$projectId'),
                  child: const Text('Buka proyek'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Invoice

  static String _noInvoice(Subscription s) =>
      'Belum ada invoice. Invoice pertama dibuat otomatis 7 hari sebelum ${dayText(s.anchor)}.';

  static (String, Tone) _badge(SubPeriod p) =>
      (subInvoiceStatus(p.status).$1, p.late ? Tone.red : subInvoiceStatus(p.status).$2);

  static String _dueNote(SubPeriod p) => switch (p.status) {
    'paid' => p.paidAt == null ? '' : 'dibayar ${dayText(p.paidAt)}',
    'void' => '',
    _ when p.dueDate == null => '',
    _ => p.late ? 'telat ${daysBetween(p.dueDate!, today())} hari' : relativeDay(p.dueDate!),
  };

  List<MenuAction> _periodActions(Subscription s, SubPeriod p) => [
    if (p.status != 'void') ...[
      MenuAction('Buka invoice', () => _share(s, p, open: true)),
      MenuAction('Bagikan invoice', () => _share(s, p)),
    ],
  ];

  Widget _invoices(Subscription s, bool suspended) {
    if (s.periods.isEmpty) return EmptyPanel(_noInvoice(s));
    final narrow = isNarrow(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTable(
          cols: [
            const Col('Nomor', flex: 4),
            if (!narrow) const Col('Periode', flex: 4),
            const Col('Jatuh tempo', flex: 3),
            if (!narrow) const Col('Status', flex: 3),
            const Col('Jumlah', flex: 3, right: true),
            const Col('', width: 184, right: true),
          ],
          rows: [
            for (final p in s.periods)
              TableLine([
                CellTitle(
                  p.number,
                  subtitle: narrow
                      ? p.range
                      : p.status == 'paid'
                      ? p.receipt
                      : '',
                ),
                if (!narrow) p.range,
                CellNote(dayText(p.dueDate), _dueNote(p), noteColor: p.late ? dangerText(context) : null),
                if (!narrow) ...[
                  StatusBadge(_badge(p).$1, tone: _badge(p).$2),
                  CellMoney(formatIDR(p.amount), strong: true),
                ] else
                  AmountBadge(formatIDR(p.amount), _badge(p)),
                RowActions(
                  label: switch (p.status) {
                    'unpaid' => 'Catat bayar',
                    'paid' => 'Kwitansi',
                    _ => null,
                  },
                  onPressed: () =>
                      p.status == 'paid' ? _share(s, p, receipt: true, open: true) : _pay(s, p, suspended: suspended),
                  tooltip: 'Aksi ${p.number}',
                  menu: _periodActions(s, p),
                ),
              ]),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Expanded(
              child: Hint(
                'Batalkan invoice atau pembayaran lewat halaman Tagihan. Satu invoice bisa berisi beberapa '
                'langganan klien yang sama.',
              ),
            ),
            LinkAction('Buka Tagihan', onTap: () => context.go('/subscriptions?tab=tagihan')),
          ],
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Tarif, biaya, catatan

  Widget _rates(Subscription s) {
    final rows = rateHistory(s);
    return Panel(
      title: 'Riwayat tarif',
      trailing: s.status == 'ended' ? null : LinkAction('Ubah tarif', onTap: () => _rate(s)),
      child: Column(
        children: [
          for (final (i, r) in rows.indexed)
            ListLine(
              title: '${formatIDR(r.amount)} per ${s.cycleWord}',
              subtitle: joinText([r.range, r.note]),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StatusBadge(rateStatus(r.status).$1, tone: rateStatus(r.status).$2),
                  if (r.change case final c? when c.status == 'scheduled' || c.status == 'applied')
                    RowMenu(tooltip: 'Aksi tarif ${formatIDR(r.amount)}', [
                      MenuAction('Lihat surat', () => _notice(s, c, open: true)),
                      if (c.status == 'scheduled') ...[
                        MenuAction('Kirim pemberitahuan', () => _notice(s, c)),
                        MenuAction('Batalkan', () => _cancelRate(c), danger: true),
                      ],
                    ])
                  else if (rows.length > 1)
                    const SizedBox(width: 48),
                ],
              ),
              last: i == rows.length - 1,
            ),
        ],
      ),
    );
  }

  Widget _costs(Subscription s) {
    final margin = s.amount - s.cost;
    final received = s.periods.where((p) => p.status == 'paid').fold<int>(0, (t, p) => t + p.amount);
    return SplitColumns(
      left: [
        Panel(
          title: 'Biaya per ${s.cycleWord}',
          trailing: s.status == 'ended' ? null : LinkAction('Ubah', onTap: () => _changeItems(s)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final it in s.items)
                ListLine(
                  title: it.name,
                  subtitle:
                      'tarif ${formatIDR(it.amount)}, ${it.amount < it.cost ? 'rugi' : 'laba'} '
                      '${formatIDR((it.amount - it.cost).abs())}',
                  subtitleColor: it.amount < it.cost ? dangerText(context) : null,
                  value: formatIDR(it.cost),
                ),
              const SizedBox(height: 8),
              const Hint('Biaya hanya perkiraan untuk menghitung laba dan tidak tampil ke klien.'),
            ],
          ),
        ),
      ],
      right: [
        Panel(
          title: 'Hasil per ${s.cycleWord}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SumRow('Tarif', formatIDR(s.amount)),
              SumRow('Biaya', formatIDR(s.cost)),
              SumRow(
                s.amount == 0 ? 'Laba' : 'Laba, margin ${(margin / s.amount * 100).round()}%',
                money(margin),
                color: margin < 0 ? dangerText(context) : null,
              ),
              Divider(height: 20, color: context.tokens.border),
              SumRow('Sudah diterima', formatIDR(received)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _notesTab(Subscription s) => Panel(
    title: 'Catatan internal',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('sub-notes'),
          controller: _notes,
          onChanged: (_) => setState(() {}),
          minLines: 6,
          maxLines: 14,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Kesepakatan khusus, siapa yang dihubungi, jadwal bayar'),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            FilledButton.icon(
              key: const Key('sub-notes-save'),
              onPressed: _notes.text == s.notes
                  ? null
                  : () => _run(() => _api.put<dynamic>(_path, body: {'notes': _notes.text}), done: 'Catatan disimpan'),
              icon: const Icon(HeroiconsOutline.check),
              label: const Text('Simpan'),
            ),
            const SizedBox(width: 16),
            const Expanded(child: Hint('Tidak tampil di dokumen klien.')),
          ],
        ),
      ],
    ),
  );
}
