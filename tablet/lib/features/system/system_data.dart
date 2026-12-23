import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/json.dart';
import '../../core/providers.dart';
import '../../widgets/common.dart' show SelectOption, Tone;
import '../subscriptions/subscription_data.dart' show cycleMonths, monthlyEquivalent;

// ---------------------------------------------------------------------------
// Tahap dan status

typedef Stage = ({String value, String label});

const saleStages = <Stage>[
  (value: 'prospect', label: 'Prospek'),
  (value: 'quote', label: 'Penawaran'),
  (value: 'deal', label: 'Deal'),
  (value: 'development', label: 'Pengembangan'),
  (value: 'uat', label: 'UAT'),
  (value: 'handover', label: 'Serah terima'),
  (value: 'maintenance', label: 'Pemeliharaan'),
];
const investmentStages = <Stage>[
  (value: 'prospect', label: 'Perencanaan'),
  (value: 'development', label: 'Pengembangan'),
  (value: 'uat', label: 'UAT'),
  (value: 'handover', label: 'Serah terima'),
  (value: 'maintenance', label: 'Berjalan di partner'),
];
const closedStages = <Stage>[(value: 'lost', label: 'Kalah'), (value: 'cancelled', label: 'Batal')];

String stageLabel(String value, {bool investment = false}) => [
  if (investment) ...investmentStages,
  ...saleStages,
  ...closedStages,
].firstWhere((s) => s.value == value, orElse: () => (value: value, label: value)).label;

Tone stageTone(String value) => switch (value) {
  'quote' => Tone.amber,
  'deal' || 'maintenance' => Tone.green,
  'development' || 'uat' => Tone.accent,
  'handover' => Tone.violet,
  'lost' => Tone.red,
  _ => Tone.gray,
};

(String, Tone) quoteStatus(String v) => switch (v) {
  'draft' => ('Draf', Tone.gray),
  'sent' => ('Terkirim', Tone.amber),
  'approved' => ('Disetujui', Tone.green),
  'replaced' => ('Diganti', Tone.gray),
  'rejected' => ('Ditolak', Tone.red),
  _ => (v, Tone.gray),
};

(String, Tone) paymentStatus(String v) => switch (v) {
  'invoiced' => ('Ditagihkan', Tone.amber),
  'paid' => ('Lunas', Tone.green),
  _ => ('Rencana', Tone.gray),
};

(String, Tone) changeStatus(String v) => switch (v) {
  'approved' => ('Disetujui', Tone.accent),
  'rejected' => ('Ditolak', Tone.red),
  'done' => ('Selesai', Tone.green),
  _ => ('Diajukan', Tone.amber),
};

(String, Tone) moduleState(int progress) => progress >= 100
    ? ('Selesai', Tone.green)
    : progress > 0
    ? ('$progress%', Tone.accent)
    : ('Belum', Tone.gray);

const documentKinds = [
  SelectOption('contract', 'Kontrak / SPK'),
  SelectOption('spec', 'Spesifikasi / kebutuhan'),
  SelectOption('design', 'Desain'),
  SelectOption('uat', 'Berita acara UAT'),
  SelectOption('bast', 'BAST'),
  SelectOption('other', 'Lainnya'),
];

const returnKinds = [
  SelectOption('profit_share', 'Bagi hasil'),
  SelectOption('fixed', 'Setoran tetap'),
  SelectOption('dividend', 'Dividen'),
  SelectOption('buyout', 'Beli putus'),
  SelectOption('other', 'Lainnya'),
];

/// Label dari daftar pilihan; yang tidak dikenal menjadi "Lainnya".
String optionLabel(List<SelectOption<String>> list, String value) =>
    list.firstWhere((o) => o.value == value, orElse: () => list.last).label;

String daysText(num n) => '${decimal(n)} hari';
String cycleWord(String cycle) => cycle == 'yearly' ? 'tahun' : 'bulan';

// ---------------------------------------------------------------------------
// Daftar proyek

