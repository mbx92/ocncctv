import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/json.dart';
import '../../core/providers.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart';
import '../../widgets/common.dart';
import '../../widgets/row_menu.dart';
import '../auth/auth.dart';
import '../system/document_share.dart';
import '../system/system_list_screen.dart' show SystemTabs;
import '../system/system_work_tabs.dart' show AmountBadge;
import 'subscription_data.dart';
import 'subscription_dialogs.dart';

/// Langganan pemeliharaan dan tagihannya.
class SubscriptionListScreen extends ConsumerStatefulWidget {
  const SubscriptionListScreen({super.key, this.initialTab});

  final String? initialTab;

  @override
  ConsumerState<SubscriptionListScreen> createState() => _SubscriptionListScreenState();
}

class _SubscriptionListScreenState extends ConsumerState<SubscriptionListScreen> {
  static final _filters = <(String, String, bool Function(Subscription))>[
    ('all', 'Semua status', (_) => true),
    ('active', 'Aktif', (s) => s.status == 'active'),
    ('invoiced', 'Invoice terbit', (s) => s.state.key == 'invoiced'),
    ('late', 'Terlambat', (s) => s.state.key == 'late'),
    ('suspended', 'Ditangguhkan', (s) => s.service.key == 'suspended'),
    ('scheduled', 'Perubahan terjadwal', (s) => s.scheduledChange.isNotEmpty),
    ('review', 'Perlu review', (s) => s.needsReview),
    ('paused', 'Dijeda', (s) => s.status == 'paused'),
    ('ended', 'Berakhir', (s) => s.status == 'ended'),
  ];

  late bool _bills = widget.initialTab == 'tagihan';
  String _query = '';
  String _filter = 'all';
  String _status = 'all';
  bool _billing = false;

  void _refresh() {
    ref.invalidate(subscriptionsProvider);
    ref.invalidate(subscriptionInvoicesProvider);
  }

  Future<void> _add() async {
    final id = await showNewSubscription(context, ref);
    if (id == null || !mounted) return;
    ref.invalidate(subscriptionsProvider);
    context.go('/subscriptions/$id');
  }

