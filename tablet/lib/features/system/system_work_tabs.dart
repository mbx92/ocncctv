import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/json.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/app_table.dart';
import '../../widgets/common.dart';
import '../../widgets/row_menu.dart';
import 'system_data.dart';
import 'system_dialogs.dart';
import 'system_host.dart';

typedef _Todo = ({Tone tone, String title, String sub, int amount, String cta, VoidCallback run});

/// Nilai di atas, badge status di bawahnya.
class AmountBadge extends StatelessWidget {
  const AmountBadge(this.amount, this.status, {super.key});

  final String amount;
  final (String, Tone) status;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.end,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        amount,
        style: AppFonts.sans(weight: FontWeight.w500, color: context.tokens.text),
      ),
      const SizedBox(height: 4),
      StatusBadge(status.$1, tone: status.$2),
    ],
  );
}

// ---------------------------------------------------------------------------
// Ringkasan

class SystemOverviewTab extends StatelessWidget {
  const SystemOverviewTab(this.h, {super.key});

  final SystemHost h;

  static String _due(DateTime d) {
    final left = daysBetween(today(), d);
    return left < 0
        ? 'terlambat ${-left} hari'
        : left == 0
        ? 'jatuh tempo hari ini'
        : 'jatuh tempo ${dayText(d)}, $left hari lagi';
  }

  List<_Todo> _todos() {
    final p = h.p;
    if (p.isClosed) return const [];
    final list = <_Todo>[];
    void add(Tone tone, String title, String sub, String cta, VoidCallback run, {int amount = 0}) =>
        list.add((tone: tone, title: title, sub: sub, amount: amount, cta: cta, run: run));

    final quotes = p.quotes.where((q) => q.status != 'replaced').toList();
    if (!p.contractCreated) {
      final draft = quotes.where((q) => q.status == 'draft').firstOrNull;
      final sent = quotes.where((q) => q.status == 'sent').firstOrNull;
      if (p.approvedQuote != null) {
        add(Tone.amber, 'Buat kontrak', '${p.approvedQuoteText} sudah disetujui', 'Buat', h.contract);
      } else if (sent != null) {
        add(
          Tone.gray,
          'Tunggu jawaban klien',
          joinText([
            '${sent.number} versi ${sent.version}',
            if (sent.sentAt != null) 'dikirim ${dayText(sent.sentAt)}',
          ]),
          'Buka',
          () => h.openQuote(sent),
          amount: sent.total,
        );
      } else if (draft != null) {
        add(
          Tone.gray,
          'Lengkapi dan kirim penawaran',
          '${draft.number} versi ${draft.version} masih draf',
          'Buka',
          () => h.openQuote(draft),
          amount: draft.total,
        );
      } else if (quotes.isEmpty) {
        add(Tone.gray, 'Susun penawaran', 'Bisa diambil dari template modul', 'Buat', h.createQuote);
      }
    }
    final invoiced = p.payments.where((x) => x.status == 'invoiced').toList();
    for (final pay in invoiced) {
      final left = pay.dueDate == null ? null : daysBetween(today(), pay.dueDate!);
      add(
        left == null
            ? Tone.gray
            : left < 0
            ? Tone.red
            : left <= 3
            ? Tone.amber
            : Tone.gray,
        'Tagih ${pay.label}',
        joinText([pay.invoice, if (pay.dueDate != null) _due(pay.dueDate!)]),
        'Catat bayar',
        () => h.payment(PaymentForm.pay, pay),
        amount: pay.amount,
      );
    }
    final planned = p.payments.where((x) => x.status == 'planned').firstOrNull;
    if (p.contractCreated && invoiced.isEmpty && planned != null) {
      add(
        Tone.gray,
        'Termin berikutnya, ${planned.label}',
        planned.trigger.isEmpty ? 'Belum ditagihkan' : planned.trigger,
        'Tagihkan',
        () => h.payment(PaymentForm.invoice, planned),
        amount: planned.amount,
      );
    }
    for (final cr in p.changeRequests.where((c) => c.status == 'proposed')) {
      add(Tone.amber, 'Tunggu keputusan ${cr.code}', cr.title, 'Lihat', () => h.go('lingkup'), amount: cr.amount);
    }
    final target = p.targetHandoverAt;
    if (p.contractCreated && target != null && p.handoverAt == null) {
      final left = daysBetween(today(), target);
      final lagging = p.modules.where((m) => m.progress < 100).length;
      if (left <= 14 && lagging > 0) {
        final when = left < 0
            ? 'terlewat ${-left} hari'
            : left == 0
            ? 'hari ini'
            : '${dayText(target)}, $left hari lagi';
        add(
          left < 0 ? Tone.red : Tone.amber,
          'Selesaikan $lagging modul',
          'Target serah terima $when',
          'Lihat',
          () => h.go('lingkup'),
        );
      }
    }
    if (p.needsHandover &&
        (const ['uat', 'handover'].contains(p.stage) || (p.modules.isNotEmpty && p.sum('progress') >= 100))) {
      add(
        Tone.amber,
        'Catat BAST',
        p.sum('recurringTotal') > 0 ? 'Langganan pemeliharaan mulai setelahnya' : 'Dibutuhkan sebelum pemeliharaan',
        'Catat',
        h.handover,
      );
    }
    if (p.text('nextAction').isNotEmpty) {
      final d = p.day('nextActionDate');
      final left = d == null ? 0 : daysBetween(today(), d);
      add(
        left < 0 ? Tone.red : Tone.gray,
        p.text('nextAction'),
        d == null
            ? 'Langkah berikutnya'
            : left < 0
            ? '${dayText(d)}, lewat ${-left} hari'
            : dayText(d),
        'Ubah',
        h.edit,
      );
    }
    final sub = p.subscriptions.where((s) => s.status == 'active' && s.nextDueDate != null).firstOrNull;
    if (sub != null) {
      add(
        Tone.gray,
        'Tagihan langganan',
        'Jatuh tempo ${dayText(sub.nextDueDate)}',
        'Lihat',
        () => h.go('langganan'),
        amount: sub.amount,
      );
    }
    int order(_Todo t) => t.tone == Tone.red
        ? 0
        : t.tone == Tone.amber
        ? 1
        : 2;
    // List.sort tidak menjamin urutan asal untuk nilai yang sama.
    return [for (var o = 0; o < 3; o++) ...list.where((t) => order(t) == o)];
  }

