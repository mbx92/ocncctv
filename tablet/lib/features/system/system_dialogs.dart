import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/json.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/form_sheet.dart';
import '../../widgets/row_menu.dart';
import 'system_data.dart';

const payMethods = [
  SelectOption('transfer', 'Transfer'),
  SelectOption('cash', 'Tunai'),
  SelectOption('other', 'Lainnya'),
];

const _models = [
  SelectOption('sale', 'Dijual ke klien', subtitle: 'Penawaran, kontrak, lalu termin pembayaran'),
  SelectOption('investment', 'Investasi', subtitle: 'Diserahkan ke partner. Modal sendiri, hasil dari partner'),
];

/// Proyek sistem baru. Hasilnya id proyek.
Future<int?> showNewSystemProject(BuildContext context, WidgetRef ref, {bool investment = false}) => showFormSheet<int>(
  context,
  title: 'Proyek sistem baru',
  saveLabel: 'Buat proyek',
  width: 600,
  fields: (f) {
    final model = f.value<String>('businessModel') ?? (investment ? 'investment' : 'sale');
    final inv = model == 'investment';
    return [
      for (final m in _models)
        SelectableTile(
          key: Key('f-model-${m.value}'),
          selected: m.value == model,
          onTap: () => f.set('businessModel', m.value),
          child: _ModelText(m),
        ),
      f.text('name', 'Nama proyek', required: true, hint: inv ? 'Aplikasi reservasi' : 'Sistem kasir dan stok'),
      FieldPair(
        f.text('customerName', inv ? 'Partner' : 'Klien', required: true, hint: 'Nama usaha'),
        f.text('customerContact', inv ? 'Kontak partner' : 'Kontak klien', hint: 'Nama atau nomor HP'),
      ),
      FieldPair(f.text('kind', 'Jenis sistem', hint: 'Aplikasi web'), f.text('picName', 'PIC internal')),
      if (!inv) f.money('estimatedValue', 'Perkiraan nilai', help: 'Opsional'),
      FieldPair(
        f.text('nextAction', 'Langkah berikutnya', hint: 'Bahas kebutuhan'),
        f.date('nextActionDate', 'Tanggal'),
      ),
    ];
  },
  onSave: (f) async {
    final model = f.value<String>('businessModel') ?? (investment ? 'investment' : 'sale');
    final j = await ref
        .read(apiClientProvider)
        .post<dynamic>(
          '/api/system-projects',
          body: {
            'businessModel': model,
            for (final k in const ['name', 'customerName', 'customerContact', 'kind', 'picName', 'nextAction'])
              k: f.str(k),
            'estimatedValue': model == 'investment' || f.amount('estimatedValue') == 0
                ? null
                : f.amount('estimatedValue'),
            'nextActionDate': f.ymd('nextActionDate'),
          },
        );
    return asInt(asMap(j)['id']);
  },
);

class _ModelText extends StatelessWidget {
  const _ModelText(this.option);

  final SelectOption<String> option;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          option.label,
          style: AppFonts.sans(weight: FontWeight.w600, color: t.text),
        ),
        Text(option.subtitle!, style: AppFonts.sans(size: 12, color: t.textMuted, height: 1.4)),
      ],
    );
  }
}

