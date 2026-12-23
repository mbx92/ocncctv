import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import 'rab_detail_data.dart';

/// Jenis dokumen publik: penawaran (`/q/<token>`), invoice (`/i/<token>`), paket (`/p/<token>`),
/// atau kwitansi (`/k/<token>`).
enum ShareKind {
  quote('quotes', 'penawaran'),
  invoice('invoices', 'invoice'),
  package('packages', 'paket'),
  receipt('receipts', 'kwitansi');

  const ShareKind(this.apiPath, this.noun);

  final String apiPath;
  final String noun;
}

/// Alamat lengkap untuk tautan publik (halaman + PDF-nya).
class ShareUrls {
  ShareUrls(String server, this.link, {this.kind = ShareKind.quote})
    : page = Uri.parse('$server${link.path}'),
      pdf = Uri.parse('$server/api/public/${kind.apiPath}/${link.token}/pdf');

  final ShareLink link;
  final ShareKind kind;
  final Uri page;
  final Uri pdf;

  /// PDF tampilan resmi (kop surat lengkap).
  Uri get officialPdf => pdf.replace(queryParameters: {'tampilan': 'resmi'});

  Uri whatsapp({required String customer, required String title, required String business}) {
    final text = 'Halo $customer, berikut ${kind.noun} "$title" dari $business:\n$page';
    return Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}');
  }
}

ShareUrls shareUrls(WidgetRef ref, ShareLink link, {ShareKind kind = ShareKind.quote}) =>
    ShareUrls(ref.read(serverUrlProvider), link, kind: kind);

Future<void> openOrWarn(BuildContext context, WidgetRef ref, Uri uri, String what) async {
  final ok = await ref.read(urlOpenerProvider)(uri).catchError((_) => false);
  if (!ok && context.mounted) showMessage(context, 'Tidak bisa membuka $what di perangkat ini.', error: true);
}

/// Dialog "Bagikan": salin tautan, kirim via WhatsApp, atau buka PDF.
Future<void> showShareDialog(
  BuildContext context,
  WidgetRef ref, {
  required ShareLink link,
  required String customer,
  required String title,
  String business = 'OCN',
  ShareKind kind = ShareKind.quote,
}) {
  final urls = shareUrls(ref, link, kind: kind);
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final t = dialogContext.tokens;
      return AlertDialog(
        title: Text('Bagikan ${kind.noun}'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Pelanggan bisa membuka ${kind.noun} ini tanpa login.${link.expiresAt == null ? '' : ' Berlaku sampai ${formatDate(link.expiresAt!)}.'}',
                style: AppFonts.sans(size: 13, color: t.textMuted),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: t.surfaceMuted,
                  border: Border.all(color: t.border),
                  borderRadius: BorderRadius.circular(t.radiusControl),
                ),
                child: SelectableText(
                  urls.page.toString(),
                  key: const Key('share-url'),
                  style: AppFonts.sans(color: t.text),
                ),
              ),
            ],
          ),
        ),
        actions: [
          OutlinedButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Tutup')),
          OutlinedButton(
            key: const Key('share-pdf'),
            onPressed: () => openOrWarn(dialogContext, ref, urls.pdf, 'PDF'),
            child: const Text('Buka PDF'),
          ),
          OutlinedButton(
            key: const Key('share-copy'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: urls.page.toString()));
              if (dialogContext.mounted) showMessage(dialogContext, 'Tautan disalin', info: true);
            },
            child: const Text('Salin tautan'),
          ),
          FilledButton.icon(
            key: const Key('share-wa'),
            onPressed: () => openOrWarn(
              dialogContext,
              ref,
              urls.whatsapp(customer: customer, title: title, business: business),
              'WhatsApp',
            ),
            icon: const Icon(HeroiconsOutline.chatBubbleOvalLeft),
            label: const Text('WhatsApp'),
          ),
        ],
      );
    },
  );
}