extension type SystemRow(Json j) {
  int get id => asInt(j['id']);
  String get name => asStr(j['name']);
  String get customer => asStr(j['customerName']);
  String get stage => asStr(j['stage']);
  bool get isInvestment => j['investment'] != null;
  bool get isClosed => stage == 'lost' || stage == 'cancelled';
  Json get _inv => asMap(j['investment']);
  Json? get _contract => j['contract'] == null ? null : asMap(j['contract']);
  Json? get _quote => j['latestQuote'] == null ? null : asMap(j['latestQuote']);
  String get stageName => stageLabel(stage, investment: isInvestment);
  bool get hasContract => _contract != null;
  int get outstanding => asInt(_contract?['invoicedOutstanding']);
  bool get overdue => asInt(_contract?['overdue']) > 0;
  int get remaining => asInt(_contract?['remaining']);
  bool get paidBack => asBool(_inv['paidBack']);

  int get value => isInvestment
      ? asInt(_inv['cashInvested'])
      : _contract != null
      ? asInt(_contract!['value'])
      : asInt(_quote?['total'] ?? j['estimatedValue']);

  String get valueNote {
    if (isInvestment) return 'modal kas';
    if (_contract != null) {
      final cr = asInt(_contract!['crTotal']);
      return cr > 0 ? 'kontrak, termasuk CR ${formatIDR(cr)}' : 'kontrak';
    }
    if (_quote != null) return 'penawaran versi ${asInt(_quote!['version'])}';
    return asInt(j['estimatedValue']) > 0 ? 'perkiraan' : '';
  }

  int get monthly {
    if (j['subscription'] != null) return asInt(asMap(j['subscription'])['monthlyRecurring']);
    return monthlyEquivalent(asInt(_quote?['recurringTotal']), asStr(_quote?['recurringCycle']));
  }

  /// Bagian yang sudah dibayar klien atau kembali dari partner; null sebelum kontrak.
  ({double percent, String text, String note})? get progress {
    if (isInvestment) {
      final p = asNum(_inv['paybackPercent']);
      return (
        percent: p,
        text: paidBack ? 'Balik modal' : formatIDR(asInt(_inv['returned'])),
        note: '${decimal(p, digits: 1)}% kembali',
      );
    }
    if (_contract == null) return null;
    final p = asNum(_contract!['paidPercent']);
    return (
      percent: p,
      text: p >= 100 ? 'Lunas' : formatIDR(asInt(_contract!['paid'])),
      note: '${decimal(p, digits: 1)}%',
    );
  }

  Json? get _next => j['next'] == null ? null : asMap(j['next']);
  String get nextTitle => plainText(asStr(_next?['title']));
  Tone get nextTone => switch (asStr(_next?['tone'])) {
    'red' => Tone.red,
    'amber' => Tone.amber,
    _ => Tone.gray,
  };
  String get nextSub {
    final raw = asStr(_next?['sub']);
    var s = raw
        .replaceAllMapped(RegExp(r'jatuh tempo (\d{4}-\d{2}-\d{2})'), (m) => 'tempo ${dayText(parseYmd(m[1]))}')
        .replaceAll(' · ', ', ');
    if (RegExp('^[A-Z][a-z]').hasMatch(s)) s = s[0].toLowerCase() + s.substring(1);
    return joinText([s, if (!raw.contains('jatuh tempo')) dayText(asDay(_next?['dueDate']))]);
  }

  bool matches(String q) =>
      q.isEmpty ||
      '$name $customer ${asStr(j['kind'])} ${asStr(_quote?['number'])} ${asStr(j['contractNumber'])}'
          .toLowerCase()
          .contains(q);
}

// ---------------------------------------------------------------------------
// Detail proyek

extension type SystemPayment(Json j) {
  int get id => asInt(j['id']);
  String get label => plainText(asStr(j['label']));
  String get trigger => asStr(j['trigger']);
  double get percent => asNum(j['percent']);
  int get amount => asInt(j['amount']);
  String get status => asStr(j['status']);
  bool get isPaid => status == 'paid';
  DateTime? get dueDate => asDay(j['dueDate']);
  DateTime? get paidAt => asDay(j['paidAt']);
  String get invoice => asStr(j['invoiceNumber']);
  String get receipt => asStr(j['receiptNumber']);
  String get notes => asStr(j['notes']);
  bool get overdue => status == 'invoiced' && dueDate != null && dueDate!.isBefore(today());