  Future<void> _billNow() async {
    setState(() => _billing = true);
    Json r = const {};
    final ok = await runAction(context, () async {
      r = asMap(
        await ref.read(apiClientProvider).post<dynamic>('/api/subscriptions/bill-now', body: <String, dynamic>{}),
      );
    });
    if (!mounted) return;
    setState(() => _billing = false);
    if (!ok) return;
    final n = asInt(r['invoices']);
    final created = (r['created'] as List? ?? const []).join(', ');
    showMessage(
      context,
      n > 0
          ? '$n invoice disiapkan${created.isEmpty ? '' : ': $created'}'
          : 'Belum ada periode yang jatuh tempo dalam 7 hari.',
    );
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final subs = ref.watch(subscriptionsProvider);
    final bills = ref.watch(subscriptionInvoicesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Langganan',
          subtitle: 'Pemeliharaan, hosting, dan sewa sistem',
          actions: [
            const SystemTabs('/subscriptions'),
            OutlinedButton(
              key: const Key('sub-bill-now'),
              onPressed: _billing ? null : _billNow,
              child: const Text('Buat tagihan sekarang'),
            ),
            FilledButton.icon(
              key: const Key('sub-new'),
              onPressed: _add,
              icon: const Icon(HeroiconsOutline.plus),
              label: const Text('Tambah langganan'),
            ),
          ],
        ),
        Expanded(
          child: subs.hasValue && bills.hasValue
              ? _content(subs.requireValue, bills.requireValue)
              : subs.hasError || bills.hasError
              ? ErrorView(error: subs.error ?? bills.error!, onRetry: _refresh)
              : const LoadingView(),
        ),
      ],
    );
  }

  static int _sum(Iterable<SubInvoice> l) => l.fold(0, (s, i) => s + i.total);

  List<Stat> _billStats(List<SubInvoice> all) {
    final now = today();
    final unpaid = all.where((i) => i.status == 'unpaid').toList();
    final late = unpaid.where((i) => i.overdue).toList();
    final due = unpaid
        .where((i) => !i.overdue && i.dueDate != null && !i.dueDate!.isAfter(addDays(now, invoiceLeadDays)))
        .toList();
    final paid = all
        .where((i) => i.status == 'paid' && i.paidAt?.year == now.year && i.paidAt?.month == now.month)
        .toList();
    Stat stat(String label, List<SubInvoice> l, {String? note, Tone? tone}) => Stat(
      label,
      formatIDR(_sum(l)),
      note: l.isEmpty ? 'tidak ada' : note ?? '${l.length} invoice',
      noteTone: l.isEmpty ? null : tone,
    );
    final clients = {for (final i in late) i.customer.toLowerCase()}.length;
    final days = late.fold(0, (m, i) {
      final d = daysBetween(i.dueDate ?? now, now);
      return d > m ? d : m;
    });
    return [
      stat('Belum dibayar', unpaid),
      stat('Terlambat', late, note: '$clients klien, $days hari', tone: Tone.red),
      stat('Jatuh tempo 7 hari', due),
      stat('Dibayar bulan ini', paid, tone: Tone.green),
    ];
  }

  List<Stat> _subStats(List<Subscription> all, List<Stat> bills) {
    final active = all.where((s) => s.status == 'active').toList();
    final monthly = active.fold(0, (t, s) => t + s.monthly);
    final cost = active.fold(0, (t, s) => t + s.monthlyCost);
    final yearly = active.where((s) => s.yearly).length;
    final paused = all.where((s) => s.status == 'paused').length;
    final mix = joinText([if (yearly > 0) '$yearly tahunan', if (paused > 0) '$paused dijeda']);
    return [
      Stat('Pendapatan bulanan', formatIDR(monthly), note: 'laba ${money(monthly - cost)}'),
      Stat('Aktif', '${active.length} langganan', note: mix.isEmpty ? 'semua bulanan' : mix),
      bills[2],
      bills[1],
    ];
  }

  Widget _content(List<Subscription> subs, List<SubInvoice> bills) {
    final billStats = _billStats(bills);
    final reviews = subs.where((s) => s.needsReview).length;
    final tabs = TabStrip<bool>(
      value: _bills,
      onChanged: (v) => setState(() => _bills = v),
      items: [
        TabItem(false, 'Langganan', count: subs.length, key: const Key('sub-tab-list')),
        TabItem(true, 'Tagihan', count: bills.length, key: const Key('sub-tab-bills')),
      ],
    );
    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
        children: [
          StatStrip(_bills ? billStats : _subStats(subs, billStats), perRow: isNarrow(context) ? 2 : 4),
          const SizedBox(height: 20),
          if (!_bills && reviews > 0) ...[
            Row(
              children: [
                Expanded(
                  child: NoteBox(
                    '$reviews langganan mendekati ulang tahun kontrak. Tinjau tarifnya sekarang supaya surat '
                    'pemberitahuan terkirim 30 hari sebelum berlaku.',
                    tone: Tone.amber,
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton(onPressed: () => setState(() => _filter = 'review'), child: const Text('Tinjau')),
              ],
            ),
            const SizedBox(height: 20),
          ],
          ToolRow(
            leading: tabs,
            tools: [
              if (!_bills)
                (
                  width: 190,
                  child: AppSelect<String>(
                    key: const Key('sub-filter'),
                    value: _filter,
                    onChanged: (v) => setState(() => _filter = v ?? 'all'),
                    options: [
                      for (final (id, label, test) in _filters)
                        if (id == 'all' || id == 'active' || id == _filter || subs.any(test))
                          SelectOption(id, label, subtitle: '${subs.where(test).length} langganan'),
                    ],
                  ),
                ),
              (
                width: 220,
                child: SearchBox(
                  key: ValueKey('sub-search-$_bills'),
                  hint: _bills ? 'Klien atau invoice' : 'Klien atau sistem',
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_bills) ..._billRows(bills) else ..._subRows(subs),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Langganan

  static String _services(Subscription s) {
    final names = [for (final i in s.items) i.name];
    return names.length > 2 ? '${names.take(2).join(', ')}, ${names.length - 2} lagi' : names.join(', ');
  }

  static String _dueNote(Subscription s) {
    final late = s.state.late;
    if (late > 0) {
      final n = asInt(s.openInvoice['count']);
      return 'telat $late hari${n > 1 ? ', $n invoice' : ''}';
    }
    if (s.dueDate != null) return relativeDay(s.dueDate!);
    return s.status == 'paused' ? 'dijeda' : '';
  }

  static (String, String) _app(ServiceInfo sv) => switch (sv.key) {
    'suspended' => ('Ditangguhkan', '${sv.partial ? 'sebagian, ' : ''}sejak ${dayText(sv.suspendedOn)}'),
    'exempt' => ('Dikecualikan', 'sampai ${dayText(sv.config.exemptUntil)}'),
    'warning' => ('Peringatan', sv.suspendOn == null ? '' : 'ditangguhkan ${dayText(sv.suspendOn)}'),
    'active' => ('Berjalan', sv.config.enabled ? '' : 'tanpa blokir'),
    _ => ('-', ''),
  };

  List<Widget> _subRows(List<Subscription> subs) {
    final q = _query.trim().toLowerCase();
    final test = _filters.firstWhere((f) => f.$1 == _filter).$3;
    final far = DateTime(9999);
    final rows =
        subs
            .where(test)
            .where((s) => '${s.name} ${s.customer} ${s.place} ${s.items.map((i) => i.name)}'.toLowerCase().contains(q))
            .toList()
          ..sort((a, b) => (a.dueDate ?? far).compareTo(b.dueDate ?? far));
    final narrow = isNarrow(context);
    final apps = subs.any((s) => s.service.key != 'none');
    return [
      if (rows.isEmpty)
        Panel(
          child: EmptyState(
            icon: HeroiconsOutline.arrowPath,
            title: subs.isEmpty ? 'Belum ada langganan' : 'Tidak ada langganan yang cocok',
            text: subs.isEmpty
                ? 'Langganan dibuat saat serah terima proyek sistem, atau tambah manual.'
                : 'Coba kata lain atau status lain.',
          ),
        )
      else
        AppTable(
          cols: [
            const Col('Klien', flex: 4),
            if (!narrow) ...[const Col('Layanan', flex: 4), const Col('Siklus', flex: 2)],
            const Col('Jatuh tempo', flex: 3),
            if (apps) const Col('Aplikasi', flex: 3),
            if (!narrow) const Col('Status', flex: 3),
            const Col('Tarif', flex: 3, right: true),
          ],
          rows: [
            for (final s in rows)
              TableLine(key: Key('sub-${s.id}'), onTap: () => context.go('/subscriptions/${s.id}'), [
                CellTitle(s.customer, subtitle: s.place),
                if (!narrow) ...[_services(s), s.yearly ? 'Tahunan' : 'Bulanan'],
                CellNote(dayText(s.dueDate), _dueNote(s), noteColor: s.state.late > 0 ? dangerText(context) : null),
                if (apps) CellNote(_app(s.service).$1, _app(s.service).$2),
                if (!narrow) ...[
                  StatusBadge(s.state.label, tone: s.state.tone),
                  CellNote(
                    formatIDR(s.amount),
                    s.scheduledChange.isEmpty
                        ? ''
                        : 'jadi ${formatIDR(asInt(s.scheduledChange['newAmount']))} '
                              'mulai ${dayText(asDay(s.scheduledChange['effectiveFrom']))}',
                    noteColor: context.tokens.primaryText,
                    strong: true,
                    right: true,
                  ),
                ] else
                  AmountBadge(formatIDR(s.amount), (s.state.label, s.state.tone)),
              ]),
          ],
        ),
      const SizedBox(height: 12),
      const Hint(
        'Invoice dibuat otomatis 7 hari sebelum jatuh tempo dan digabung per klien. '
        'Pengingat dikirim 3 hari sebelum dan 1 hari sesudah jatuh tempo.',
      ),
    ];
  }

  // -------------------------------------------------------------------------
  // Tagihan

  Future<void> _pay(SubInvoice i) async {
    final receipt = await showSubscriptionPay(
      context,
      ref,
      id: i.id,
      number: i.number,
      customer: i.customer,
      total: i.total,
    );
    if (receipt == null || !mounted) return;
    showMessage(context, 'Lunas, kwitansi $receipt');
    _refresh();
  }

  Future<void> _share(SubInvoice i, {bool receipt = false, bool open = false}) => shareDocument(
    context,
    ref,
    '/api/subscription-invoices/${i.id}/share',
    title: receipt ? 'Kwitansi ${i.receipt}' : 'Invoice ${i.number}',
    body: {'kind': receipt ? 'receipt' : 'invoice'},
    contact: _contact(i),
    open: open,
  );

  /// Invoice tidak membawa kontak; diambil dari langganan klien yang sama.
  String _contact(SubInvoice i) =>
      (ref.read(subscriptionsProvider).value ?? const [])
          .where((s) => s.customer.toLowerCase() == i.customer.toLowerCase() && s.contact.isNotEmpty)
          .firstOrNull
          ?.contact ??
      '';

  Future<void> _post(SubInvoice i, String path, String title, String message, String done) async {
    if (!await confirmDialog(context, title: title, message: message, confirmText: 'Ya, batalkan', danger: true))
      return;
    if (!mounted) return;
    final ok = await runAction(
      context,
      () => ref.read(apiClientProvider).post<dynamic>('/api/subscription-invoices/${i.id}/$path'),
      done: done,
    );
    if (ok) _refresh();
  }

  static String _billNote(SubInvoice i) => switch (i.status) {
    'void' => 'dibatalkan',
    'paid' => i.paidAt == null ? '' : 'dibayar ${dayText(i.paidAt)}',
    _ when i.dueDate == null => '',
    _ => i.overdue ? 'telat ${daysBetween(i.dueDate!, today())} hari' : relativeDay(i.dueDate!),
  };

  List<Widget> _billRows(List<SubInvoice> all) {
    final q = _query.trim().toLowerCase();
    final far = DateTime(9999);
    final rows =
        all
            .where((i) => _status == 'all' || i.status == _status)
            .where((i) => '${i.number} ${i.customer} ${i.receipt} ${i.names}'.toLowerCase().contains(q))
            .toList()
          ..sort((a, b) {
            // Yang belum dibayar di atas mulai dari yang paling lama, sisanya terbaru dulu.
            final ua = a.status == 'unpaid', ub = b.status == 'unpaid';
            if (ua != ub) return ua ? -1 : 1;
            final d = (a.dueDate ?? far).compareTo(b.dueDate ?? far);
            return d != 0 ? (ua ? d : -d) : b.id - a.id;
          });
    final narrow = isNarrow(context);
    final admin = ref.watch(authControllerProvider).value?.isAdmin ?? false;
    return [
      TabStrip<String>(
        value: _status,
        onChanged: (v) => setState(() => _status = v),
        items: [
          for (final (id, label) in const [
            ('all', 'Semua'),
            ('unpaid', 'Belum dibayar'),
            ('paid', 'Lunas'),
            ('void', 'Batal'),
          ])
            TabItem(id, label, count: id == 'all' ? all.length : all.where((i) => i.status == id).length),
        ],
      ),
      const SizedBox(height: 16),
      if (rows.isEmpty)
        EmptyPanel(all.isEmpty ? 'Belum ada tagihan.' : 'Tidak ada tagihan yang cocok.')
      else
        AppTable(
          cols: [
            const Col('Invoice', flex: 4),
            if (!narrow) const Col('Klien dan layanan', flex: 5),
            const Col('Jatuh tempo', flex: 3),
            if (!narrow) const Col('Status', flex: 3),
            const Col('Jumlah', flex: 3, right: true),
            const Col('', width: 184, right: true),
          ],
          rows: [
            for (final i in rows)
              TableLine(key: Key('bill-${i.id}'), [
                CellTitle(i.number, subtitle: narrow ? i.customer : 'terbit ${dayText(i.issueDate)}'),
                if (!narrow) CellNote(i.customer, joinText([i.names, i.range])),
                CellNote(dayText(i.dueDate), _billNote(i), noteColor: i.overdue ? dangerText(context) : null),
                if (!narrow) ...[
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StatusBadge(i.badge.$1, tone: i.badge.$2),
                      if (i.status == 'paid' && i.receipt.isNotEmpty) ...[const SizedBox(height: 4), Hint(i.receipt)],
                    ],
                  ),
                  CellMoney(formatIDR(i.total), strong: true),
                ] else
                  AmountBadge(formatIDR(i.total), i.badge),
                RowActions(
                  buttonKey: Key('bill-pay-${i.id}'),
                  label: switch (i.status) {
                    'unpaid' => 'Catat bayar',
                    'paid' => 'Kwitansi',
                    _ => null,
                  },
                  onPressed: () => i.status == 'paid' ? _share(i, receipt: true, open: true) : _pay(i),
                  tooltip: 'Aksi ${i.number}',
                  menu: [
                    if (i.status != 'void') ...[
                      MenuAction('Buka invoice', () => _share(i, open: true)),
                      MenuAction('Bagikan invoice', () => _share(i)),
                    ],
                    if (i.status == 'paid') ...[
                      MenuAction('Bagikan kwitansi', () => _share(i, receipt: true)),
                      if (admin)
                        MenuAction(
                          'Batalkan pembayaran',
                          () => _post(
                            i,
                            'unpay',
                            'Batalkan pembayaran',
                            'Batalkan pembayaran ${i.number}? Nomor kwitansi tetap dicadangkan.',
                            'Pembayaran dibatalkan',
                          ),
                          danger: true,
                        ),
                    ],
                    if (i.status == 'unpaid')
                      MenuAction(
                        'Batalkan invoice',
                        () => _post(
                          i,
                          'void',
                          'Batalkan invoice',
                          'Batalkan invoice ${i.number}? Periodenya tidak akan ditagih ulang otomatis.',
                          'Invoice dibatalkan',
                        ),
                        danger: true,
                      ),
                  ],
                ),
              ]),
          ],
        ),
    ];
  }
}