/// Ubah semua keterangan proyek. true bila tersimpan.
Future<bool?> showEditSystemProject(BuildContext context, WidgetRef ref, SystemProject p) => showFormSheet<bool>(
  context,
  title: 'Ubah proyek',
  width: 680,
  fields: (f) {
    final inv = (f.value<String>('businessModel') ?? p.text('businessModel')) == 'investment';
    return [
      FieldPair(
        f.text('name', 'Nama proyek', initial: p.name, required: true),
        f.select(
          'businessModel',
          'Jenis proyek',
          _models,
          initial: p.isInvestment ? 'investment' : 'sale',
          required: true,
        ),
      ),
      FieldPair(
        f.text('customerName', inv ? 'Partner' : 'Klien', initial: p.customer, required: true),
        f.text('customerContact', inv ? 'Kontak partner' : 'Kontak klien', initial: p.contact),
      ),
      f.text('customerAddress', inv ? 'Alamat partner' : 'Alamat klien', initial: p.text('customerAddress')),
      if (inv) ...[
        f.text(
          'partnerTerms',
          'Skema dengan partner',
          initial: p.text('partnerTerms'),
          lines: 3,
          hint: 'Bagi hasil 5% omzet, minimal Rp 1.000.000 per bulan',
        ),
        f.money(
          'laborValue',
          'Nilai kerja tim',
          initial: asInt(p.j['laborValue']),
          help: 'Perkiraan nilai waktu tim sendiri. Tidak memotong kas.',
        ),
      ],
      FieldPair(
        f.text('kind', 'Jenis sistem', initial: p.text('kind')),
        f.text('picName', 'PIC internal', initial: p.text('picName')),
      ),
      f.text('team', 'Tim', initial: p.text('team'), hint: 'Nama pengembang, desainer'),
      if (inv)
        f.text('contractNumber', 'Nomor perjanjian', initial: p.text('contractNumber'))
      else
        FieldPair(
          f.money('estimatedValue', 'Perkiraan nilai', initial: asInt(p.j['estimatedValue'])),
          f.text('contractNumber', 'Nomor kontrak', initial: p.text('contractNumber')),
        ),
      FieldPair(
        f.text('nextAction', 'Langkah berikutnya', initial: p.text('nextAction')),
        f.date('nextActionDate', 'Tanggal', initial: p.day('nextActionDate')),
      ),
      FieldPair(
        f.date('startedAt', 'Mulai pengerjaan', initial: p.day('startedAt')),
        f.date('targetHandoverAt', 'Target serah terima', initial: p.targetHandoverAt),
      ),
      f.date('handoverAt', 'Tanggal serah terima (BAST)', initial: p.handoverAt, empty: 'Belum ada'),
      f.text('description', 'Kebutuhan', initial: p.text('description'), lines: 3),
      f.text('notes', 'Catatan internal', initial: p.text('notes'), lines: 2, hint: 'Hanya terlihat oleh tim'),
    ];
  },
  onSave: (f) async {
    final inv = f.value<String>('businessModel') == 'investment';
    int? orNull(int v) => v == 0 ? null : v;
    await ref
        .read(apiClientProvider)
        .put<dynamic>(
          '/api/system-projects/${p.id}',
          body: {
            'businessModel': f.value<String>('businessModel'),
            for (final k in const [
              'name',
              'customerName',
              'customerContact',
              'customerAddress',
              'kind',
              'picName',
              'team',
              'contractNumber',
              'nextAction',
              'description',
              'notes',
            ])
              k: f.str(k),
            for (final k in const ['nextActionDate', 'startedAt', 'targetHandoverAt', 'handoverAt']) k: f.ymd(k),
            // Kolom yang tidak tampil untuk jenis ini tidak ikut dikirim, jadi nilainya tetap.
            if (inv) ...{'partnerTerms': f.str('partnerTerms'), 'laborValue': orNull(f.amount('laborValue'))},
            if (!inv) 'estimatedValue': orNull(f.amount('estimatedValue')),
          },
        );
    return true;
  },
);

/// Pilih tahap tujuan; null bila batal.
Future<Stage?> showStagePicker(BuildContext context, SystemProject p) => showDialog<Stage>(
  context: context,
  builder: (dialog) => AlertDialog(
    title: const Text('Pindah tahap'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, s) in p.stages.indexed)
              ListLine(
                title: s.label,
                last: i == p.stages.length - 1,
                trailing: s.value == p.stage ? const StatusBadge('Sekarang', tone: Tone.accent) : null,
                onTap: s.value == p.stage ? null : () => Navigator.pop(dialog, s),
              ),
          ],
        ),
      ),
    ),
    actions: [OutlinedButton(onPressed: () => Navigator.pop(dialog), child: const Text('Batal'))],
  ),
);