  /// Persen ditulis di nama termin, kecuali namanya sudah memuatnya.
  String get title => percent > 0 && !label.contains('%') ? '$label ${decimal(percent)}%' : label;
}

extension type SystemModule(Json j) {
  int get id => asInt(j['id']);
  String get name => plainText(asStr(j['name']));
  String get description => asStr(j['description']);
  int get price => asInt(j['price']);
  double get days => asNum(j['days']);
  int get progress => asInt(j['progress']);
  String get assignee => asStr(j['assignee']);
}

extension type ChangeRequest(Json j) {
  int get id => asInt(j['id']);
  String get code => 'CR-${asInt(j['seq']).toString().padLeft(2, '0')}';
  String get title => asStr(j['title']);
  String get description => asStr(j['description']);
  double get days => asNum(j['days']);
  int get amount => asInt(j['amount']);
  String get status => asStr(j['status']);
  String get requestedBy => asStr(j['requestedBy']);
  DateTime? get createdAt => asDay(j['createdAt']);
  DateTime? get decidedAt => asDay(j['decidedAt']);
}

extension type SystemExpense(Json j) {
  int get id => asInt(j['id']);
  DateTime? get date => asDay(j['date']);
  int get amount => asInt(j['amount']);
  String get category => asStr(j['categoryName'] ?? j['category']);
  String get kind => asStr(j['systemCostKind']);
  String get title => [asStr(j['description']), category, 'Biaya'].firstWhere((s) => s.isNotEmpty);
}

(String, Tone) costKind(String v) =>
    v == 'partner_payout' ? ('Bayar ke rekan', Tone.violet) : ('Pemeliharaan (cadangan)', Tone.amber);

extension type SystemDocument(Json j) {
  int get id => asInt(j['id']);
  String get title => asStr(j['title']);
  String get kind => asStr(j['kind']);
  String get url => asStr(j['url']);
  String get filename => asStr(j['filename']);
  String get meta {
    final size = asInt(j['sizeBytes']);
    final sizeText = size == 0
        ? ''
        : size > 1024 * 1024
        ? '${(size / 1024 / 1024).toStringAsFixed(1).replaceAll('.', ',')} MB'
        : '${(size / 1024).ceil()} KB';
    return joinText([
      dayText(asDay(j['createdAt'])),
      if (filename.isNotEmpty) ...[
        if (filename != title) filename,
        sizeText,
      ] else if (url.isNotEmpty)
        'tautan ${Uri.tryParse(url)?.host ?? url}',
    ]);
  }
}

Tone documentTone(String kind) => switch (kind) {
  'contract' => Tone.accent,
  'design' => Tone.violet,
  'uat' => Tone.green,
  'bast' => Tone.amber,
  _ => Tone.gray,
};

extension type QuoteRow(Json j) {
  int get id => asInt(j['id']);
  String get number => asStr(j['number']);
  int get version => asInt(j['version']);
  String get status => asStr(j['status']);
  String get changeNote => asStr(j['changeNote']);
  DateTime? get sentAt => asDay(j['sentAt']);
  DateTime? get approvedAt => asDay(j['approvedAt']);
  DateTime? get createdAt => asDay(j['createdAt']);
  int get moduleCount => asInt(j['moduleCount']);
  int get total => asInt(j['total']);
  double get totalDays => asNum(j['totalDays']);
  int get recurringTotal => asInt(j['recurringTotal']);
  String get recurringCycle => asStr(j['recurringCycle']);
}

extension type RecurringItem(Json j) {
  String get name => asStr(j['name']);
  String get description => asStr(j['description']);
  int get amount => asInt(j['amount']);
  int get cost => asInt(j['costAmount']);
}

