import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/json.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/row_menu.dart';
import '../../widgets/stage_panel.dart';
import 'document_share.dart' show runAction;
import 'system_data.dart';
import 'system_host.dart';
import 'system_money_tabs.dart';
import 'system_work_tabs.dart';

/// Detail satu proyek sistem: panel tahap dan tab-tabnya.
class SystemDetailScreen extends ConsumerStatefulWidget {
  const SystemDetailScreen({super.key, required this.id, this.initialTab});

  final int id;
  final String? initialTab;

  @override
  ConsumerState<SystemDetailScreen> createState() => _SystemDetailScreenState();
}

class _SystemDetailScreenState extends ConsumerState<SystemDetailScreen> {
  late String _tab = widget.initialTab ?? 'ringkasan';
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(SystemDetailScreen old) {
    super.didUpdateWidget(old);
    final tab = widget.initialTab;
    if (tab != null && tab != old.initialTab) _tab = tab;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _go(String tab) {
    setState(() => _tab = tab);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  List<TabItem<String>> _tabs(SystemProject p) {
    TabItem<String> tab(String id, String label, [int count = 0]) =>
        TabItem(id, label, count: count > 0 ? count : null, key: Key('system-tab-$id'));
    if (p.isInvestment) {
      return [
        tab('ringkasan', 'Investasi', p.returns.length),
        tab('lingkup', 'Ruang lingkup', p.modules.length),
        tab('biaya', 'Biaya dan modal', p.expenses.length),
        tab('dokumen', 'Dokumen', p.documents.length),
      ];
    }
    return [
      tab('ringkasan', 'Ringkasan'),
      tab('penawaran', 'Penawaran', p.quotes.length),
      tab('lingkup', 'Ruang lingkup', p.modules.length + p.changeRequests.length),
      tab('termin', 'Termin dan invoice', p.payments.length),
      tab('langganan', 'Langganan', p.subscriptions.length),
      tab('biaya', 'Biaya', p.expenses.length),
      tab('bagi-hasil', 'Bagi hasil'),
      tab('dokumen', 'Dokumen', p.documents.length),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(systemProjectProvider(widget.id));
    if (!async.hasValue) {
      final missing = async.error is ApiException && (async.error! as ApiException).statusCode == 404;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(title: 'Proyek sistem', back: 'Proyek sistem', onBack: () => context.go('/system-projects')),
          Expanded(
            child: missing
                ? const NotFoundView()
                : async.hasError
                ? ErrorView(error: async.error!, onRetry: () => ref.invalidate(systemProjectProvider(widget.id)))
                : const LoadingView(),
          ),
        ],
      );
    }
    final p = async.requireValue;
    final host = SystemHost(context, ref, p, _go);
    final tabs = _tabs(p);
    final tab = tabs.any((t) => t.value == _tab) ? _tab : 'ringkasan';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: p.name,
          titleKey: const Key('system-title'),
          back: 'Proyek sistem',
          onBack: () => context.go('/system-projects'),
          subtitleWidget: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${p.isInvestment ? 'Partner ' : ''}${p.customer}',
                style: AppFonts.sans(color: context.tokens.textMuted),
              ),
              if (p.isInvestment) const StatusBadge('Investasi', tone: Tone.violet),
              StatusBadge(p.stageName, tone: stageTone(p.stage)),
              if (p.overdue) const StatusBadge('Termin terlambat', tone: Tone.red),
            ],
          ),
          actions: _actions(host),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async => host.refresh(),
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
              children: [
                if (p.isClosed) ...[
                  NoteBox(
                    'Proyek ditandai ${p.stageName.toLowerCase()}. Buka kembali kalau klien melanjutkan.',
                    tone: Tone.red,
                  ),
                  const SizedBox(height: 20),
                ],
                _progress(host),
                const SizedBox(height: 20),
                TabStrip<String>(items: tabs, value: tab, onChanged: _go),
                const SizedBox(height: 20),
                KeyedSubtree(
                  key: ValueKey('system-$tab'),
                  child: switch (tab) {
                    'penawaran' => SystemQuotesTab(host),
                    'lingkup' => SystemScopeTab(host),
                    'termin' => SystemPaymentsTab(host),
                    'langganan' => SystemPlanTab(host),
                    'biaya' => SystemCostsTab(host),
                    'bagi-hasil' => SystemShareTab(host),
                    'dokumen' => SystemDocumentsTab(host),
                    _ => p.isInvestment ? SystemInvestmentTab(host) : SystemOverviewTab(host),
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _actions(SystemHost h) {
    final p = h.p;
    final approved = p.quotes.where((q) => q.status == 'approved').firstOrNull;
    final next = p.nextStage;
    (String, IconData, VoidCallback)? advance() => next == null
        ? null
        : (
            'Lanjut ke ${next.label == 'UAT' ? 'UAT' : next.label.toLowerCase()}',
            HeroiconsOutline.check,
            () => h.setStage(next.value),
          );
    const doc = HeroiconsOutline.documentText;
    final (String, IconData, VoidCallback)? primary;
    if (p.isClosed) {
      primary = (
        'Buka kembali',
        HeroiconsOutline.arrowUturnLeft,
        () async {
          if (await confirmDialog(
            context,
            title: 'Buka kembali',
            message: 'Buka kembali proyek sebagai prospek?',
            confirmText: 'Buka kembali',
            danger: false,
          )) {
            await h.setStage('prospect');
          }
        },
      );
    } else if (p.isInvestment) {
      primary = const ['uat', 'handover'].contains(p.stage) && p.handoverAt == null
          ? ('Catat serah terima', doc, h.handover)
          : p.stage == 'maintenance' || p.handoverAt != null
          ? ('Catat hasil', HeroiconsOutline.plus, h.addReturn)
          : advance();
    } else if (p.needsContract) {
      primary = ('Buat kontrak', doc, h.contract);
    } else if (p.quotes.isEmpty) {
      primary = ('Penawaran baru', HeroiconsOutline.plus, h.createQuote);
    } else if (p.needsHandover && const ['uat', 'handover'].contains(p.stage)) {
      primary = ('Catat BAST', doc, h.handover);
    } else {
      primary = p.stage == 'handover' && p.handoverAt == null ? null : advance();
    }
    Future<void> close(String stage, String title, String message, String confirm) async {
      if (await confirmDialog(context, title: title, message: message, confirmText: confirm, danger: true)) {
        await h.setStage(stage);
      }
    }

    return [
      if (p.isInvestment)
        OutlinedButton(onPressed: h.edit, child: const Text('Ubah'))
      else if (approved != null)
        OutlinedButton(onPressed: () => h.shareQuote(approved), child: const Text('Bagikan penawaran')),
      if (primary != null)
        FilledButton.icon(
          key: const Key('system-primary'),
          onPressed: primary.$3,
          icon: Icon(primary.$2),
          label: Text(primary.$1),
        ),
      RowMenu(outlined: true, tooltip: 'Aksi proyek', [
        MenuAction('Ubah proyek', h.edit),
        if (!p.isClosed) ...[
          MenuAction('Pindah tahap', h.pickStage),
          if (const ['prospect', 'quote'].contains(p.stage))
            MenuAction(
              'Tandai kalah',
              () => close('lost', 'Tandai kalah', 'Tandai proyek kalah atau tidak jadi?', 'Ya, kalah'),
            ),
          MenuAction(
            'Batalkan proyek',
            () => close('cancelled', 'Batalkan proyek', 'Batalkan proyek ini?', 'Ya, batalkan'),
          ),
        ],
        if (h.isAdmin) MenuAction('Hapus proyek', () => _remove(h), danger: true),
      ]),
    ];
  }

  Future<void> _remove(SystemHost h) async {
    if (!await confirmDialog(
      context,
      title: 'Hapus proyek',
      message: 'Hapus proyek "${h.p.name}" beserta semua penawarannya?',
      confirmText: 'Hapus',
      danger: true,
    )) {
      return;
    }
    if (!mounted) return;
    final ok = await runAction(context, () => h.api.delete<dynamic>('/api/system-projects/${h.p.id}'));
    if (!ok || !mounted) return;
    ref.invalidate(systemProjectsProvider);
    context.go('/system-projects');
  }

  // -------------------------------------------------------------------------
  // Panel gelap

  String _currentNote(SystemProject p) {
    final q = p.activeQuote;
    switch (p.stage) {
      case 'prospect':
        return p.text('nextAction').isEmpty ? 'Sedang dibahas' : p.text('nextAction');
      case 'quote':
        if (q?.status != 'sent') return 'Disusun';
        return 'Dikirim ${q!.sentAt == null ? 'ke klien' : dayText(q.sentAt)}';
      case 'deal':
        return p.contractCreated ? 'Kontrak dibuat' : 'Menunggu kontrak';
      case 'development':
        final done = p.modules.where((m) => m.progress >= 100).length;
        return p.modules.isEmpty ? 'Dikerjakan' : '$done dari ${p.modules.length} modul';
      case 'uat':
        return 'Sedang diuji';
      case 'handover':
        if (p.handoverAt != null) return dayText(p.handoverAt);
        if (p.targetHandoverAt == null) return 'Menunggu BAST';
        return p.targetHandoverAt == today() ? 'Target hari ini' : 'Target ${dayText(p.targetHandoverAt)}';
    }
    return '';
  }

  Widget _progress(SystemHost h) {
    final p = h.p;
    final index = p.stageIndex;
    final created = [for (final q in p.quotes) ?q.createdAt]..sort();
    final reached = {
      'prospect': p.day('createdAt'),
      'quote': created.firstOrNull,
      'deal': p.quotes.where((q) => q.status == 'approved').firstOrNull?.approvedAt,
      'development': p.day('startedAt'),
      'handover': p.handoverAt,
    };
    final steps = <StageStep>[
      for (final (i, s) in p.stages.indexed)
        () {
          final last = i == p.stages.length - 1;
          final state = p.isClosed || i > index
              ? StageState.todo
              : i < index || last
              ? StageState.done
              : StageState.current;
          final done = reached[s.value];
          final note = switch (state) {
            StageState.current => _currentNote(p),
            StageState.done when last => p.handoverAt == null ? 'Berjalan' : 'Sejak ${dayText(p.handoverAt)}',
            StageState.done => done == null ? 'Selesai' : dayText(done),
            _ =>
              s.value == 'handover' && p.targetHandoverAt != null && !p.isClosed
                  ? 'Target ${dayText(p.targetHandoverAt)}'
                  : '',
          };
          return (
            label: s.label,
            note: note,
            state: state,
            onTap: p.isClosed || i == index ? null : () => h.moveStage(s),
          );
        }(),
    ];
    final String stageText;
    if (p.isClosed) {
      stageText = p.stage == 'lost' ? 'Proyek kalah' : 'Proyek batal';
    } else if (index < 0) {
      stageText = p.stageName;
    } else {
      final s = steps[index];
      final note = s.note.isEmpty ? '' : ': ${s.note[0].toLowerCase()}${s.note.substring(1)}';
      stageText = 'Tahap ${index + 1} dari ${steps.length}, ${s.label}$note';
    }

    StageFigure fig(String label, String value, {bool bad = false}) => (label: label, value: value, bad: bad);
    double outer = 0, inner = 0;
    var caption = 'terbayar';
    final List<StageFigure> figures;
    if (p.isInvestment) {
      final inv = p.investment;
      final net = asInt(inv['net']);
      outer = asNum(inv['paybackPercent']);
      caption = 'kembali';
      figures = [
        fig('Modal kas', formatIDR(asInt(inv['cashInvested']))),
        fig('Hasil diterima', formatIDR(asInt(inv['returned']))),
        asBool(inv['paidBack'])
            ? fig('Untung bersih', formatIDR(net))
            : fig('Belum kembali', formatIDR(net < 0 ? -net : 0)),
        fig('Nilai kerja tim', formatIDR(asInt(inv['laborValue']))),
      ];
    } else if (p.contractCreated) {
      final margin = p.marginPercent;
      outer = asNum(p.sum('paidPercent')).clamp(0, 100);
      inner = (margin ?? 0).clamp(0, 100).toDouble();
      figures = [
        fig('Nilai kontrak', formatIDR(p.sum('contractValue'))),
        fig('Sudah dibayar', formatIDR(p.sum('paid'))),
        fig('Belum dibayar', formatIDR(p.sum('remaining'))),
        fig(
          margin == null ? 'Laba' : 'Laba, margin $margin%',
          money(p.sum('grossProfit')),
          bad: p.sum('grossProfit') < 0,
        ),
      ];
    } else {
      final q = p.activeQuote;
      figures = [
        fig(q == null ? 'Perkiraan nilai' : 'Nilai penawaran', formatIDR(q?.total ?? asInt(p.j['estimatedValue']))),
        if (q != null) fig('Modul, ${daysText(q.totalDays)} kerja', '${q.moduleCount} modul'),
        if (q != null && q.recurringTotal > 0)
          fig('Berulang per ${cycleWord(q.recurringCycle)}', formatIDR(q.recurringTotal)),
      ];
    }
    return StagePanel(
      steps: steps,
      figures: figures,
      outer: outer / 100,
      inner: p.isInvestment ? null : inner / 100,
      ringValue: '${outer.round()}%',
      ringCaption: caption,
      stageText: stageText,
    );
  }
}