Future<bool?> showContractForm(BuildContext context, WidgetRef ref, SystemProject p) => showFormSheet<bool>(
  context,
  title: 'Buat kontrak',
  subtitle: 'Dari ${p.approvedQuoteText}, ${p.dialogSubtitle}',
  saveLabel: 'Buat kontrak',
  saveIcon: HeroiconsOutline.documentText,
  fields: (f) => [
    f.text(
      'contractNumber',
      'Nomor kontrak atau SPK',
      initial: p.text('contractNumber'),
      hint: 'KTR/${asStr(p.approvedQuote?['number'])}',
    ),
    FieldPair(
      f.date('startedAt', 'Mulai pengerjaan', initial: p.day('startedAt') ?? today()),
      f.date('targetHandoverAt', 'Target serah terima', initial: p.targetHandoverAt),
    ),
    const NoteBox('Termin pembayaran dan modul disalin dari penawaran. Proyek pindah ke tahap Pengembangan.'),
  ],
  onSave: (f) async {
    await ref
        .read(apiClientProvider)
        .post<dynamic>(
          '/api/system-projects/${p.id}/contract',
          body: {
            'contractNumber': f.str('contractNumber'),
            'startedAt': f.ymd('startedAt'),
            'targetHandoverAt': f.ymd('targetHandoverAt'),
          },
        );
    return true;
  },
);

/// Catat BAST. Hasilnya true bila langganan ikut dibuat, false bila tidak, null bila batal.
Future<bool?> showHandoverForm(BuildContext context, WidgetRef ref, SystemProject p) {
  final recurring = p.isInvestment ? 0 : p.sum('recurringTotal');
  var anchorTouched = false;
  return showFormSheet<bool>(
    context,
    title: p.isInvestment ? 'Serah terima ke partner' : 'Serah terima (BAST)',
    subtitle: p.dialogSubtitle,
    saveLabel: 'Catat BAST',
    saveIcon: HeroiconsOutline.documentText,
    fields: (f) => [
      f.date(
        'handoverAt',
        'Tanggal BAST',
        initial: today(),
        required: true,
        onChanged: (d) {
          if (!anchorTouched) f.set('anchorDate', d);
        },
      ),
      if (p.isInvestment)
        const NoteBox(
          'Proyek pindah ke tahap Berjalan di partner. Setelah itu, catat setiap hasil lewat tombol Catat hasil.',
        )
      else if (recurring > 0) ...[
        f.check(
          'createSubscription',
          'Buat langganan pemeliharaan ${formatIDR(recurring)} per ${cycleWord(p.recurringCycle)}',
          subtitle: 'Dari biaya berulang di penawaran yang disetujui',
          initial: true,
        ),
        if (f.on('createSubscription'))
          f.date(
            'anchorDate',
            'Jatuh tempo pertama',
            initial: f.day('handoverAt') ?? today(),
            required: true,
            onChanged: (_) => anchorTouched = true,
            help: 'Tagihan dibuat otomatis 7 hari sebelum jatuh tempo dan digabung per klien.',
          ),
      ] else
        const NoteBox(
          'Penawaran yang disetujui tidak punya biaya berulang, jadi tidak ada langganan yang dibuat.',
          tone: Tone.gray,
        ),
    ],
    onSave: (f) async {
      final create = recurring > 0 && f.on('createSubscription');
      final r = asMap(
        await ref
            .read(apiClientProvider)
            .post<dynamic>(
              '/api/system-projects/${p.id}/handover',
              body: {
                'handoverAt': f.ymd('handoverAt'),
                'anchorDate': create ? f.ymd('anchorDate') : f.ymd('handoverAt'),
                'createSubscription': create,
              },
            ),
      );
      return r['subscription'] != null;
    },
  );
}

// ---------------------------------------------------------------------------
// Termin

enum PaymentForm { invoice, pay, edit, add }