extension type ProjectSubscription(Json j) {
  int get id => asInt(j['id']);
  String get name => asStr(j['name']);
  String get status => asStr(j['status']);
  DateTime? get anchorDate => asDay(j['anchorDate']);
  int get itemCount => asInt(j['itemCount']);
  DateTime? get nextDueDate => asDay(j['nextDueDate']);
  int get amount => asInt(j['amount']);
  String get cycle => asStr(j['cycle']);
}

extension type InvestmentReturn(Json j) {
  int get id => asInt(j['id']);
  DateTime? get date => asDay(j['date']);
  int get amount => asInt(j['amount']);
  String get kind => asStr(j['kind']);
  String get period => asStr(j['period']);
  String get notes => plainText(asStr(j['notes']));
  String get title => period.isNotEmpty ? period : optionLabel(returnKinds, kind);
}

extension type RevenueShare(Json j) {
  int amount(String key) => asInt(j[key]);
  String get partner => asStr(j['partnerName']).isEmpty ? 'rekan' : asStr(j['partnerName']);
  double get percent => asNum(j['sharePercent']);
  int get owed => asInt(j['partnerOwed']);
  bool get reserveClosed => asBool(j['reserveClosed']);
  DateTime? get reserveUntil => asDay(j['reserveUntil']);
  DateTime? get reserveClosedAt => asDay(j['reserveClosedAt']);
  String get notes => asStr(j['notes']);
}

extension type SystemProject(Json j) {
  int get id => asInt(j['id']);
  String get name => asStr(j['name']);
  String get customer => asStr(j['customerName']);
  String get contact => asStr(j['customerContact']);
  String get stage => asStr(j['stage']);
  bool get isInvestment => j['businessModel'] == 'investment';
  bool get isClosed => stage == 'lost' || stage == 'cancelled';
  List<Stage> get stages => isInvestment ? investmentStages : saleStages;
  int get stageIndex => stages.indexWhere((s) => s.value == stage);
  Stage? get nextStage => stageIndex >= 0 && stageIndex + 1 < stages.length ? stages[stageIndex + 1] : null;
  String get stageName => stageLabel(stage, investment: isInvestment);
  String text(String key) => asStr(j[key]);
  DateTime? day(String key) => asDay(j[key]);
  DateTime? get handoverAt => asDay(j['handoverAt']);
  DateTime? get targetHandoverAt => asDay(j['targetHandoverAt']);

  Json get _ex => asMap(j['execution']);
  bool get contractCreated => asBool(_ex['contractCreated']);
  Json? get approvedQuote => _ex['approvedQuote'] == null ? null : asMap(_ex['approvedQuote']);
  String get approvedQuoteText =>
      approvedQuote == null ? '' : '${asStr(approvedQuote!['number'])} versi ${asInt(approvedQuote!['version'])}';
  List<RecurringItem> get recurringItems => asMaps(approvedQuote?['recurringItems']).cast();
  String get recurringCycle => approvedQuote == null ? 'monthly' : asStr(approvedQuote!['recurringCycle']);
  List<SystemPayment> get payments => asMaps(_ex['payments']).cast();
  List<SystemModule> get modules => asMaps(_ex['modules']).cast();
  List<ChangeRequest> get changeRequests => asMaps(_ex['changeRequests']).cast();
  List<SystemDocument> get documents => asMaps(_ex['documents']).cast();
  List<SystemExpense> get expenses => asMaps(_ex['expenses']).cast();
  int sum(String key) => asInt(asMap(_ex['summary'])[key]);
  int? get marginPercent => sum('contractValue') > 0 ? (sum('grossProfit') / sum('contractValue') * 100).round() : null;
  bool get overdue => !isInvestment && sum('overdue') > 0;

  List<QuoteRow> get quotes => asMaps(j['quotes']).cast();
  QuoteRow? get activeQuote =>
      quotes.where((q) => q.status == 'approved').firstOrNull ??
      quotes.where((q) => q.status != 'replaced').firstOrNull;
  List<ProjectSubscription> get subscriptions => asMaps(j['subscriptions']).cast();
  List<Json> get activity => asMaps(j['activity']);