  @override
  Widget build(BuildContext context) {
    final p = h.p;
    final todos = _todos();
    final quotes = p.quotes.where((q) => q.status != 'replaced').toList();
    final done = p.modules.where((m) => m.progress >= 100).length;
    return SplitColumns(
      left: [
        if (todos.isNotEmpty)
          Panel(
            title: 'Perlu dilakukan',
            trailing: Hint('${todos.length} hal'),
            child: Column(
              children: [
                for (final (i, t) in todos.indexed)
                  ListLine(
                    title: t.title,
                    subtitle: t.sub,
                    subtitleColor: t.tone == Tone.red ? dangerText(context) : null,
                    value: t.amount > 0 ? formatIDR(t.amount) : null,
                    trailing: OutlinedButton(key: Key('todo-$i'), onPressed: t.run, child: Text(t.cta)),
                    last: i == todos.length - 1,
                  ),
              ],
            ),
          ),
        if (!p.contractCreated)
          Panel(
            title: 'Penawaran',
            trailing: LinkAction('Buat baru', onTap: h.createQuote),
            child: quotes.isEmpty
                ? const Hint('Belum ada penawaran.')
                : Column(
                    children: [
                      for (final (i, q) in quotes.indexed)
                        ListLine(
                          title: '${q.number}, versi ${q.version}',
                          subtitle: '${q.moduleCount} modul, ${daysText(q.totalDays)} kerja',
                          onTap: () => h.openQuote(q),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AmountBadge(formatIDR(q.total), quoteStatus(q.status)),
                              RowMenu(tooltip: 'Aksi ${q.number} versi ${q.version}', [
                                MenuAction('Bagikan ke klien', () => h.shareQuote(q)),
                                MenuAction('Buat versi baru', () => h.createQuote(q)),
                              ]),
                            ],
                          ),
                          last: i == quotes.length - 1,
                        ),
                    ],
                  ),
          )
        else
          Panel(
            title: 'Change request',
            trailing: p.changeRequests.isEmpty
                ? LinkAction(
                    'Ajukan',
                    onTap: () => h.saved(showChangeRequestForm(context, h.ref, p), 'Change request diajukan.'),
                  )
                : LinkAction('Semua', onTap: () => h.go('lingkup')),
            child: p.changeRequests.isEmpty
                ? const Hint('Belum ada. Permintaan di luar kontrak dicatat di sini.')
                : Column(
                    children: [
                      for (final (i, cr) in p.changeRequests.indexed)
                        ListLine(
                          title: cr.title,
                          subtitle: joinText([cr.code, if (cr.days > 0) '${daysText(cr.days)} kerja']),
                          trailing: AmountBadge(formatIDR(cr.amount), changeStatus(cr.status)),
                          last: i == p.changeRequests.length - 1,
                        ),
                    ],
                  ),
          ),
        if (p.activity.isNotEmpty)
          Panel(
            title: 'Aktivitas',
            child: Column(
              children: [
                for (final (i, a) in p.activity.indexed)
                  ListLine(
                    title: plainText(asStr(a['summary'])),
                    subtitle: joinText([
                      dayTimeText(asTime(a['createdAt'])),
                      asStr(a['username']).isEmpty ? 'sistem' : asStr(a['username']),
                    ]),
                    last: i == p.activity.length - 1,
                  ),
              ],
            ),
          ),
      ],
      right: [
        if (p.modules.isNotEmpty)
          Panel(
            title: 'Progres modul',
            trailing: LinkAction('$done dari ${p.modules.length}', onTap: () => h.go('lingkup')),
            child: Column(
              children: [
                for (final m in p.modules)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(m.name, style: AppFonts.sans(color: context.tokens.textMuted, height: 1.35)),
                        ),
                        const SizedBox(width: 12),
                        StatusBadge(moduleState(m.progress).$1, tone: moduleState(m.progress).$2),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        InfoPanel('Info proyek', projectInfo(p), trailing: LinkAction('Ubah', onTap: h.edit)),
        ...projectNotes(p),
      ],
    );
  }
}