Future<bool?> showSystemPayment(
  BuildContext context,
  WidgetRef ref,
  SystemProject p,
  PaymentForm type, [
  SystemPayment? pay,
]) {
  final api = ref.read(apiClientProvider);
  final locked = type == PaymentForm.edit && pay!.status != 'planned';
  return showFormSheet<bool>(
    context,
    title: switch (type) {
      PaymentForm.invoice => 'Terbitkan invoice',
      PaymentForm.pay => 'Catat pembayaran',
      PaymentForm.edit => 'Ubah termin',
      PaymentForm.add => 'Tambah termin',
    },
    subtitle: pay == null ? p.dialogSubtitle : '${pay.label}, ${formatIDR(pay.amount)}',
    saveLabel: switch (type) {
      PaymentForm.invoice => 'Terbitkan',
      PaymentForm.pay => 'Lunas',
      PaymentForm.edit => 'Simpan',
      PaymentForm.add => 'Tambah',
    },
    saveIcon: switch (type) {
      PaymentForm.invoice => HeroiconsOutline.documentText,
      PaymentForm.add => HeroiconsOutline.plus,
      _ => HeroiconsOutline.check,
    },
    fields: (f) => switch (type) {
      PaymentForm.invoice => [
        FieldPair(
          f.date('date', 'Tanggal invoice', initial: today(), required: true),
          f.date('dueDate', 'Jatuh tempo', initial: pay!.dueDate ?? addDays(today(), 14)),
        ),
        const Hint('Nomor invoice dibuat otomatis dan tidak berubah lagi.'),
      ],
      PaymentForm.pay => [
        FieldPair(
          f.date('date', 'Tanggal bayar', initial: today(), required: true),
          f.select('method', 'Metode', payMethods, initial: 'transfer', required: true),
        ),
        Hint(
          'Kwitansi diterbitkan otomatis.'
          '${pay!.status == 'planned' ? ' Invoice juga dibuat karena termin ini belum ditagihkan.' : ''}',
        ),
      ],
      _ => [
        f.text('label', 'Nama termin', initial: pay?.label ?? '', hint: 'Pelunasan', required: true),
        f.text('trigger', 'Pemicu', initial: pay?.trigger ?? '', hint: 'Selesai UAT'),
        FieldPair(
          f.money(
            'amount',
            'Nominal',
            initial: pay?.amount ?? p.sum('unscheduled'),
            required: true,
            enabled: !locked,
            help: locked ? 'Terkunci karena invoicenya sudah terbit.' : null,
          ),
          f.date('dueDate', 'Jatuh tempo', initial: pay?.dueDate),
        ),
      ],
    },
    onSave: (f) async {
      switch (type) {
        case PaymentForm.invoice:
          await api.post<dynamic>(
            '/api/system-payments/${pay!.id}/invoice',
            body: {'date': f.ymd('date'), 'dueDate': f.ymd('dueDate')},
          );
        case PaymentForm.pay:
          await api.post<dynamic>(
            '/api/system-payments/${pay!.id}/pay',
            body: {'date': f.ymd('date'), 'method': f.value<String>('method')},
          );
        case PaymentForm.edit || PaymentForm.add:
          final body = {
            'label': f.str('label'),
            'trigger': f.str('trigger'),
            'amount': f.amount('amount'),
            'dueDate': f.ymd('dueDate'),
            if (pay != null) 'notes': pay.notes,
          };
          pay == null
              ? await api.post<dynamic>('/api/system-projects/${p.id}/payments', body: body)
              : await api.put<dynamic>('/api/system-payments/${pay.id}', body: body);
      }
      return true;
    },
  );
}

// ---------------------------------------------------------------------------
// Modul dan change request

Future<bool?> showAddModule(BuildContext context, WidgetRef ref, SystemProject p) => showFormSheet<bool>(
  context,
  title: 'Tambah modul pengerjaan',
  subtitle: p.dialogSubtitle,
  saveLabel: 'Tambah',
  saveIcon: HeroiconsOutline.plus,
  fields: (f) => [
    f.text('name', 'Nama modul', hint: 'Cetak label harga', required: true),
    f.text('description', 'Keterangan', hint: 'Opsional'),
    FieldPair(f.money('price', 'Nilai, bobot progres'), f.number('days', 'Perkiraan hari', unit: 'hari')),
    const NoteBox('Modul di sini tidak menambah tagihan. Untuk tambahan berbayar, pakai Change request.'),
  ],
  onSave: (f) async {
    await ref
        .read(apiClientProvider)
        .post<dynamic>(
          '/api/system-projects/${p.id}/modules',
          body: {
            'name': f.str('name'),
            'description': f.str('description'),
            'price': f.amount('price'),
            'days': f.num('days'),
          },
        );
    return true;
  },
);