  Json get investment => asMap(asMap(j['investment'])['summary']);
  List<InvestmentReturn> get returns => asMaps(asMap(j['investment'])['returns']).cast();
  Scheme? get scheme => j['partnerScheme'] == null ? null : Scheme(asMap(j['partnerScheme']));
  RevenueShare? get share => j['revenueShare'] == null ? null : RevenueShare(asMap(j['revenueShare']));

  bool get needsContract => approvedQuote != null && !contractCreated && !isClosed;
  bool get needsHandover => contractCreated && handoverAt == null && !isClosed;
  String get dialogSubtitle => '$name, $customer';
}

// ---------------------------------------------------------------------------
// Jadwal langganan dan skema investasi

/// Jatuh tempo periode ke-n, dijepit ke akhir bulan (31 Jan lalu 28 Feb lalu 31 Mar).
DateTime periodDueDate(DateTime anchor, String cycle, int index) {
  final first = DateTime(anchor.year, anchor.month + cycleMonths(cycle) * index);
  final last = DateTime(first.year, first.month + 1, 0).day;
  return DateTime(first.year, first.month, math.min(anchor.day, last));
}

const shareBases = [
  SelectOption('revenue', 'Omzet', subtitle: 'Disarankan, mudah dicek'),
  SelectOption('profit', 'Laba bersih', subtitle: 'Sulit diverifikasi'),
];
const hostingOptions = [
  SelectOption('partner', 'Dibayar langsung oleh partner'),
  SelectOption('included', 'Termasuk dalam setoran minimum'),
  SelectOption('us', 'Kami bayar, ditagihkan ke partner'),
];

/// Kesepakatan dengan partner; nilai yang kosong memakai bawaan.
extension type Scheme(Json j) {
  static const defaults = <String, Object>{
    'minMonthly': 1000000,
    'sharePercent': 4,
    'shareBase': 'revenue',
    'dueDay': 10,
    'hostingBy': 'partner',
    'buyoutMultiplier': 2,
    'buyoutDeductReturns': true,
    'contractYears': 3,
    'lateMonths': 2,
    'codeOwnedByUs': true,
    'bugfixFree': true,
    'extra': '',
  };
  Object? _v(String k) => j[k] ?? defaults[k];
  int get minMonthly => asInt(_v('minMonthly'));
  double get sharePercent => asNum(_v('sharePercent')).clamp(0, 100);
  String get shareBase => asStr(_v('shareBase'));
  String get baseWord => shareBase == 'profit' ? 'laba' : 'omzet';
  int get dueDay => asInt(_v('dueDay')).clamp(1, 28);
  String get hostingBy => asStr(_v('hostingBy'));
  double get buyoutMultiplier => asNum(_v('buyoutMultiplier')).clamp(0, 20);
  bool get buyoutDeductReturns => asBool(_v('buyoutDeductReturns'));
  int get contractYears => asInt(_v('contractYears')).clamp(0, 50);
  int get lateMonths => asInt(_v('lateMonths')).clamp(0, 24);
  bool get codeOwnedByUs => asBool(_v('codeOwnedByUs'));
  bool get bugfixFree => asBool(_v('bugfixFree'));
  String get extra => asStr(_v('extra'));

  int buyoutPrice(Json summary) {
    if (buyoutMultiplier <= 0) return 0;
    final base = (asInt(summary['totalInvested']) * buyoutMultiplier).round();
    return math.max(base - (buyoutDeductReturns ? asInt(summary['returned']) : 0), 0);
  }

  /// Setoran satu bulan: yang lebih besar antara bagi hasil dan minimum.
  ({int share, int amount, String kind, String note}) payment(int base) {
    final share = (base * sharePercent / 100).round();
    final useShare = share > minMonthly;
    return (
      share: share,
      amount: math.max(share, minMonthly),
      kind: useShare || minMonthly == 0 ? 'profit_share' : 'fixed',
      note:
          '${decimal(sharePercent)}% dari $baseWord ${formatIDR(base)} = ${formatIDR(share)}'
          '${!useShare && minMonthly > 0 ? ', dipakai minimum ${formatIDR(minMonthly)}' : ''}',
    );
  }

