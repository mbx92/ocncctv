import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/json.dart';
import '../../core/providers.dart';
import '../../widgets/common.dart';

const invoiceLeadDays = 7;
const noticeMinDays = 30;
const tempActiveDays = 3;

const cycleOptions = [SelectOption('monthly', 'Bulanan'), SelectOption('yearly', 'Tahunan')];
const subscriptionPayMethods = [
  SelectOption('transfer', 'Transfer'),
  SelectOption('cash', 'Tunai'),
  SelectOption('other', 'Lainnya'),
];

int cycleMonths(String cycle) => cycle == 'yearly' ? 12 : 1;
int monthlyEquivalent(int amount, String cycle) => cycle == 'yearly' ? (amount / 12).round() : amount;

(String, Tone) subscriptionStatus(String s) => switch (s) {
  'paused' => ('Dijeda', Tone.amber),
  'ended' => ('Berakhir', Tone.gray),
  _ => ('Aktif', Tone.green),
};

(String, Tone) subInvoiceStatus(String s) => switch (s) {
  'paid' => ('Lunas', Tone.green),
  'void' => ('Batal', Tone.gray),
  _ => ('Belum dibayar', Tone.amber),
};

(String, Tone) rateStatus(String s) => switch (s) {
  'scheduled' => ('Terjadwal', Tone.accent),
  'applied' => ('Berlaku', Tone.green),
  'cancelled' => ('Dibatalkan', Tone.gray),
  _ => ('Berakhir', Tone.gray),
};

String rangeText(DateTime? from, DateTime? to) => from == null ? '' : '${dayText(from)} sampai ${dayText(to)}';

extension type SubItem(Json j) {
  int get id => asInt(j['id']);
  String get name => asStr(j['name']);
  String get description => asStr(j['description']);
  int get amount => asInt(j['amount']);
  int get cost => asInt(j['costAmount']);

  /// Salinan untuk formulir.
  Json get draft => {'name': name, 'description': description, 'amount': amount, 'costAmount': cost};
}

/// Status baris: invoice yang belum dibayar mengalahkan status dasar.
typedef SubState = ({String key, String label, Tone tone, int late});

extension type Subscription(Json j) {
  int get id => asInt(j['id']);
  String get name => asStr(j['name']);
  String get customer => asStr(j['customerName']);
  String get contact => asStr(j['customerContact']);
  String get notes => asStr(j['notes']);
  String get status => asStr(j['status']);
  String get cycle => asStr(j['cycle']);
  bool get yearly => cycle == 'yearly';
  String get cycleWord => yearly ? 'tahun' : 'bulan';
  int get amount => asInt(j['amount']);
  int get cost => asInt(j['cost']);
  int get monthly => monthlyEquivalent(amount, cycle);
  int get monthlyCost => monthlyEquivalent(cost, cycle);
  int get periodsBilled => asInt(j['periodsBilled']);
  DateTime get anchor => asDay(j['anchorDate']) ?? today();
  DateTime? get endDate => asDay(j['endDate']);
  DateTime? get nextDueDate => asDay(j['nextDueDate']);
  DateTime? get reviewDate => asDay(asMap(j['review'])['reviewDate']);
  List<SubItem> get items => asMaps(j['items']).cast();

  // Daftar
  String get place => asStr(j['projectName']).isEmpty ? name : asStr(j['projectName']);
  Json get openInvoice => asMap(j['openInvoice']);
  Json get scheduledChange => asMap(j['scheduledChange']);
  ServiceInfo get service => ServiceInfo(asMap(j['service']));
  bool get needsReview => status == 'active' && reviewDate != null && !reviewDate!.isAfter(today());
  DateTime? get dueDate => asDay(openInvoice['dueDate']) ?? (status == 'active' ? nextDueDate : null);