Future<bool?> showChangeRequestForm(BuildContext context, WidgetRef ref, SystemProject p, [ChangeRequest? cr]) async {
  List<SystemRole> roles;
  try {
    roles = (await ref.read(systemRolesProvider.future)).where((r) => r.active).toList();
  } catch (_) {
    roles = const []; // Tanpa tarif peran, nilainya tetap bisa diisi sendiri.
  }
  if (!context.mounted) return null;
  return showFormSheet<bool>(
    context,
    title: cr == null ? 'Change request baru' : 'Ubah ${cr.code}',
    subtitle: p.dialogSubtitle,
    fields: (f) {
      final role = roles.where((r) => r.id == f.value<int>('role')).firstOrNull;
      return [
        f.text('title', 'Judul perubahan', initial: cr?.title ?? '', hint: 'Laporan per cabang', required: true),
        f.text('description', 'Rincian', initial: cr?.description ?? '', lines: 3),
        f.text('requestedBy', 'Diminta oleh', initial: cr?.requestedBy ?? '', hint: 'Nama di pihak klien'),
        FieldPair(
          f.number('days', 'Hari', initial: cr == null || cr.days == 0 ? null : cr.days, unit: 'hari'),
          f.select(
            'role',
            'Tarif peran',
            [for (final r in roles) SelectOption(r.id, r.name, subtitle: '${formatIDR(r.dayRate)} per hari')],
            initial: roles.firstOrNull?.id,
            hint: 'Pilih peran',
          ),
        ),
        if (role != null)
          Row(
            children: [
              Expanded(child: Hint('${formatIDR(role.dayRate)} per hari')),
              OutlinedButton(
                key: const Key('cr-estimate'),
                onPressed: f.num('days') <= 0
                    ? null
                    : () => f.setAmount('amount', (f.num('days') * role.dayRate).round()),
                child: const Text('Hitung nilainya'),
              ),
            ],
          ),
        f.money('amount', 'Nilai ke klien', initial: cr?.amount ?? 0),
      ];
    },
    onSave: (f) async {
      final api = ref.read(apiClientProvider);
      final body = {
        for (final k in const ['title', 'description', 'requestedBy']) k: f.str(k),
        'days': f.num('days'),
        'amount': f.amount('amount'),
      };
      cr == null
          ? await api.post<dynamic>('/api/system-projects/${p.id}/change-requests', body: body)
          : await api.put<dynamic>('/api/system-change-requests/${cr.id}', body: body);
      return true;
    },
  );
}

Future<bool?> showApproveChange(BuildContext context, WidgetRef ref, ChangeRequest cr) => showFormSheet<bool>(
  context,
  title: 'Setujui ${cr.code}',
  subtitle: '${cr.title}, ${formatIDR(cr.amount)}',
  saveLabel: 'Setujui',
  fields: (f) => [
    f.check('addModule', 'Tambah ke daftar modul dan progres', initial: true),
    if (cr.amount > 0)
      f.check('addPayment', 'Buat termin tagihan ${formatIDR(cr.amount)}', initial: true)
    else
      const Hint('Tanpa nilai, jadi tidak ada termin yang dibuat.'),
    if (f.on('addPayment')) f.text('trigger', 'Pemicu termin', initial: 'Saat change request disetujui'),
  ],
  onSave: (f) async {
    await ref
        .read(apiClientProvider)
        .post<dynamic>(
          '/api/system-change-requests/${cr.id}/decide',
          body: {
            'status': 'approved',
            'addModule': f.on('addModule'),
            'addPayment': f.on('addPayment'),
            'paymentTrigger': f.str('trigger'),
          },
        );
    return true;
  },
);

// ---------------------------------------------------------------------------
// Biaya, bagi hasil, dokumen

Future<bool?> showSystemCost(BuildContext context, WidgetRef ref, SystemProject p) async {
  final List<SelectOption<String>> categories;
  try {
    categories = await ref.read(projectCostCategoriesProvider.future);
  } catch (_) {
    if (context.mounted) showMessage(context, 'Kategori pengeluaran gagal dimuat.', error: true);
    return null;
  }
  if (!context.mounted) return null;
  return showFormSheet<bool>(
    context,
    title: 'Catat biaya proyek',
    subtitle: p.dialogSubtitle,
    fields: (f) => [
      FieldPair(
        f.date('date', 'Tanggal', initial: today(), required: true),
        f.select(
          'category',
          'Kategori',
          categories,
          initial: categories.any((c) => c.value == 'other') ? 'other' : categories.firstOrNull?.value,
          required: true,
        ),
      ),
      f.text('description', 'Keterangan', hint: 'Sewa server 3 bulan', required: true),
      f.money('amount', 'Jumlah', required: true),
    ],
    onSave: (f) async {
      await ref
          .read(apiClientProvider)
          .post<dynamic>(
            '/api/expenses',
            body: {
              'date': f.ymd('date'),
              'category': f.value<String>('category'),
              'description': f.str('description'),
              'amount': f.amount('amount'),
              'systemProjectId': p.id,
            },
          );
      return true;
    },
  );
}