List<(String, String)> projectInfo(SystemProject p) {
  String date(DateTime? d) => d == null ? '' : formatDate(d);
  return [
    if (!p.isInvestment) ('Klien', p.customer),
    ('Kontak', p.contact),
    ('Alamat', p.text('customerAddress')),
    ('Jenis', p.text('kind')),
    ('PIC internal', p.text('picName')),
    ('Tim', p.text('team')),
    if (!p.isInvestment) ('Penawaran', p.approvedQuoteText),
    (p.isInvestment ? 'Perjanjian' : 'Kontrak', p.text('contractNumber')),
    ('Mulai', date(p.day('startedAt'))),
    if (!p.isInvestment || p.handoverAt == null) ('Target selesai', date(p.targetHandoverAt)),
    (p.isInvestment ? 'Serah terima' : 'BAST', date(p.handoverAt)),
    if (p.isInvestment) ('Langkah berikutnya', joinText([p.text('nextAction'), dayText(p.day('nextActionDate'))])),
  ].where((r) => r.$2.isNotEmpty).toList();
}

List<Widget> projectNotes(SystemProject p) => [
  for (final (title, text) in [('Kebutuhan', p.text('description')), ('Catatan internal', p.text('notes'))])
    if (text.isNotEmpty) Panel(title: title, child: BodyText(text)),
];

// ---------------------------------------------------------------------------
// Penawaran

class SystemQuotesTab extends ConsumerStatefulWidget {
  const SystemQuotesTab(this.h, {super.key});

  final SystemHost h;

  @override
  ConsumerState<SystemQuotesTab> createState() => _SystemQuotesTabState();
}