  SubState get state {
    final due = asDay(openInvoice['dueDate']);
    if (due != null) {
      final late = daysBetween(due, today());
      return late > 0
          ? (key: 'late', label: 'Terlambat', tone: Tone.red, late: late)
          : (key: 'invoiced', label: 'Invoice terbit', tone: Tone.amber, late: 0);
    }
    final s = subscriptionStatus(status);
    return (key: status, label: s.$1, tone: s.$2, late: 0);
  }

  // Detail
  Json get project => asMap(j['project']);
  List<SubPeriod> get periods => asMaps(j['periods']).cast();
  List<RateChange> get rateChanges => asMaps(j['rateChanges']).cast();
  RateChange? get scheduled => rateChanges.where((c) => c.status == 'scheduled').firstOrNull;
  List<DateTime> get rateChangeOptions => [for (final d in (j['rateChangeOptions'] as List? ?? const [])) ?asDay(d)];
  List<SubPeriod> get unpaid => periods.where((p) => p.status == 'unpaid').toList();

  /// Invoice terlama yang belum lunas: yang ditagih, dibayar, dan dihitung telatnya.
  SubPeriod? get openPeriod =>
      (unpaid..sort((a, b) {
            final d = (a.dueDate ?? today()).compareTo(b.dueDate ?? today());
            return d != 0 ? d : a.invoiceId - b.invoiceId;
          }))
          .firstOrNull;
}

/// Satu periode yang sudah masuk invoice.
extension type SubPeriod(Json j) {
  int get invoiceId => asInt(j['invoiceId']);
  String get number => asStr(j['invoiceNumber']);
  String get status => asStr(j['invoiceStatus']);
  String get receipt => asStr(j['receiptNumber']);
  int get amount => asInt(j['amount']);
  int get invoiceTotal => asInt(j['invoiceTotal']);
  DateTime? get dueDate => asDay(j['dueDate']);
  DateTime? get paidAt => asDay(j['paidAt']);
  String get range => rangeText(asDay(j['periodStart']), asDay(j['periodEnd']));
  bool get late => status == 'unpaid' && dueDate != null && dueDate!.isBefore(today());
}

extension type RateChange(Json j) {
  int get id => asInt(j['id']);
  String get status => asStr(j['status']);
  int get oldAmount => asInt(j['oldAmount']);
  int get newAmount => asInt(j['newAmount']);
  String get reason => asStr(j['reason']);
  DateTime? get effectiveFrom => asDay(j['effectiveFrom']);
  DateTime? get noticeDate => asDay(j['noticeDate']);
  List<SubItem> get newItems => asMaps(j['newItems']).cast();
}

typedef RateRow = ({RateChange? change, String status, int amount, String range, String note});

/// Riwayat tarif ditutup tarif awal; yang berlaku hanya perubahan terakhir yang sudah diterapkan.
List<RateRow> rateHistory(Subscription s) {
  final list = s.rateChanges;
  final first = list.where((c) => c.status != 'cancelled').lastOrNull;
  final all = <(RateChange?, String, DateTime?, int)>[
    for (final c in list) (c, c.status, c.effectiveFrom, c.newAmount),
    (null, 'initial', s.anchor, first?.oldAmount ?? s.amount),
  ];
  final live = all.indexWhere((c) => c.$2 == 'applied' || c.$2 == 'initial');
  return [
    for (final (i, (c, status, from, amount)) in all.indexed)
      () {
        final fixed = status == 'scheduled' || status == 'cancelled';
        final next = all.take(i).toList().reversed.where((n) => n.$2 != 'cancelled').firstOrNull;
        final start = from == null ? '-' : formatDate(from);
        return (
          change: c,
          status: fixed
              ? status
              : i == live
              ? 'applied'
              : 'ended',
          amount: amount,
          range: status == 'cancelled'
              ? 'Rencananya mulai $start'
              : status == 'scheduled'
              ? 'Mulai $start'
              : next?.$3 != null
              ? '$start sampai ${formatDate(addDays(next!.$3!, -1))}'
              : 'Sejak $start',
          note: joinText([c?.reason, if (c?.noticeDate != null) 'diberitahukan ${dayText(c!.noticeDate)}']),
        );
      }(),
  ];
}