/// Bayar bagian rekan ([payout]) atau biaya pemeliharaan dari cadangan.
Future<bool?> showShareCost(BuildContext context, WidgetRef ref, SystemProject p, {required bool payout}) {
  final r = p.share!;
  final owed = r.owed > 0 ? r.owed : 0;
  return showFormSheet<bool>(
    context,
    title: payout ? 'Bayar bagian ${r.partner}' : 'Biaya pemeliharaan',
    subtitle: p.dialogSubtitle,
    fields: (f) => [
      FieldPair(
        f.date('date', 'Tanggal', initial: today(), required: true),
        f.money('amount', 'Jumlah', initial: payout ? owed : 0, required: true),
      ),
      f.text(
        'description',
        'Keterangan',
        initial: payout ? 'Bagi hasil ${r.partner}, ${p.name}' : '',
        hint: 'Perpanjang server 3 bulan',
        required: true,
      ),
      NoteBox(
        payout
            ? 'Belum dibayar ${formatIDR(owed)}. Tercatat di Pengeluaran, kategori Bagi hasil rekan.'
            : 'Diambil dari cadangan, sisa ${money(r.amount('reserveBalance'))}. Tercatat di Pengeluaran.',
      ),
    ],
    onSave: (f) async {
      await ref
          .read(apiClientProvider)
          .post<dynamic>(
            '/api/expenses',
            body: {
              'date': f.ymd('date'),
              'amount': f.amount('amount'),
              'description': f.str('description'),
              'category': payout ? 'partner_share' : 'other',
              'systemProjectId': p.id,
              'systemCostKind': payout ? 'partner_payout' : 'maintenance',
            },
          );
      return true;
    },
  );
}

Future<bool?> showShareConfig(BuildContext context, WidgetRef ref, SystemProject p) {
  final r = p.share;
  return showFormSheet<bool>(
    context,
    title: 'Bagi hasil dengan rekan',
    subtitle: p.dialogSubtitle,
    fields: (f) {
      final costs = r?.amount('projectCosts') ?? p.sum('expenseTotal');
      final reserve = f.amount('reserve');
      final dist = (p.sum('contractValue') - reserve - costs).clamp(0, 1 << 52);
      final part = (dist * f.num('sharePercent').clamp(0, 100) / 100).round();
      return [
        FieldPair(
          f.text('partnerName', 'Nama rekan', initial: asStr(r?.j['partnerName']), required: true),
          f.number('sharePercent', 'Bagian rekan', initial: r?.percent ?? 50, unit: '%', required: true),
        ),
        FieldPair(
          f.money('reserve', 'Cadangan pemeliharaan', initial: r?.amount('reserve') ?? 0),
          f.date('reserveUntil', 'Pemeliharaan sampai', initial: r?.reserveUntil, empty: 'Opsional'),
        ),
        f.text(
          'notes',
          'Catatan kesepakatan',
          initial: r?.notes ?? '',
          lines: 2,
          hint: 'Cadangan hanya untuk biaya server dan pihak ketiga',
        ),
        SumBox([
          ('Laba dibagi', formatIDR(dist)),
          ('Bagian ${f.str('partnerName').isEmpty ? 'rekan' : f.str('partnerName')}', formatIDR(part)),
          ('Bagian kita', formatIDR(dist - part)),
        ]),
        const Hint('Perkiraan bila kontrak lunas dan cadangan habis terpakai.'),
      ];
    },
    onSave: (f) async {
      await ref
          .read(apiClientProvider)
          .put<dynamic>(
            '/api/system-projects/${p.id}',
            body: {
              'revenueShare': {
                'partnerName': f.str('partnerName'),
                'sharePercent': f.num('sharePercent'),
                'reserve': f.amount('reserve'),
                'reserveUntil': f.ymd('reserveUntil'),
                'reserveClosedAt': r?.j['reserveClosedAt'],
                'notes': f.str('notes'),
              },
            },
          );
      return true;
    },
  );
}

