import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/json.dart';
import '../../core/providers.dart';
import '../../widgets/common.dart';
import '../../widgets/form_sheet.dart';
import '../system/row_fields.dart';
import '../system/system_dialogs.dart' show SumBox;
import 'subscription_data.dart';

Json _blankItem() => {'name': '', 'description': '', 'amount': 0, 'costAmount': 0};

/// Daftar item yang ditagih: nama, harga, dan biaya internal. [current] menampilkan selisih tarif.
List<Widget> itemFields(FormFields f, List<Json> items, {required String cycleWord, int? current}) {
  final total = items.fold<int>(0, (s, i) => s + asInt(i['amount']));
  final diff = total - (current ?? total);
  void changed() => f.set('_items', total);
  return [
    Row(
      children: [
        const Expanded(child: PanelTitle('Yang ditagih')),
        OutlinedButton.icon(
          key: const Key('item-add'),
          onPressed: () {
            items.add(_blankItem());
            changed();
          },
          icon: const Icon(HeroiconsOutline.plus),
          label: const Text('Item'),
        ),
      ],
    ),
    Column(
      children: [
        Row(
          children: [
            const Expanded(child: SmallLabel('Item')),
            SizedBox(width: 158, child: SmallLabel('Harga per $cycleWord')),
            const SizedBox(width: 206, child: SmallLabel('Biaya internal')),
          ],
        ),
        for (final (i, it) in items.indexed)
          Padding(
            key: ObjectKey(it),
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Expanded(
                  child: RowField(
                    it,
                    'name',
                    hint: 'Hosting dan pemeliharaan',
                    fieldKey: Key('item-name-$i'),
                    onChanged: changed,
                  ),
                ),
                for (final k in const ['amount', 'costAmount']) ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 150,
                    child: RowField(it, k, input: RowInput.money, fieldKey: Key('item-$k-$i'), onChanged: changed),
                  ),
                ],
                if (items.length > 1)
                  RemoveRow('Hapus item ${i + 1}', () {
                    items.remove(it);
                    changed();
                  })
                else
                  const SizedBox(width: 48),
              ],
            ),
          ),
      ],
    ),
    SumBox([
      if (current != null) ...[
        ('Tarif sekarang', formatIDR(current)),
        if (diff != 0) (diff > 0 ? 'Kenaikan' : 'Penurunan', formatIDR(diff.abs())),
      ],
      (current == null ? 'Total per $cycleWord' : 'Tarif baru', formatIDR(total)),
    ]),
  ];
}

String _word(FormFields f) => f.value<String>('cycle') == 'yearly' ? 'tahun' : 'bulan';

void _checkItems(List<Json> items) {
  if (items.any((i) => asStr(i['name']).isEmpty)) throw ApiException('Nama item belum diisi.');
}

/// Langganan manual. Hasilnya id langganan baru.
Future<int?> showNewSubscription(BuildContext context, WidgetRef ref) {
  final items = [_blankItem()];
  return showFormSheet<int>(
    context,
    title: 'Langganan manual',
    subtitle: 'Klien dan jatuh tempo yang sama digabung dalam satu invoice',
    width: 720,
    fields: (f) => [
      f.text('name', 'Nama layanan', hint: 'Pemeliharaan sistem kasir', required: true),
      FieldPair(
        f.text('customerName', 'Klien', required: true),
        f.text('customerContact', 'Kontak klien', hint: 'Nomor WhatsApp'),
      ),
      FieldPair(
        f.select('cycle', 'Siklus', cycleOptions, initial: 'monthly', required: true),
        f.date('anchorDate', 'Jatuh tempo pertama', initial: today(), required: true),
      ),
      ...itemFields(f, items, cycleWord: _word(f)),
      f.text('notes', 'Catatan internal', hint: 'Opsional', lines: 2),
    ],
    onSave: (f) async {
      _checkItems(items);
      final res = await ref
          .read(apiClientProvider)
          .post<dynamic>(
            '/api/subscriptions',
            body: {
              for (final k in const ['name', 'customerName', 'customerContact', 'notes']) k: f.str(k),
              'cycle': f.value<String>('cycle'),
              'anchorDate': f.ymd('anchorDate'),
              'items': items,
            },
          );
      return asInt(asMap(res)['id']);
    },
  );
}