  /// Teks perjanjian bernomor.
  String get agreement {
    final base = shareBase == 'profit' ? 'laba bersih' : 'omzet';
    final due = 'paling lambat tanggal $dueDay bulan berikutnya';
    final pct = '${decimal(sharePercent)}%';
    final lines = [
      if (minMonthly > 0 && sharePercent > 0)
        'Setoran bulanan: ${formatIDR(minMonthly)} atau $pct dari $base bulan tersebut, mana yang lebih besar, dibayar $due.'
      else if (sharePercent > 0)
        'Bagi hasil $pct dari $base bulanan, dibayar $due.'
      else if (minMonthly > 0)
        'Setoran tetap ${formatIDR(minMonthly)} per bulan, dibayar $due.',
      if (sharePercent > 0)
        shareBase == 'profit'
            ? 'Partner menyerahkan laporan laba rugi bulanan; kami berhak memeriksa pembukuan terkait.'
            : 'Omzet dihitung dari transaksi yang tercatat di sistem; kami berhak melihat laporan omzet kapan saja.',
      switch (hostingBy) {
        'included' => 'Biaya server & domain sudah termasuk dalam setoran minimum.',
        'us' => 'Biaya server & domain dibayar oleh kami lalu ditagihkan ke partner sesuai tagihan.',
        _ => 'Biaya server, domain & layanan pihak ketiga dibayar langsung oleh partner.',
      },
      if (codeOwnedByUs) 'Kode sumber & hak cipta tetap milik kami; partner mendapat hak pakai selama perjanjian berlaku. Bila usaha partner berhenti, hak pakai berakhir dan sistem kembali sepenuhnya kepada kami.',
      if (buyoutMultiplier > 0)
        'Partner dapat membeli putus sistem kapan saja seharga ${decimal(buyoutMultiplier)} kali total modal (kas + nilai kerja)${buyoutDeductReturns ? ' dikurangi hasil yang sudah diterima' : ''}; setelah lunas, kode & hak cipta beralih ke partner.',
      if (bugfixFree) 'Perbaikan bug tanpa biaya; pengembangan fitur baru ditagih terpisah.',
      if (lateMonths > 0)
        'Bila setoran terlambat lebih dari $lateMonths bulan, kami berhak menangguhkan layanan & pembaruan sampai dilunasi.',
      if (contractYears > 0)
        'Jangka waktu perjanjian $contractYears tahun sejak serah terima, dapat diperpanjang atas kesepakatan bersama.',
      if (extra.isNotEmpty) extra,
    ];
    return [for (final (i, l) in lines.indexed) '${i + 1}. $l'].join('\n');
  }
}

// ---------------------------------------------------------------------------
// Penawaran

extension type SystemRole(Json j) {
  int get id => asInt(j['id']);
  String get name => asStr(j['name']);
  int get dayRate => asInt(j['dayRate']);
  int get dayCost => asInt(j['dayCost']);
  bool get active => asBool(j['active']);
}

extension type ModuleTemplate(Json j) {
  int get id => asInt(j['id']);
  String get name => asStr(j['name']);
  String get category => asStr(j['category']);
  String get description => asStr(j['description']);
  List<Json> get roles => asMaps(j['roles']);
  double get days => asNum(j['days']);
  int get price => asInt(j['price']);
}

int roundUpTo(num value, int step) => step <= 0 ? value.round() : (value.round() / step).ceil() * step;

/// Hari dan harga satu modul, dibulatkan ke atas sesuai pengaturan.
({double days, int price, int cost}) moduleTotals(List<Json> roles, int rounding) {
  double days = 0, raw = 0, cost = 0;
  for (final r in roles) {
    final d = math.max(asNum(r['days']), 0);
    days += d;
    raw += d * asNum(r['dayRate']);
    cost += d * asNum(r['dayCost']);
  }
  return (days: (days * 100).round() / 100, price: roundUpTo(raw, rounding), cost: cost.round());
}