/// Kotak jumlah di dalam dialog; baris terakhir ditebalkan.
class SumBox extends StatelessWidget {
  const SumBox(this.rows, {super.key, this.totalLast = true});

  final List<(String, String)> rows;
  final bool totalLast;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(color: t.surfaceMuted, borderRadius: BorderRadius.circular(t.radiusControl)),
      child: Column(
        children: [for (final (i, (k, v)) in rows.indexed) SumRow(k, v, strong: totalLast && i == rows.length - 1)],
      ),
    );
  }
}

Future<bool?> showDocumentLink(BuildContext context, WidgetRef ref, SystemProject p) => showFormSheet<bool>(
  context,
  title: 'Simpan tautan',
  subtitle: p.dialogSubtitle,
  saveIcon: HeroiconsOutline.link,
  fields: (f) => [
    f.text('url', 'Alamat tautan', hint: 'https://', required: true, keyboard: TextInputType.url),
    f.text('title', 'Judul', hint: 'Desain layar'),
    f.select('kind', 'Jenis', documentKinds, initial: 'design', required: true),
  ],
  onSave: (f) async {
    await ref
        .read(apiClientProvider)
        .post<dynamic>(
          '/api/system-projects/${p.id}/documents',
          body: {'url': f.str('url'), 'title': f.str('title'), 'kind': f.value<String>('kind')},
        );
    return true;
  },
);

// ---------------------------------------------------------------------------
// Investasi

Future<bool?> showReturnForm(BuildContext context, WidgetRef ref, SystemProject p, [InvestmentReturn? r]) {
  final sc = p.scheme;
  final last = p.returns.firstOrNull;
  void calculate(FormFields f) {
    final base = f.amount('base');
    if (sc == null || base == 0) return;
    final c = sc.payment(base);
    f.setAmount('amount', c.amount);
    f.setText('notes', c.note);
    f.set('kind', c.kind);
  }

  return showFormSheet<bool>(
    context,
    title: r == null ? 'Catat hasil dari partner' : 'Ubah hasil',
    subtitle: p.dialogSubtitle,
    fields: (f) {
      final kind = f.value<String>('kind') ?? r?.kind;
      final base = f.amount('base');
      final share = sc != null && sc.sharePercent > 0 && kind != 'buyout' ? sc : null;
      return [
        if (share != null) ...[
          f.money(
            'base',
            '${share.shareBase == 'profit' ? 'Laba bersih' : 'Omzet'} partner periode ini',
            help: 'Opsional, untuk menghitung setoran otomatis.',
            onChanged: () => calculate(f),
          ),
          if (base > 0)
            SumBox([
              ('${decimal(share.sharePercent)}% dari ${share.baseWord}', formatIDR(share.payment(base).share)),
              if (share.minMonthly > 0) ('Setoran minimum', formatIDR(share.minMonthly)),
              ('Setoran', formatIDR(share.payment(base).amount)),
            ]),
        ],
        FieldPair(
          f.select(
            'kind',
            'Jenis',
            returnKinds,
            initial:
                r?.kind ?? (sc != null ? (sc.minMonthly > 0 ? 'fixed' : 'profit_share') : last?.kind) ?? 'profit_share',
            required: true,
          ),
          f.money(
            'amount',
            'Nominal',
            initial: r?.amount ?? (sc != null && sc.minMonthly > 0 ? sc.minMonthly : last?.amount ?? 0),
            required: true,
          ),
        ),
        FieldPair(
          f.date('date', 'Tanggal diterima', initial: r?.date ?? today(), required: true),
          f.text(
            'period',
            'Periode',
            initial: r?.period ?? '',
            hint: f.day('date') == null ? null : formatDate(f.day('date')!).split(' ').skip(1).join(' '),
          ),
        ),
        f.text('notes', 'Catatan', initial: r?.notes ?? '', hint: 'Opsional'),
      ];
    },
    onSave: (f) async {
      final api = ref.read(apiClientProvider);
      final body = {
        'date': f.ymd('date'),
        'amount': f.amount('amount'),
        'kind': f.value<String>('kind'),
        'period': f.str('period'),
        'notes': f.str('notes'),
      };
      r == null
          ? await api.post<dynamic>('/api/system-projects/${p.id}/returns', body: body)
          : await api.put<dynamic>('/api/system-investment-returns/${r.id}', body: body);
      return true;
    },
  );
}

