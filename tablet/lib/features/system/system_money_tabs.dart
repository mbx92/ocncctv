import 'package:flutter/material.dart';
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
import 'system_work_tabs.dart';

// ---------------------------------------------------------------------------
// Termin dan invoice

class SystemPaymentsTab extends StatelessWidget {
  const SystemPaymentsTab(this.h, {super.key});

  final SystemHost h;

  static String _dueNote(SystemPayment p) {
    if (p.isPaid) return p.paidAt == null ? '' : 'dibayar ${dayText(p.paidAt)}';
    if (p.dueDate == null) return '';
    final late = daysBetween(p.dueDate!, today());
    return p.overdue
        ? 'telat $late hari'
        : late == 0
        ? 'hari ini'
        : '';
  }

  static (String, Tone) _status(SystemPayment x) =>
      (paymentStatus(x.status).$1, x.overdue ? Tone.red : paymentStatus(x.status).$2);

  @override
  Widget build(BuildContext context) {
    final p = h.p;
    final unscheduled = p.sum('unscheduled');
    final narrow = isNarrow(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (p.payments.isEmpty)
          const EmptyPanel(
            'Belum ada termin. Termin dibuat otomatis saat kontrak dibuat dari penawaran yang disetujui.',
          )
        else
          AppTable(
            cols: [
              const Col('Termin', flex: 4),
              const Col('Jatuh tempo', flex: 3),
              if (!narrow) ...[const Col('Invoice', flex: 3), const Col('Status', flex: 2)],
              Col('Nilai', flex: narrow ? 4 : 3, right: true),
              const Col('', width: 184, right: true),
            ],
            rows: [
              for (final x in p.payments)
                TableLine(key: Key('payment-${x.id}'), [
                  CellTitle(x.title, subtitle: narrow && x.invoice.isNotEmpty ? x.invoice : x.trigger),
                  CellNote(
                    dayText(x.dueDate ?? (x.isPaid ? x.paidAt : null)),
                    _dueNote(x),
                    noteColor: x.overdue ? dangerText(context) : null,
                  ),
                  if (!narrow) ...[
                    CellNote(x.invoice, x.isPaid ? x.receipt : ''),
                    StatusBadge(_status(x).$1, tone: _status(x).$2),
                    CellMoney(formatIDR(x.amount), strong: true),
                  ] else
                    AmountBadge(formatIDR(x.amount), _status(x)),
                  _actions(x),
                ]),
            ],
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (p.payments.isNotEmpty)
                    Hint(
                      'Terbayar ${formatIDR(p.sum('paid'))} dari ${formatIDR(p.sum('contractValue'))}, '
                      'sisa ${formatIDR(p.sum('remaining'))}.',
                    ),
                  if (unscheduled > 0)
                    Text(
                      '${formatIDR(unscheduled)} belum masuk termin.',
                      style: AppFonts.sans(size: 13, color: noteColor(context, Tone.amber)),
                    ),
                ],
              ),
            ),
            OutlinedButton.icon(
              key: const Key('payment-add'),
              onPressed: () => h.payment(PaymentForm.add),
              icon: const Icon(HeroiconsOutline.plus),
              label: const Text('Tambah termin'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _actions(SystemPayment x) {
    final (label, run) = switch (x.status) {
      'planned' => ('Tagihkan', () => h.payment(PaymentForm.invoice, x)),
      'invoiced' => ('Catat bayar', () => h.payment(PaymentForm.pay, x)),
      _ => ('Kwitansi', () => h.sharePayment(x, receipt: true, open: true)),
    };
    final planned = x.status == 'planned';
    final api = '/api/system-payments/${x.id}';
    return RowActions(
      buttonKey: Key('payment-action-${x.id}'),
      label: label,
      onPressed: run,
      tooltip: 'Aksi ${x.label}',
      menu: [
        if (planned) MenuAction('Catat bayar', () => h.payment(PaymentForm.pay, x)),
        if (x.invoice.isNotEmpty) ...[
          MenuAction('Buka invoice', () => h.sharePayment(x, receipt: false, open: true)),
          MenuAction('Bagikan invoice', () => h.sharePayment(x, receipt: false)),
        ],
        if (x.isPaid && x.receipt.isNotEmpty) MenuAction('Bagikan kwitansi', () => h.sharePayment(x, receipt: true)),
        if (!x.isPaid) MenuAction('Ubah termin', () => h.payment(PaymentForm.edit, x)),
        if (x.isPaid && h.isAdmin)
          MenuAction(
            'Batalkan pembayaran',
            () => h.confirmRun(
              'Batalkan pembayaran',
              'Batalkan pembayaran "${x.label}"? Status kembali ke Ditagihkan, dan nomor kwitansi ${x.receipt} '
                  'dipakai lagi saat pembayaran dicatat ulang.',
              'Ya, batalkan',
              () => h.api.post<dynamic>('$api/unpay'),
            ),
            danger: true,
          ),
        if (x.status == 'invoiced')
          MenuAction(
            'Batalkan invoice',
            () => h.confirmRun(
              'Batalkan invoice',
              'Batalkan invoice ${x.invoice} untuk "${x.label}"? Termin kembali ke Rencana sehingga bisa diubah atau '
                  'dihapus. Tautan invoice yang sudah dibagikan tidak bisa dibuka lagi, dan tagihan berikutnya memakai '
                  'nomor baru.',
              'Ya, batalkan',
              () => h.api.post<dynamic>('$api/void-invoice'),
            ),
            danger: true,
          ),
        if (planned)
          MenuAction(
            'Hapus termin',
            () => h.confirmRun('Hapus termin', 'Hapus termin "${x.label}"?', 'Hapus', () => h.api.delete<dynamic>(api)),
            danger: true,
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Biaya

class SystemCostsTab extends StatelessWidget {
  const SystemCostsTab(this.h, {super.key});

  final SystemHost h;

  @override
  Widget build(BuildContext context) {
    final p = h.p;
    final inv = p.investment;
    final net = asInt(inv['net']);
    final margin = p.marginPercent;
    final cr = p.sum('approvedCrTotal');
    final rows = p.isInvestment
        ? [
            ('Biaya tercatat', p.sum('expenseTotal')),
            ('Hasil diterima', asInt(inv['returned'])),
            (net >= 0 ? 'Untung bersih' : 'Belum kembali', net.abs()),
          ]
        : [
            if (cr > 0) ...[('Penawaran', p.sum('quoteValue')), ('Change request', cr)],
            ('Kontrak', p.sum('contractValue')),
            ('Biaya', p.sum('expenseTotal')),
            (margin == null ? 'Laba' : 'Laba, margin $margin%', p.sum('grossProfit')),
          ];
    return SplitColumns(
      left: [
        if (p.expenses.isEmpty)
          const EmptyPanel('Belum ada biaya. Contohnya server, domain, lisensi, atau upah pengembang.')
        else
          AppTable(
            cols: const [
              Col('Biaya', flex: 5),
              Col('Tanggal', flex: 2),
              Col('Kategori', flex: 3),
              Col('Jumlah', flex: 3, right: true),
            ],
            rows: [
              for (final e in p.expenses)
                TableLine([
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CellTitle(plainText(e.title)),
                      if (e.kind.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        StatusBadge(costKind(e.kind).$1, tone: costKind(e.kind).$2),
                      ],
                    ],
                  ),
                  dayText(e.date),
                  e.category,
                  CellMoney(formatIDR(e.amount), strong: true),
                ]),
            ],
          ),
        Row(
          children: [
            const Expanded(child: Hint('Tercatat juga di Pengeluaran dan masuk laporan.')),
            OutlinedButton.icon(
              key: const Key('cost-add'),
              onPressed: () => h.saved(showSystemCost(context, h.ref, p), 'Biaya dicatat di Pengeluaran.'),
              icon: const Icon(HeroiconsOutline.plus),
              label: const Text('Catat biaya'),
            ),
          ],
        ),
      ],
      right: [
        Panel(
          title: p.isInvestment ? 'Modal kas' : 'Laba proyek',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (k, v) in rows) SumRow(k, money(v), color: v < 0 ? dangerText(context) : null),
              if (!p.isInvestment) ...[
                if (p.sum('estimatedCost') > 0) SumRow('Perkiraan biaya tim', formatIDR(p.sum('estimatedCost'))),
                const SizedBox(height: 8),
                const Hint('Laba dihitung dari kontrak dikurangi biaya yang sudah tercatat.'),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Bagi hasil

class SystemShareTab extends StatelessWidget {
  const SystemShareTab(this.h, {super.key});

  final SystemHost h;

  Future<void> _config(BuildContext context) =>
      h.saved(showShareConfig(context, h.ref, h.p), 'Pengaturan bagi hasil disimpan.');

  Future<void> _put(Json? share, String done) =>
      h.run(() => h.api.put<dynamic>('/api/system-projects/${h.p.id}', body: {'revenueShare': share}), done: done);

  Future<void> _toggleReserve(BuildContext context, RevenueShare r) async {
    final closing = r.reserveClosedAt == null;
    if (!await confirmDialog(
      context,
      title: closing ? 'Tutup cadangan' : 'Buka cadangan',
      message: closing
          ? 'Tutup cadangan pemeliharaan? Sisa ${formatIDR(r.amount('reserveBalance'))} akan dibagi '
                '${decimal(r.percent)}% ke ${r.partner}.'
          : 'Buka lagi cadangan pemeliharaan? Sisa cadangan tidak lagi ikut dibagi sampai ditutup kembali.',
      confirmText: closing ? 'Tutup dan bagi' : 'Buka lagi',
      danger: false,
    )) {
      return;
    }
    await _put({
      for (final k in const ['partnerName', 'sharePercent', 'reserve', 'reserveUntil', 'notes']) k: r.j[k],
      'reserveClosedAt': closing ? toYmd(today()) : null,
    }, closing ? 'Cadangan ditutup, sisa ikut dibagi.' : 'Cadangan dibuka lagi.');
  }

  @override
  Widget build(BuildContext context) {
    final r = h.p.share;
    if (r == null) {
      return Panel(
        child: EmptyState(
          icon: HeroiconsOutline.users,
          title: 'Belum ada bagi hasil',
          text:
              'Dikerjakan bersama rekan? Atur persentase bagiannya dan cadangan pemeliharaan. '
              'Hak rekan dihitung dari setiap pembayaran klien yang masuk.',
          action: FilledButton.icon(
            key: const Key('share-config'),
            onPressed: () => _config(context),
            icon: const Icon(HeroiconsOutline.plus),
            label: const Text('Atur bagi hasil'),
          ),
        ),
      );
    }
    final t = context.tokens;
    final paidOut = r.amount('paidOut');
    final status = r.owed > 0
        ? (paidOut > 0 ? 'Kurang bayar' : 'Belum dibayar', Tone.amber)
        : r.owed < 0
        ? ('Lebih bayar', Tone.red)
        : r.amount('partnerEarned') > 0
        ? ('Lunas', Tone.green)
        : ('Belum ada hak', Tone.gray);
    final dist = r.amount('distributable');
    final costs = r.amount('projectCosts');
    final accrued = r.amount('reserveAccrued');
    final adjust = dist - (r.amount('received') - accrued - costs);
    final split = <(String, int, int?)>[
      ('Pembayaran klien', r.amount('received'), r.amount('contractValue')),
      ('Dikurangi cadangan', -accrued, -r.amount('reserve')),
      ('Dikurangi biaya proyek', -costs, -costs),
      if (adjust != 0) (r.reserveClosed ? 'Sisa cadangan dibagi' : 'Kekurangan cadangan', adjust, null),
      ('Laba dibagi', dist < 0 ? 0 : dist, r.amount('finalDistributable')),
    ];
    final history = h.p.expenses.where((e) => e.kind.isNotEmpty).toList();
    Widget num(String text, bool strong) => SizedBox(
      width: 150,
      child: Text(
        text,
        textAlign: TextAlign.right,
        style: AppFonts.sans(weight: strong ? FontWeight.w600 : FontWeight.w500, color: t.text),
      ),
    );
    final reserveUntil = r.reserveUntil == null ? '' : ' sampai ${formatDate(r.reserveUntil!)}';
    final closed = r.reserveClosedAt == null ? '' : ', ditutup ${formatDate(r.reserveClosedAt!)}';
    return SplitColumns(
      left: [
        AppTable(
          cols: const [
            Col('Penerima', flex: 4),
            Col('Porsi', flex: 2),
            Col('Status', flex: 3),
            Col('Sampai sekarang', flex: 3, right: true),
            Col('Bila lunas', flex: 3, right: true),
          ],
          rows: [
            TableLine([
              const CellTitle('Kas usaha', subtitle: 'Bagian kita'),
              '${decimal(100 - r.percent)}%',
              const StatusBadge('Masuk kas', tone: Tone.accent),
              CellMoney(money(r.amount('ownEarned')), strong: true),
              CellMoney(money(r.amount('ownFinal'))),
            ]),
            TableLine([
              CellTitle(r.partner, subtitle: 'Sudah dibayar ${formatIDR(paidOut)}'),
              '${decimal(r.percent)}%',
              StatusBadge(status.$1, tone: status.$2),
              CellMoney(money(r.amount('partnerEarned')), strong: true),
              CellMoney(money(r.amount('partnerFinal'))),
            ]),
          ],
        ),
        Panel(
          title: 'Cara menghitung',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Spacer(),
                  SizedBox(width: 150, child: SmallLabel('Sampai sekarang', textAlign: TextAlign.right)),
                  SizedBox(width: 150, child: SmallLabel('Bila lunas', textAlign: TextAlign.right)),
                ],
              ),
              for (final (i, (label, now, full)) in split.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: AppFonts.sans(
                            weight: i == split.length - 1 ? FontWeight.w600 : FontWeight.w400,
                            color: i == split.length - 1 ? t.text : t.textMuted,
                          ),
                        ),
                      ),
                      num(money(now), i == split.length - 1),
                      num(full == null ? '-' : money(full), i == split.length - 1),
                    ],
                  ),
                ),
              if (r.notes.isNotEmpty) ...[Divider(height: 24, color: t.border), BodyText(r.notes)],
            ],
          ),
        ),
        Panel(
          title: 'Riwayat',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (history.isEmpty) const Hint('Belum ada pembayaran ke rekan atau biaya pemeliharaan.'),
              for (final e in history)
                ListLine(
                  title: plainText(e.title),
                  subtitle: dayText(e.date),
                  trailing: AmountBadge(formatIDR(e.amount), costKind(e.kind)),
                ),
              const SizedBox(height: 8),
              const Hint('Semua catatan di sini juga masuk Pengeluaran.'),
            ],
          ),
        ),
      ],
      right: [
        NightPanel(
          title: 'Hak ${r.partner}',
          trailing: LinkAction('Atur', night: true, onTap: () => _config(context)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SumRow(
                '${decimal(r.percent)}% dari ${formatIDR(dist < 0 ? 0 : dist)}',
                money(r.amount('partnerEarned')),
                night: true,
              ),
              SumRow('Sudah dibayar', formatIDR(paidOut), night: true),
              SumRow(r.owed < 0 ? 'Lebih bayar' : 'Belum dibayar', formatIDR(r.owed.abs()), night: true, strong: true),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('share-pay'),
                onPressed: () => h.saved(
                  showShareCost(context, h.ref, h.p, payout: true),
                  'Pembayaran ke rekan dicatat di Pengeluaran.',
                ),
                icon: const Icon(HeroiconsOutline.banknotes),
                label: Text('Bayar ${r.partner}', overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
        if (r.owed < 0) const NoteBox('Kelebihan bayar diperhitungkan di termin berikutnya.', tone: Tone.amber),
        Panel(
          title: 'Cadangan pemeliharaan',
          trailing: r.amount('reserve') > 0
              ? LinkAction(r.reserveClosed ? 'Buka lagi' : 'Tutup', onTap: () => _toggleReserve(context, r))
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SumRow('Terkumpul', formatIDR(accrued)),
              SumRow('Terpakai', formatIDR(r.amount('maintenanceSpent'))),
              SumRow(
                'Sisa',
                money(r.amount('reserveBalance')),
                color: r.amount('reserveBalance') < 0 ? dangerText(context) : null,
              ),
              const SizedBox(height: 8),
              Hint('Rencana ${formatIDR(r.amount('reserve'))}$reserveUntil$closed.'),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () =>
                      h.saved(showShareCost(context, h.ref, h.p, payout: false), 'Biaya pemeliharaan dicatat.'),
                  icon: const Icon(HeroiconsOutline.plus),
                  label: const Text('Catat biaya'),
                ),
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: LinkAction(
            'Hapus bagi hasil',
            danger: true,
            onTap: () => h.confirmRun(
              'Hapus bagi hasil',
              'Hapus pengaturan bagi hasil? Catatan pembayaran ke rekan tetap ada di Pengeluaran.',
              'Hapus',
              () => h.api.put<dynamic>('/api/system-projects/${h.p.id}', body: {'revenueShare': null}),
              done: 'Bagi hasil dihapus.',
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Investasi

class SystemInvestmentTab extends StatelessWidget {
  const SystemInvestmentTab(this.h, {super.key});

  final SystemHost h;

  static Tone _kindTone(String k) => switch (k) {
    'fixed' => Tone.accent,
    'buyout' => Tone.violet,
    _ => Tone.green,
  };

  @override
  Widget build(BuildContext context) {
    final p = h.p;
    final t = context.tokens;
    final inv = p.investment;
    final sc = p.scheme;
    final net = asInt(inv['net']);
    final months = asInt(inv['monthsToPayback']);
    final avg = asInt(inv['avgMonthly']);
    final terms = p.text('partnerTerms');
    final costs = p.expenses;
    final facts = sc == null
        ? const <(String, String, String)>[]
        : [
            (
              'Setoran minimum',
              sc.minMonthly > 0 ? formatIDR(sc.minMonthly) : 'Tidak ada',
              sc.minMonthly > 0 ? 'per bulan' : '',
            ),
            (
              'Bagi hasil',
              sc.sharePercent > 0 ? '${decimal(sc.sharePercent)}% ${sc.baseWord}' : 'Tidak ada',
              sc.sharePercent > 0 && sc.minMonthly > 0 ? 'diambil yang lebih besar' : '',
            ),
            ('Jatuh tempo', 'Tanggal ${sc.dueDay}', 'bulan berikutnya'),
            (
              'Harga beli putus',
              sc.buyoutMultiplier > 0 ? formatIDR(sc.buyoutPrice(inv)) : 'Tidak ada',
              sc.buyoutMultiplier > 0 ? 'bila hari ini' : '',
            ),
          ];
    return SplitColumns(
      left: [
        Panel(
          title: 'Skema dengan partner',
          trailing: LinkAction(
            sc == null ? 'Susun skema' : 'Atur skema',
            key: const Key('scheme-edit'),
            onTap: () => h.saved(showSchemeForm(context, h.ref, p), 'Skema disimpan.'),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (facts.isNotEmpty) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, (label, value, note)) in facts.indexed) ...[
                      if (i > 0) const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [SmallLabel(label), const SizedBox(height: 2), CellNote(value, note, strong: true)],
                        ),
                      ),
                    ],
                  ],
                ),
                Divider(height: 32, color: t.border),
              ],
              if (terms.isEmpty)
                const Hint(
                  'Kesepakatannya belum dicatat. Susun skema untuk mengisi setoran minimum, bagi hasil, '
                  'dan harga beli putus.',
                )
              else ...[
                BodyText(terms),
                const SizedBox(height: 12),
                LinkAction('Ubah teks', onTap: h.edit),
              ],
            ],
          ),
        ),
        if (p.returns.isEmpty)
          const EmptyPanel('Belum ada hasil yang diterima.')
        else
          AppTable(
            title: 'Hasil dari partner',
            trailing: Hint('${p.returns.length} setoran, ${formatIDR(asInt(inv['returned']))}'),
            cols: const [
              Col('Periode', flex: 4),
              Col('Diterima', flex: 2),
              Col('Jenis', flex: 3),
              Col('Nominal', flex: 3, right: true),
              Col('', width: 64),
            ],
            footer: const Hint('Tiap hasil dicatat sebagai pendapatan dan kas masuk pada tanggal diterima.'),
            rows: [
              for (final r in p.returns)
                TableLine([
                  CellTitle(r.title, subtitle: r.notes),
                  dayText(r.date),
                  StatusBadge(optionLabel(returnKinds, r.kind), tone: _kindTone(r.kind)),
                  CellMoney(formatIDR(r.amount), strong: true),
                  RowMenu(tooltip: 'Aksi ${r.title}', [
                    MenuAction('Ubah', () => h.addReturn(r)),
                    if (h.isAdmin)
                      MenuAction(
                        'Hapus',
                        () => h.confirmRun(
                          'Hapus hasil',
                          'Hapus catatan hasil ${formatIDR(r.amount)} tanggal '
                              '${r.date == null ? '-' : formatDate(r.date!)}?',
                          'Hapus',
                          () => h.api.delete<dynamic>('/api/system-investment-returns/${r.id}'),
                        ),
                        danger: true,
                      ),
                  ]),
                ]),
            ],
          ),
      ],
      right: [
        InfoPanel('Kapan balik modal', [
          ('Rata-rata setoran', avg > 0 ? formatIDR(avg) : '-'),
          net >= 0 ? ('Untung bersih', formatIDR(net)) : ('Masih kurang', formatIDR(-net)),
          (
            'Perkiraan',
            asBool(inv['paidBack'])
                ? 'Sudah balik modal'
                : months > 0
                ? '$months bulan lagi'
                : 'Belum bisa dihitung',
          ),
        ]),
        InfoPanel(
          'Modal kas',
          [
            for (final e in costs.take(5)) (plainText(e.title), formatIDR(e.amount)),
            if (costs.length > 5)
              ('${costs.length - 5} biaya lain', formatIDR(costs.skip(5).fold<int>(0, (s, e) => s + e.amount))),
          ],
          trailing: LinkAction('Buka biaya', onTap: () => h.go('biaya')),
          footer: costs.isEmpty ? 'Belum ada biaya yang ditautkan ke proyek ini.' : null,
        ),
        if (projectInfo(p).isNotEmpty)
          InfoPanel('Info proyek', projectInfo(p), trailing: LinkAction('Ubah', onTap: h.edit)),
        ...projectNotes(p),
        const NoteBox('Nilai kerja tim dicatat sebagai informasi, tidak ikut hitungan balik modal.'),
      ],
    );
  }
}