/// Invoice gabungan per klien per jatuh tempo.
extension type SubInvoice(Json j) {
  int get id => asInt(j['id']);
  String get number => asStr(j['number']);
  String get customer => asStr(j['customerName']);
  String get status => asStr(j['status']);
  String get receipt => asStr(j['receiptNumber']);
  int get total => asInt(j['total']);
  bool get overdue => asBool(j['overdue']);
  DateTime? get issueDate => asDay(j['issueDate']);
  DateTime? get dueDate => asDay(j['dueDate']);
  DateTime? get paidAt => asDay(j['paidAt']);
  String get names => asMaps(j['subscriptions']).map((s) => asStr(s['name'])).join(', ');
  String get range => rangeText(asDay(j['periodStart']), asDay(j['periodEnd']));
  (String, Tone) get badge => overdue ? ('Terlambat', Tone.red) : subInvoiceStatus(status);
}

// ---------------------------------------------------------------------------
// Blokir layanan

const blockModes = {
  'traefik': (
    'Lewat Traefik',
    'Domain dibelokkan ke halaman pemberitahuan. Tanpa ubah kode dan tanpa restart aplikasi.',
  ),
  'env': ('Env SUSPENDED', 'Set env SUSPENDED=true lalu restart. Perlu sedikit kode di aplikasi klien.'),
  'stop': ('Hentikan aplikasi', 'Stop aplikasi di Coolify. Tanpa ubah kode, tapi pengunjung melihat pesan error.'),
};

extension type ServiceInfo(Json j) {
  String get key => asStr(j['key']).isEmpty ? 'none' : asStr(j['key']);
  int get lateDays => asInt(j['lateDays']);
  bool get partial => asBool(j['partial']);
  bool get configured => asBool(j['configured']);
  bool get dryRun => asBool(j['dryRun']);
  bool get autoResume => asBool(j['autoResume']);
  bool get graceShown => asBool(j['graceShown']);
  String get suspendedBy => asStr(j['suspendedBy']);
  DateTime get now => asDay(j['today']) ?? today();
  DateTime? get warnOn => asDay(j['warnOn']);
  DateTime? get suspendOn => asDay(j['suspendOn']);
  DateTime? get suspendedOn => asDay(j['suspendedOn']);
  Json? get invoice => j['invoice'] == null ? null : asMap(j['invoice']);
  BlockConfig get config => BlockConfig(asMap(j['config']));
  List<ServiceApp> get apps => asMaps(j['apps']).cast();
  List<Json> get logs => asMaps(j['logs']);
  bool get anySuspended => apps.any((a) => a.suspended);
  bool get anyRunning => apps.any((a) => !a.suspended);
  bool get visible => configured || apps.isNotEmpty;
}

extension type BlockConfig(Json j) {
  bool get enabled => asBool(j['enabled']);
  bool get graceNotice => asBool(j['graceNotice']);
  int get warnDays => asInt(j['warnDays']);
  int get suspendDays => asInt(j['suspendDays']);
  String get mode => blockModes.containsKey(j['mode']) ? asStr(j['mode']) : 'traefik';
  DateTime? get exemptUntil => asDay(j['exemptUntil']);

  Json get body => {
    'enabled': enabled,
    'warnDays': warnDays,
    'suspendDays': suspendDays,
    'mode': mode,
    'exemptUntil': asStr(j['exemptUntil']),
    'graceNotice': graceNotice,
  };
}

extension type ServiceApp(Json j) {
  int get id => asInt(j['id']);
  String get name => asStr(j['name']);
  String get mode => asStr(j['suspendedMode']);
  bool get suspended => mode.isNotEmpty;
  String get live => asStr(j['live']);
  Json? get server => j['server'] == null ? null : asMap(j['server']);
  List<String> get domains {
    final list = [for (final d in (j['domains'] as List? ?? const [])) asStr(d)].where((d) => d.isNotEmpty).toList();
    return list.isNotEmpty ? list : [if (asStr(j['domain']).isNotEmpty) asStr(j['domain'])];
  }