Future<bool?> showSchemeForm(BuildContext context, WidgetRef ref, SystemProject p) {
  final s = p.scheme ?? Scheme(const {});
  Scheme read(FormFields f) => Scheme({
    'minMonthly': f.amount('minMonthly'),
    'sharePercent': f.num('sharePercent'),
    'shareBase': f.value<String>('shareBase'),
    'dueDay': f.num('dueDay').round().clamp(1, 28),
    'hostingBy': f.value<String>('hostingBy'),
    'buyoutMultiplier': f.num('buyoutMultiplier'),
    'buyoutDeductReturns': f.on('buyoutDeductReturns'),
    'contractYears': f.num('contractYears').round(),
    'lateMonths': f.num('lateMonths').round(),
    'codeOwnedByUs': f.on('codeOwnedByUs'),
    'bugfixFree': f.on('bugfixFree'),
    'extra': f.str('extra'),
  });
  return showFormSheet<bool>(
    context,
    title: 'Skema investasi',
    subtitle: p.dialogSubtitle,
    saveLabel: 'Simpan skema',
    width: 680,
    fields: (f) {
      // Kolom dibangun dulu supaya nilai awalnya terbaca di pratinjau.
      final fields = [
        FieldPair(
          f.money('minMonthly', 'Setoran minimum per bulan', initial: s.minMonthly, help: '0 berarti tanpa minimum'),
          f.number('sharePercent', 'Bagi hasil', initial: s.sharePercent, unit: '%', help: '0 berarti setoran tetap'),
        ),
        FieldPair(
          f.select('shareBase', 'Dihitung dari', shareBases, initial: s.shareBase, required: true),
          f.number('dueDay', 'Jatuh tempo, tanggal', initial: s.dueDay.toDouble(), required: true),
        ),
        f.select('hostingBy', 'Biaya server dan domain', hostingOptions, initial: s.hostingBy, required: true),
        FieldPair(
          f.number('buyoutMultiplier', 'Beli putus, kali modal', initial: s.buyoutMultiplier, unit: 'kali'),
          f.number('contractYears', 'Jangka waktu', initial: s.contractYears.toDouble(), unit: 'tahun'),
        ),
        f.number('lateMonths', 'Tangguhkan bila telat', initial: s.lateMonths.toDouble(), unit: 'bulan'),
        f.check(
          'buyoutDeductReturns',
          'Harga beli putus dikurangi hasil yang sudah diterima',
          initial: s.buyoutDeductReturns,
        ),
        f.check(
          'codeOwnedByUs',
          'Kode sumber tetap milik kami',
          subtitle: 'Partner hanya punya hak pakai',
          initial: s.codeOwnedByUs,
        ),
        f.check('bugfixFree', 'Perbaikan bug gratis, fitur baru ditagih terpisah', initial: s.bugfixFree),
        f.text('extra', 'Ketentuan tambahan', initial: s.extra, lines: 2, hint: 'Opsional'),
      ];
      final now = read(f);
      return [
        ...fields,
        SumBox(totalLast: false, [
          (
            'Minimum terlampaui saat ${now.baseWord}',
            now.sharePercent > 0 && now.minMonthly > 0
                ? formatIDR((now.minMonthly * 100 / now.sharePercent).ceil())
                : '-',
          ),
          ('Beli putus bila hari ini', now.buyoutMultiplier > 0 ? formatIDR(now.buyoutPrice(p.investment)) : '-'),
        ]),
        Labeled('Pratinjau perjanjian', BodyText(now.agreement)),
        f.check(
          'overwrite',
          'Ganti teks skema dengan pratinjau ini',
          subtitle: f.on('overwrite') ? null : 'Teks lama tetap dipakai',
          initial: true,
        ),
      ];
    },
    onSave: (f) async {
      final now = read(f);
      await ref
          .read(apiClientProvider)
          .put<dynamic>(
            '/api/system-projects/${p.id}',
            body: {'partnerScheme': now.j, if (f.on('overwrite')) 'partnerTerms': now.agreement},
          );
      return true;
    },
  );
}