/// Siklus, tanggal pertama, dan item hanya bisa diubah sebelum periode pertama ditagih.
Future<bool?> showEditSubscription(BuildContext context, WidgetRef ref, Subscription s) {
  final open = s.periodsBilled == 0;
  final items = [for (final i in s.items) i.draft];
  return showFormSheet<bool>(
    context,
    title: 'Ubah langganan',
    width: 720,
    fields: (f) => [
      f.text('name', 'Nama layanan', initial: s.name, required: true),
      FieldPair(
        f.text('customerName', 'Klien', initial: s.customer, required: true),
        f.text('customerContact', 'Kontak klien', initial: s.contact, hint: 'Nomor WhatsApp'),
      ),
      if (open)
        FieldPair(
          f.select('cycle', 'Siklus', cycleOptions, initial: s.cycle, required: true),
          f.date('anchorDate', 'Jatuh tempo pertama', initial: s.anchor, required: true),
        ),
      f.date('endDate', 'Berakhir', initial: s.endDate, empty: 'Opsional'),
      if (open)
        ...itemFields(f, items, cycleWord: _word(f))
      else
        const NoteBox(
          'Item dan tarif sudah pernah ditagih. Pakai Ubah tarif supaya perubahan berlaku periode berikutnya '
          'dan tercatat di riwayat.',
        ),
      f.text('notes', 'Catatan internal', initial: s.notes, hint: 'Opsional', lines: 2),
    ],
    onSave: (f) async {
      if (open) _checkItems(items);
      await ref
          .read(apiClientProvider)
          .put<dynamic>(
            '/api/subscriptions/${s.id}',
            body: {
              for (final k in const ['name', 'customerName', 'customerContact', 'notes']) k: f.str(k),
              'endDate': f.ymd('endDate'),
              if (open) ...{'cycle': f.value<String>('cycle'), 'anchorDate': f.ymd('anchorDate'), 'items': items},
            },
          );
      return true;
    },
  );
}

Future<bool?> showRateForm(BuildContext context, WidgetRef ref, Subscription s) {
  final items = [for (final i in s.items) i.draft];
  final options = s.rateChangeOptions;
  return showFormSheet<bool>(
    context,
    title: 'Ubah tarif',
    subtitle: 'Berlaku mulai periode yang belum ditagih. Invoice yang sudah terbit tidak berubah.',
    width: 720,
    saveLabel: 'Jadwalkan',
    saveIcon: HeroiconsOutline.calendar,
    canSave: (f) => f.value<String>('effectiveFrom') != null,
    fields: (f) => [
      FieldPair(
        f.date(
          'noticeDate',
          'Tanggal pemberitahuan',
          initial: today(),
          required: true,
          help: 'Paling lambat $noticeMinDays hari sebelum berlaku',
        ),
        f.select(
          'effectiveFrom',
          'Berlaku mulai',
          [for (final d in options) SelectOption(toYmd(d), formatDate(d))],
          initial: options.isEmpty ? null : toYmd(options.first),
          hint: 'Pilih tanggal',
          required: true,
        ),
      ),
      ...itemFields(f, items, cycleWord: s.cycleWord, current: s.amount),
      f.text('reason', 'Alasan, tampil di surat', hint: 'Kenaikan biaya server'),
    ],
    onSave: (f) async {
      _checkItems(items);
      await ref
          .read(apiClientProvider)
          .post<dynamic>(
            '/api/subscriptions/${s.id}/rate-changes',
            body: {
              'noticeDate': f.ymd('noticeDate'),
              'effectiveFrom': f.value<String>('effectiveFrom'),
              'reason': f.str('reason'),
              'items': items,
            },
          );
      return true;
    },
  );
}

/// Catat pelunasan satu invoice. Hasilnya nomor kwitansi.
Future<String?> showSubscriptionPay(
  BuildContext context,
  WidgetRef ref, {
  required int id,
  required String number,
  required String customer,
  required int total,
}) => showFormSheet<String>(
  context,
  title: 'Catat pembayaran',
  subtitle: '$number, $customer, ${formatIDR(total)}',
  saveLabel: 'Lunas',
  fields: (f) => [
    FieldPair(
      f.date('date', 'Tanggal bayar', initial: today(), required: true),
      f.select('method', 'Metode', subscriptionPayMethods, initial: 'transfer', required: true),
    ),
  ],
  onSave: (f) async => asStr(
    asMap(
      await ref
          .read(apiClientProvider)
          .post<dynamic>(
            '/api/subscription-invoices/$id/pay',
            body: {'date': f.ymd('date'), 'method': f.value<String>('method')},
          ),
    )['receiptNumber'],
  ),
);

