import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/json.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../access/access_data.dart' show whatsappUri;
import '../rab/rab_detail_data.dart' show errorText;
import '../rab/rab_share.dart' show openOrWarn;

/// Buat tautan dokumen klien (penawaran, invoice, kwitansi, surat) lalu buka atau bagikan.
Future<void> shareDocument(
  BuildContext context,
  WidgetRef ref,
  String endpoint, {
  required String title,
  Json body = const {},
  String contact = '',
  bool open = false,
}) async {
  final Json res;
  try {
    res = asMap(await ref.read(apiClientProvider).post<dynamic>(endpoint, body: body));
  } catch (e) {
    if (context.mounted) showMessage(context, errorText(e), error: true);
    return;
  }
  if (!context.mounted) return;
  final uri = Uri.parse(ref.read(serverUrlProvider)).resolve(asStr(res['path']));
  if (open) return openOrWarn(context, ref, uri, 'dokumen');
  await showDialog<void>(
    context: context,
    builder: (dialog) {
      final t = dialog.tokens;
      return AlertDialog(
        title: Text('Bagikan ${title.isEmpty ? 'dokumen' : title}'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Klien bisa membuka tautan ini tanpa login. Berlaku ${asInt(res['ttlDays'])} hari.',
                style: AppFonts.sans(color: t.textMuted, height: 1.45),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: t.surfaceMuted, borderRadius: BorderRadius.circular(t.radiusControl)),
                child: SelectableText('$uri', maxLines: 2, style: AppFonts.sans(size: 13, color: t.text)),
              ),
            ],
          ),
        ),
        actions: [
          OutlinedButton(onPressed: () => openOrWarn(dialog, ref, uri, 'dokumen'), child: const Text('Buka')),
          OutlinedButton(
            key: const Key('doc-copy'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: '$uri'));
              if (dialog.mounted) showMessage(dialog, 'Tautan disalin', info: true);
            },
            child: const Text('Salin tautan'),
          ),
          FilledButton.icon(
            key: const Key('doc-wa'),
            onPressed: () => openOrWarn(dialog, ref, whatsappUri(contact, '$title\n$uri'), 'WhatsApp'),
            icon: const Icon(HeroiconsOutline.chatBubbleOvalLeft),
            label: const Text('WhatsApp'),
          ),
        ],
      );
    },
  );
}

/// Jalankan perubahan ke server; kesalahannya tampil sebagai pesan. true bila berhasil.
Future<bool> runAction(BuildContext context, Future<void> Function() action, {String? done}) async {
  try {
    await action();
  } catch (e) {
    if (context.mounted) showMessage(context, errorText(e), error: true);
    return false;
  }
  if (done != null && context.mounted) showMessage(context, done);
  return true;
}