/// Hitungan penawaran, sama dengan server.
class QuoteTotals {
  QuoteTotals(Json q, {int? rounding}) {
    final step = rounding ?? asInt(q['rounding']);
    modules = [for (final m in asMaps(q['modules'])) moduleTotals(asMaps(m['roles']), step)];
    int add(Object? list, String key) => asMaps(list).fold(0, (s, r) => s + asInt(r[key]));
    modulesTotal = modules.fold(0, (s, m) => s + m.price);
    totalDays = (modules.fold(0.0, (s, m) => s + m.days) * 100).round() / 100;
    fixedTotal = add(q['fixedItems'], 'amount');
    discount = asInt(q['discount']).clamp(0, modulesTotal + fixedTotal);
    total = modulesTotal + fixedTotal - discount;
    recurringTotal = add(q['recurringItems'], 'amount');
    recurringCost = add(q['recurringItems'], 'costAmount');
    internalCost = modules.fold(0, (s, m) => s + m.cost);
    final terms = asMaps(q['terms']);
    percentSum = (terms.fold(0.0, (s, t) => s + asNum(t['percent'])) * 100).round() / 100;
    var allocated = 0;
    for (final (i, t) in terms.indexed) {
      // Termin terakhir menyerap sisa pembulatan bila persennya genap 100.
      final amount = i == terms.length - 1 && percentSum == 100
          ? total - allocated
          : (total * asNum(t['percent']) / 100).round();
      allocated += amount;
      termAmounts.add(amount);
    }
  }

  late final List<({double days, int price, int cost})> modules;
  late final int modulesTotal, fixedTotal, discount, total, recurringTotal, recurringCost, internalCost;
  late final double totalDays, percentSum;
  final termAmounts = <int>[];

  int get margin => total - internalCost;
  double get marginPercent => total > 0 ? (margin / total * 1000).round() / 10 : 0;
}

const termTriggers = ['Tanda tangan kontrak', 'Selesai UAT', 'Serah terima (BAST)', 'Milestone'];

// ---------------------------------------------------------------------------
// Penyedia data

final systemProjectsProvider = FutureProvider.autoDispose<List<SystemRow>>(
  (ref) async => asMaps(await ref.watch(apiClientProvider).get<dynamic>('/api/system-projects')).cast(),
);

final systemProjectProvider = FutureProvider.autoDispose.family<SystemProject, int>(
  (ref, id) async => SystemProject(asMap(await ref.watch(apiClientProvider).get<dynamic>('/api/system-projects/$id'))),
);

final systemQuoteProvider = FutureProvider.autoDispose.family<Json, int>(
  (ref, id) async => asMap(await ref.watch(apiClientProvider).get<dynamic>('/api/system-quotes/$id')),
);

final systemRolesProvider = FutureProvider.autoDispose<List<SystemRole>>(
  (ref) async => asMaps(await ref.watch(apiClientProvider).get<dynamic>('/api/system-roles')).cast(),
);

final moduleTemplatesProvider = FutureProvider.autoDispose<List<ModuleTemplate>>(
  (ref) async => asMaps(await ref.watch(apiClientProvider).get<dynamic>('/api/system-module-templates')).cast(),
);

/// Kategori pengeluaran yang bisa dipakai untuk biaya proyek.
final projectCostCategoriesProvider = FutureProvider.autoDispose<List<SelectOption<String>>>((ref) async {
  final list = asMaps(await ref.watch(apiClientProvider).get<dynamic>('/api/expense-categories'));
  const skip = {'technician', 'machine', 'electricity'};
  bool personal(Json c) =>
      asStr(c['key']).toLowerCase().startsWith('pribadi') || asStr(c['name']).toLowerCase().contains('pribadi');
  return [
    for (final c in list)
      if (!skip.contains(c['key']) && !personal(c)) SelectOption(asStr(c['key']), asStr(c['name'])),
  ];
});