class _SystemQuotesTabState extends ConsumerState<SystemQuotesTab> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final h = widget.h;
    final quotes = h.p.quotes;
    if (quotes.isEmpty) {
      return EmptyPanel(
        'Belum ada penawaran. Susun dari template modul atau dari modul kosong.',
        action: FilledButton.icon(
          onPressed: h.createQuote,
          icon: const Icon(HeroiconsOutline.plus),
          label: const Text('Buat penawaran'),
        ),
      );
    }
    final numbers = {for (final q in quotes) q.number};
    String nameOf(QuoteRow q) => numbers.length > 1 ? '${q.number} versi ${q.version}' : 'Versi ${q.version}';
    final q = quotes.where((x) => x.id == _selected).firstOrNull ?? h.p.activeQuote ?? quotes.first;
    final detail = ref.watch(systemQuoteProvider(q.id));
    final d = detail.value;
    final totals = d == null ? null : QuoteTotals(d);
    return SplitColumns(
      left: [
        Row(
          children: [
            Expanded(
              child: TabStrip<int>(
                value: q.id,
                onChanged: (v) => setState(() => _selected = v),
                items: [for (final x in quotes.reversed) TabItem(x.id, nameOf(x))],
              ),
            ),
            const SizedBox(width: 12),
            OutlinedButton(
              key: const Key('quote-open'),
              onPressed: () => h.openQuote(q),
              child: Text(q.status == 'draft' ? 'Ubah isi' : 'Buka'),
            ),
            if (q.status != 'replaced') ...[
              const SizedBox(width: 8),
              OutlinedButton(onPressed: () => h.createQuote(q), child: const Text('Buat versi baru')),
            ],
            RowMenu(tooltip: 'Aksi penawaran', [
              if (q.status != 'replaced') MenuAction('Bagikan ke klien', () => h.shareQuote(q)),
              MenuAction('Penawaran baru', h.createQuote),
            ]),
          ],
        ),
        if (totals == null)
          detail.hasError
              ? const EmptyPanel('Isi penawaran gagal dimuat.')
              : const SizedBox(height: 200, child: LoadingView())
        else
          ..._body(d!, totals),
      ],
      right: [
        if (totals != null) QuoteSummary(totals),
        if (totals != null && totals.termAmounts.isNotEmpty)
          InfoPanel('Usulan termin', [
            for (final (i, t) in asMaps(d!['terms']).indexed)
              ('${asStr(t['label'])} ${decimal(asNum(t['percent']))}%', formatIDR(totals.termAmounts[i])),
          ]),
        Panel(
          title: 'Status',
          child: Column(
            children: [
              for (final (i, x) in quotes.indexed)
                ListLine(
                  title: nameOf(x),
                  subtitle: joinText([dayText(x.createdAt), x.changeNote]),
                  trailing: StatusBadge(quoteStatus(x.status).$1, tone: quoteStatus(x.status).$2),
                  last: i == quotes.length - 1,
                ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _body(Json d, QuoteTotals t) {
    final modules = asMaps(d['modules']);
    final cycle = cycleWord(asStr(d['recurringCycle']));
    return [
      AppTable(
        cols: const [
          Col('Modul', flex: 5),
          Col('Waktu', flex: 2),
          Col('Rata-rata per hari', flex: 3),
          Col('Jumlah', flex: 3, right: true),
        ],
        empty: const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: Text('Belum ada modul di versi ini.')),
        ),
        rows: [
          for (final (i, m) in modules.indexed)
            TableLine([
              CellTitle(
                plainText(asStr(m['name'])),
                subtitle: asStr(m['description']).isNotEmpty
                    ? asStr(m['description'])
                    : [for (final r in asMaps(m['roles'])) '${asStr(r['roleName'])} ${daysText(asNum(r['days']))}']
                          .join(', '),
              ),
              daysText(t.modules[i].days),
              t.modules[i].days > 0 ? formatIDR((t.modules[i].price / t.modules[i].days).round()) : '-',
              CellMoney(formatIDR(t.modules[i].price), strong: true),
            ]),
        ],
      ),
      for (final (title, key, per) in const [
        ('Biaya tetap', 'fixedItems', false),
        ('Biaya berulang', 'recurringItems', true),
      ])
        if (asMaps(d[key]).isNotEmpty)
          Panel(
            title: title,
            child: Column(
              children: [
                for (final (i, r) in asMaps(d[key]).indexed)
                  ListLine(
                    title: asStr(r['name']),
                    subtitle: asStr(r['description']),
                    value: '${formatIDR(asInt(r['amount']))}${per ? ' per $cycle' : ''}',
                    last: i == asMaps(d[key]).length - 1,
                  ),
              ],
            ),
          ),
    ];
  }
}

/// Panel gelap jumlah penawaran; dipakai tab dan editor.
class QuoteSummary extends StatelessWidget {
  const QuoteSummary(this.t, {super.key, this.recurringPer});

  final QuoteTotals t;

  /// "bulan" atau "tahun"; tampil di editor.
  final String? recurringPer;

  @override
  Widget build(BuildContext context) => NightPanel(
    title: 'Ringkasan penawaran',
    child: Column(
      children: [
        SumRow('Modul, ${daysText(t.totalDays)} kerja', formatIDR(t.modulesTotal), night: true),
        SumRow('Biaya tetap', formatIDR(t.fixedTotal), night: true),
        if (t.discount > 0) SumRow('Diskon', '-${formatIDR(t.discount)}', night: true),
        SumRow('Total', formatIDR(t.total), night: true, strong: true, valueKey: const Key('quote-total')),
        if (recurringPer != null && t.recurringTotal > 0)
          SumRow('Berulang per $recurringPer', formatIDR(t.recurringTotal), night: true),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Ruang lingkup

class SystemScopeTab extends StatelessWidget {
  const SystemScopeTab(this.h, {super.key});

  final SystemHost h;

  @override
  Widget build(BuildContext context) {
    final p = h.p;
    final done = p.modules.where((m) => m.progress >= 100).length;
    final progress = p.sum('progress');
    return SplitColumns(
      left: [
        Panel(
          title: 'Modul dan progres',
          trailing: LinkAction(
            'Tambah',
            key: const Key('module-add'),
            onTap: () => h.saved(showAddModule(context, h.ref, p), 'Modul ditambahkan.'),
          ),
          child: p.modules.isEmpty
              ? const Hint('Modul diisi otomatis dari penawaran yang disetujui saat kontrak dibuat.')
              : Column(
                  children: [
                    for (final (i, m) in p.modules.indexed)
                      _ModuleLine(h, m, key: ValueKey('module-${m.id}'), last: i == p.modules.length - 1),
                  ],
                ),
        ),
        if (!p.isInvestment) _changeRequests(context),
      ],
      right: [
        if (p.modules.isNotEmpty)
          Panel(
            title: 'Progres total',
            child: Row(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    MiniRing(progress / 100, size: 88),
                    Text(
                      '$progress%',
                      style: AppFonts.sans(size: 16, weight: FontWeight.w600, color: context.tokens.text),
                    ),
                  ],
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$done dari ${p.modules.length} modul selesai',
                        style: AppFonts.sans(weight: FontWeight.w500, color: context.tokens.text),
                      ),
                      const SizedBox(height: 4),
                      const Hint('Modul yang nilainya lebih besar dihitung lebih berat.'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (!p.isInvestment)
          const NoteBox('Permintaan di luar daftar ini dicatat sebagai change request supaya nilainya jelas.'),
      ],
    );
  }

  Widget _changeRequests(BuildContext context) {
    final p = h.p;
    final approved = p.sum('approvedCrTotal');
    return Panel(
      title: 'Change request',
      trailing: LinkAction(
        'Ajukan',
        key: const Key('cr-add'),
        onTap: () => h.saved(showChangeRequestForm(context, h.ref, p), 'Change request diajukan.'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (approved > 0) Hint('Disetujui ${formatIDR(approved)}'),
          if (p.changeRequests.isEmpty) const Hint('Belum ada change request.'),
          for (final (i, cr) in p.changeRequests.indexed) _change(context, cr, last: i == p.changeRequests.length - 1),
        ],
      ),
    );
  }

  Widget _change(BuildContext context, ChangeRequest cr, {required bool last}) {
    Future<void> decide(String status) =>
        h.run(() => h.api.post<dynamic>('/api/system-change-requests/${cr.id}/decide', body: {'status': status}));
    final (label, action) = switch (cr.status) {
      'proposed' => ('Setujui', () => h.saved(showApproveChange(context, h.ref, cr), '${cr.code} disetujui.')),
      'approved' => ('Tandai selesai', () => decide('done')),
      'rejected' => ('Ajukan lagi', () => decide('proposed')),
      _ => ('', null),
    };
    final open = cr.status == 'proposed';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListLine(
          title: cr.title,
          subtitle: joinText([
            cr.code,
            if (cr.requestedBy.isNotEmpty) 'diminta ${cr.requestedBy}',
            dayText(cr.createdAt),
            if (cr.days > 0) daysText(cr.days),
            if (cr.decidedAt != null) 'diputuskan ${dayText(cr.decidedAt)}',
          ]),
          last: true,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AmountBadge(formatIDR(cr.amount), changeStatus(cr.status)),
              RowMenu(tooltip: 'Aksi ${cr.code}', [
                if (open) ...[
                  MenuAction(
                    'Tandai ditolak',
                    () => h.confirmRun(
                      'Change request ditolak',
                      'Tandai ${cr.code} ditolak klien?',
                      'Ya, ditolak',
                      () => h.api.post<dynamic>(
                        '/api/system-change-requests/${cr.id}/decide',
                        body: {'status': 'rejected'},
                      ),
                    ),
                  ),
                  MenuAction(
                    'Ubah',
                    () => h.saved(showChangeRequestForm(context, h.ref, h.p, cr), 'Change request tersimpan.'),
                  ),
                ],
                if (open || cr.status == 'rejected')
                  MenuAction(
                    'Hapus',
                    () => h.confirmRun(
                      'Hapus change request',
                      'Hapus ${cr.code}?',
                      'Hapus',
                      () => h.api.delete<dynamic>('/api/system-change-requests/${cr.id}'),
                    ),
                    danger: true,
                  ),
              ]),
            ],
          ),
        ),
        if (cr.description.isNotEmpty)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: BodyText(cr.description)),
        if (action != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: OutlinedButton(key: Key('cr-action-${cr.id}'), onPressed: action, child: Text(label)),
            ),
          ),
        if (!last) Divider(height: 1, color: context.tokens.border),
      ],
    );
  }
}

class _ModuleLine extends StatefulWidget {
  const _ModuleLine(this.h, this.m, {super.key, required this.last});

  final SystemHost h;
  final SystemModule m;
  final bool last;

  @override
  State<_ModuleLine> createState() => _ModuleLineState();
}

class _ModuleLineState extends State<_ModuleLine> {
  late int _progress = widget.m.progress;
  late final _assignee = TextEditingController(text: widget.m.assignee);

  @override
  void didUpdateWidget(_ModuleLine old) {
    super.didUpdateWidget(old);
    // Isian yang belum disimpan dibiarkan; yang berubah dari server diikuti.
    if (old.m.progress != widget.m.progress) _progress = widget.m.progress;
    if (old.m.assignee != widget.m.assignee) _assignee.text = widget.m.assignee;
  }

  @override
  void dispose() {
    _assignee.dispose();
    super.dispose();
  }

  Future<void> _put(Json body) =>
      widget.h.run(() => widget.h.api.put<dynamic>('/api/system-project-modules/${widget.m.id}', body: body));

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = widget.m;
    final changed = _progress != m.progress || _assignee.text.trim() != m.assignee;
    final state = moduleState(m.progress);
    final meta = joinText([if (m.days > 0) daysText(m.days), if (m.price > 0) formatIDR(m.price)]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListLine(
          title: m.name,
          subtitle: [m.description, meta].where((s) => s.isNotEmpty).join('\n'),
          last: true,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              StatusBadge(state.$1, tone: state.$2),
              RowMenu(tooltip: 'Aksi modul ${m.name}', [
                if (m.progress < 100) MenuAction('Tandai selesai', () => _put({'progress': 100})),
                MenuAction(
                  'Hapus modul',
                  () => widget.h.confirmRun(
                    'Hapus modul',
                    'Hapus modul "${m.name}" dari daftar pengerjaan?',
                    'Hapus',
                    () => widget.h.api.delete<dynamic>('/api/system-project-modules/${m.id}'),
                  ),
                  danger: true,
                ),
              ]),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Slider(
                key: Key('module-progress-${m.id}'),
                value: _progress.toDouble().clamp(0, 100),
                max: 100,
                divisions: 20,
                label: '$_progress%',
                onChanged: (v) => setState(() => _progress = v.round()),
              ),
            ),
            SizedBox(
              width: 48,
              child: Text(
                '$_progress%',
                textAlign: TextAlign.right,
                style: AppFonts.sans(weight: FontWeight.w500, color: t.text),
              ),
            ),
            const SizedBox(width: 16),
            SizedBox(
              width: 180,
              child: TextField(
                controller: _assignee,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(hintText: 'Dikerjakan oleh'),
              ),
            ),
            if (changed) ...[
              const SizedBox(width: 12),
              OutlinedButton(
                key: Key('module-save-${m.id}'),
                onPressed: () => _put({'progress': _progress, 'assignee': _assignee.text.trim()}),
                child: const Text('Simpan'),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        if (!widget.last) Divider(height: 1, color: t.border),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Rencana langganan

class SystemPlanTab extends StatelessWidget {
  const SystemPlanTab(this.h, {super.key});

  final SystemHost h;

  static const _rules = [
    'Jatuh tempo pertama mengikuti tanggal serah terima, dibayar di muka.',
    'Tiap periode ditagih penuh, tanpa hitungan per hari.',
    'Invoice terbit 7 hari sebelum jatuh tempo dan digabung per klien.',
    'Perubahan tarif lewat surat pemberitahuan, paling lambat 30 hari sebelumnya.',
  ];

  @override
  Widget build(BuildContext context) {
    final p = h.p;
    if (p.subscriptions.isNotEmpty) {
      return Panel(
        title: 'Langganan proyek ini',
        child: Column(
          children: [
            for (final (i, s) in p.subscriptions.indexed)
              ListLine(
                title: s.name,
                subtitle: joinText([
                  if (s.anchorDate != null) 'Mulai ${formatDate(s.anchorDate!)}',
                  '${s.itemCount} item',
                  if (s.nextDueDate != null && s.status == 'active') 'tempo berikutnya ${formatDate(s.nextDueDate!)}',
                ]),
                trailing: AmountBadge('${formatIDR(s.amount)} per ${cycleWord(s.cycle)}', switch (s.status) {
                  'active' => ('Aktif', Tone.green),
                  'paused' => ('Dijeda', Tone.amber),
                  _ => ('Berakhir', Tone.gray),
                }),
                onTap: () => context.go('/subscriptions/${s.id}'),
                last: i == p.subscriptions.length - 1,
              ),
          ],
        ),
      );
    }
    final items = p.recurringItems;
    final per = cycleWord(p.recurringCycle);
    final total = items.fold<int>(0, (s, r) => s + r.amount);
    final cost = items.fold<int>(0, (s, r) => s + r.cost);
    final anchor = p.handoverAt ?? p.targetHandoverAt;
    TableLine line(Widget first, int amount, int cost, {bool strong = false}) => TableLine([
      first,
      CellMoney(formatIDR(amount), strong: strong),
      CellMoney(formatIDR(cost), strong: strong),
      CellMoney(money(amount - cost), strong: strong),
    ]);
    return SplitColumns(
      left: [
        Panel(
          title: 'Rencana biaya berulang',
          trailing: const StatusBadge('Belum aktif', tone: Tone.gray),
          child: Hint(
            items.isNotEmpty
                ? 'Diambil dari penawaran yang disetujui. Langganan dibuat saat serah terima dicatat.'
                : p.approvedQuote != null
                ? 'Penawaran yang disetujui tidak punya biaya berulang.'
                : 'Belum ada penawaran yang disetujui.',
          ),
        ),
        if (items.isNotEmpty)
          AppTable(
            cols: [
              const Col('Item', flex: 4),
              Col('Tarif per $per', flex: 3, right: true),
              const Col('Biaya internal', flex: 3, right: true),
              const Col('Margin', flex: 3, right: true),
            ],
            rows: [
              for (final r in items) line(CellTitle(r.name, subtitle: r.description), r.amount, r.cost),
              line(
                CellTitle(
                  'Total per $per',
                  subtitle: total > 0 ? 'Margin ${((total - cost) / total * 100).round()}%' : null,
                ),
                total,
                cost,
                strong: true,
              ),
            ],
          ),
        Panel(
          title: 'Aturan tagihan',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, r) in _rules.indexed) ...[if (i > 0) const SizedBox(height: 8), BodyText(r)],
            ],
          ),
        ),
      ],
      right: [
        if (items.isNotEmpty)
          NightPanel(
            title: 'Perkiraan jadwal tagihan',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (anchor != null)
                  for (var i = 0; i < 4; i++)
                    SumRow(formatDate(periodDueDate(anchor, p.recurringCycle, i)), formatIDR(total), night: true),
                const SizedBox(height: 8),
                Hint(
                  anchor == null
                      ? 'Isi target serah terima untuk melihat perkiraan jadwal.'
                      : p.handoverAt != null
                      ? 'Dihitung dari tanggal BAST.'
                      : 'Dihitung dari target serah terima. Tanggal pasti mengikuti BAST.',
                  night: true,
                ),
              ],
            ),
          ),
        if (p.needsHandover)
          Panel(
            title: items.isNotEmpty ? 'Aktifkan langganan' : 'Serah terima',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Hint(
                  'Catat berita acara serah terima (BAST)'
                  '${items.isNotEmpty ? ' supaya langganan mulai berjalan.' : ' saat pekerjaan diserahkan.'}',
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: h.handover,
                  icon: const Icon(HeroiconsOutline.documentText),
                  label: const Text('Catat BAST'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Dokumen

class SystemDocumentsTab extends StatelessWidget {
  const SystemDocumentsTab(this.h, {super.key});

  final SystemHost h;

  @override
  Widget build(BuildContext context) {
    final docs = h.p.documents;
    return Panel(
      title: 'Dokumen',
      trailing: LinkAction(
        'Simpan tautan',
        key: const Key('document-add'),
        onTap: () => h.saved(showDocumentLink(context, h.ref, h.p), 'Tautan disimpan.'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (docs.isEmpty)
            const Hint(
              'Belum ada dokumen. Simpan kontrak, spesifikasi, tautan desain, berita acara UAT, dan BAST di sini.',
            ),
          for (final (i, d) in docs.indexed)
            ListLine(
              title: d.title,
              subtitle: d.meta,
              last: i == docs.length - 1,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StatusBadge(optionLabel(documentKinds, d.kind), tone: documentTone(d.kind)),
                  const SizedBox(width: 12),
                  OutlinedButton(onPressed: () => h.openDocument(d), child: const Text('Buka')),
                  RowMenu(tooltip: 'Aksi ${d.title}', [
                    MenuAction(
                      'Hapus dokumen',
                      () => h.confirmRun(
                        'Hapus dokumen',
                        'Hapus dokumen "${d.title}"?',
                        'Hapus',
                        () => h.api.delete<dynamic>('/api/system-project-documents/${d.id}'),
                      ),
                      danger: true,
                    ),
                  ]),
                ],
              ),
            ),
          const SizedBox(height: 12),
          const Hint('File dari komputer diunggah lewat versi web.'),
        ],
      ),
    );
  }
}