// ---------------------------------------------------------------------------
// Blokir layanan

Future<bool?> showLinkApp(BuildContext context, WidgetRef ref, Subscription s, List<Json> apps) {
  final free = apps.where((a) => !asBool(a['linked'])).toList();
  return showFormSheet<bool>(
    context,
    title: 'Hubungkan aplikasi',
    subtitle: s.customer,
    saveLabel: 'Hubungkan',
    canSave: (f) => f.value<String>('uuid') != null,
    fields: (f) => [
      if (free.isEmpty)
        const NoteBox('Semua aplikasi sudah terhubung.', tone: Tone.gray)
      else
        f.select('uuid', 'Aplikasi di Coolify', [
          for (final a in free) SelectOption(asStr(a['uuid']), asStr(a['name']), subtitle: asStr(a['domain'])),
        ], hint: 'Pilih aplikasi'),
      NoteBox(
        'Pastikan ini aplikasi milik ${s.customer}. Satu aplikasi hanya bisa terhubung ke satu langganan.',
        tone: Tone.gray,
      ),
    ],
    onSave: (f) async {
      await ref
          .read(apiClientProvider)
          .post<dynamic>('/api/subscriptions/${s.id}/service/apps', body: {'uuid': f.value<String>('uuid')});
      return true;
    },
  );
}

Future<bool?> showBlockConfig(BuildContext context, WidgetRef ref, Subscription s, ServiceInfo sv) {
  final c = sv.config;
  return showFormSheet<bool>(
    context,
    title: 'Pengaturan blokir',
    subtitle: s.customer,
    fields: (f) {
      final until = f.day('exemptUntil');
      return [
        f.toggle(
          'enabled',
          'Blokir otomatis',
          text: 'Bila mati, layanan hanya bisa ditangguhkan manual',
          initial: c.enabled,
        ),
        FieldPair(
          f.number(
            'warnDays',
            'Peringatan',
            initial: c.warnDays.toDouble(),
            unit: 'hari',
            help: 'setelah jatuh tempo',
            required: true,
          ),
          f.number(
            'suspendDays',
            'Tangguhkan',
            initial: c.suspendDays.toDouble(),
            unit: 'hari',
            help: 'setelah jatuh tempo',
            required: true,
          ),
        ),
        f.select(
          'mode',
          'Cara memblokir',
          [for (final e in blockModes.entries) SelectOption(e.key, e.value.$1)],
          initial: c.mode,
          help: blockModes[f.value<String>('mode') ?? c.mode]?.$2,
        ),
        f.date(
          'exemptUntil',
          'Jangan blokir sampai',
          initial: c.exemptUntil,
          empty: 'Opsional',
          help: sv.anySuspended && sv.autoResume && sv.suspendedBy == 'auto' && until != null && !until.isBefore(sv.now)
              ? 'Layanan yang sedang ditangguhkan akan dibuka pada pengecekan berikutnya.'
              : null,
        ),
        f.toggle(
          'graceNotice',
          'Halaman masa tenggang',
          text:
              'Pengunjung melihat hitungan hari sekali sehari, lalu bisa lanjut. Perlu Traefik di servernya '
              'dan tidak tampil selama mode uji.',
          initial: c.graceNotice,
          enabled: f.on('enabled'),
        ),
      ];
    },
    onSave: (f) async {
      await ref
          .read(apiClientProvider)
          .put<dynamic>(
            '/api/subscriptions/${s.id}/service',
            body: {
              'enabled': f.on('enabled'),
              'warnDays': f.num('warnDays').round(),
              'suspendDays': f.num('suspendDays').round(),
              'mode': f.value<String>('mode'),
              'exemptUntil': f.ymd('exemptUntil'),
              'graceNotice': f.on('graceNotice'),
            },
          );
      return true;
    },
  );
}
