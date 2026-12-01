import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Pelanggan bisa membuka ${kind.noun} ini tanpa login.',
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
                  style: AppFonts.mono(size: 13, color: t.text),
                ),
              ),
              if (link.expiresAt != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Berlaku sampai ${formatDate(link.expiresAt!)}',
                  style: AppFonts.sans(size: 12, color: t.textMuted),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => openOrWarn(dialogContext, ref, urls.pdf, 'PDF'),
            icon: const Icon(Icons.download_outlined, size: 18),
            label: const Text('PDF'),
          ),
          OutlinedButton.icon(
            key: const Key('share-copy'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: urls.page.toString()));
              if (dialogContext.mounted) showMessage(dialogContext, 'Tautan disalin', info: true);
            },
            icon: const Icon(Icons.copy_outlined, size: 18),
            label: const Text('Salin'),
          ),
          FilledButton.icon(
            key: const Key('share-wa'),
            onPressed: () => openOrWarn(
              dialogContext,
              ref,
              urls.whatsapp(customer: customer, title: title, business: business),
              'WhatsApp',
            ),
            icon: const Icon(Icons.chat_outlined, size: 18),
            label: const Text('Kirim via WhatsApp'),
          ),
        ],
      );
    },
  );
}

/// Warna teks & chip margin di panel gelap ringkasan / total.
const onDarkMuted = Color(0xB3FFFFFF);
const onDarkFaint = Color(0x80FFFFFF);
const marginChipBg = Color(0xFF1D3B38);
const marginChipFg = Color(0xFF5EEAD4);
const marginChipBgNeg = Color(0xFF4A2224);
const marginChipFgNeg = Palette.red300;