  /// Perubahan rute belum diambil Traefik di servernya.
  bool get pending => j['routeChangedAt'] != null && j['routeAppliedAt'] == null && server != null;

  Uri? get uri =>
      domains.isEmpty ? null : Uri.parse(domains.first.startsWith('http') ? domains.first : 'https://${domains.first}');
}

enum StepTone { done, bad, todo }

typedef BillingStep = ({String label, DateTime? date, String note, StepTone tone});

/// Lima tahap alur tagihan. Tanpa invoice terbuka, memakai jatuh tempo berikutnya.
List<BillingStep> billingSteps(ServiceInfo s, {DateTime? nextDueDate, DateTime? warnedOn}) {
  final inv = s.invoice;
  final due = asDay(inv?['dueDate']) ?? nextDueDate;
  if (due == null) return const [];
  final c = s.config;
  StepTone tone(DateTime? d) => inv != null && d != null && !d.isAfter(s.now) ? StepTone.done : StepTone.todo;
  final issue = asDay(inv?['issueDate']) ?? addDays(due, -invoiceLeadDays);
  final warn = (inv == null ? null : warnedOn) ?? s.warnOn ?? addDays(due, c.warnDays);
  final suspendOn = inv != null
      ? s.suspendOn
      : c.enabled
      ? addDays(due, c.suspendDays)
      : null;
  const off = 'blokir otomatis mati';
  final manual = s.suspendedBy == 'manual';
  return [
    (label: 'Invoice terbit', date: issue, note: '', tone: tone(issue)),
    (label: 'Jatuh tempo', date: due, note: '', tone: tone(due)),
    (
      label: 'Peringatan',
      date: c.enabled ? warn : null,
      note: c.enabled ? '' : off,
      tone: c.enabled ? tone(warn) : StepTone.todo,
    ),
    s.anySuspended
        ? (label: 'Ditangguhkan', date: s.suspendedOn, note: manual ? 'manual' : '', tone: StepTone.bad)
        : (
            label: 'Tangguhkan',
            date: suspendOn,
            note: suspendOn == null
                ? off
                : s.dryRun
                ? 'mode uji'
                : '',
            tone: StepTone.todo,
          ),
    (
      label: s.autoResume && !manual ? 'Aktif lagi otomatis' : 'Aktifkan manual',
      date: null,
      note: 'saat dibayar',
      tone: StepTone.todo,
    ),
  ];
}

// ---------------------------------------------------------------------------
// Pengambilan data

final subscriptionsProvider = FutureProvider.autoDispose<List<Subscription>>(
  (ref) async => asMaps(await ref.watch(apiClientProvider).get<dynamic>('/api/subscriptions')).cast(),
);

final subscriptionInvoicesProvider = FutureProvider.autoDispose<List<SubInvoice>>(
  (ref) async => asMaps(await ref.watch(apiClientProvider).get<dynamic>('/api/subscription-invoices')).cast(),
);

final subscriptionProvider = FutureProvider.autoDispose.family<Subscription, int>(
  (ref, id) async => Subscription(asMap(await ref.watch(apiClientProvider).get<dynamic>('/api/subscriptions/$id'))),
);

/// Status blokir dari database: cepat, tanpa bertanya ke Coolify.
final subscriptionServiceProvider = FutureProvider.autoDispose.family<ServiceInfo, int>(
  (ref, id) async =>
      ServiceInfo(asMap(await ref.watch(apiClientProvider).get<dynamic>('/api/subscriptions/$id/service'))),
);

/// Status yang sama ditambah keadaan sebenarnya di Coolify dan Traefik.
final subscriptionServiceLiveProvider = FutureProvider.autoDispose.family<ServiceInfo, int>(
  (ref, id) async => ServiceInfo(
    asMap(await ref.watch(apiClientProvider).get<dynamic>('/api/subscriptions/$id/service', query: {'live': 1})),
  ),
);
