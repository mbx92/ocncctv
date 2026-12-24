import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/json.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/form_sheet.dart';
import '../../widgets/row_menu.dart';
import '../rab/rab_share.dart' show openOrWarn;
import '../subscriptions/subscription_data.dart' show subscriptionsProvider;
import '../system/document_share.dart' show runAction;
import 'server_data.dart';

/// Bilah pemakaian: label, isi, dan angkanya. Peringatan ditandai warna.
class UsageBar extends StatelessWidget {
  const UsageBar(this.u, {super.key, this.night = false});

  final Usage u;
  final bool night;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final muted = night ? NightPanel.muted : t.textMuted;
    final text = night ? NightPanel.text : t.text;
    final amber = night ? Palette.amber400 : noteColor(context, Tone.amber)!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Text(u.label, style: AppFonts.sans(color: muted)),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                minHeight: 6,
                value: ((u.percent ?? 0) / 100).clamp(0, 1),
                color: u.warn
                    ? amber
                    : night
                    ? Accent.c400
                    : Accent.c500,
                backgroundColor: night ? InkColor.c700 : t.border,
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 102,
            child: Text.rich(
              TextSpan(
                text: u.percent == null ? '-' : '${u.percent!.round()}%',
                style: AppFonts.sans(weight: FontWeight.w600, color: u.warn ? amber : text),
                children: [
                  if (u.percent != null && u.note.isNotEmpty)
                    TextSpan(
                      text: '  ${u.note}',
                      style: AppFonts.sans(size: 13, color: u.warn ? amber : muted),
                    ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class MetricsOff extends StatelessWidget {
  const MetricsOff(this.metrics, {super.key, this.night = false});

  final ServerMetrics metrics;
  final bool night;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      text: '${metrics.offText.$1} ',
      style: AppFonts.sans(
        size: 13,
        weight: FontWeight.w600,
        color: night ? NightPanel.text : context.tokens.text,
        height: 1.45,
      ),
      children: [
        TextSpan(
          text: metrics.offText.$2,
          style: AppFonts.sans(size: 13, color: night ? NightPanel.muted : context.tokens.textMuted, height: 1.45),
        ),
      ],
    ),
  );
}

/// Panel geser dari kanan untuk rincian aplikasi dan server.
Future<void> showSidePanel(BuildContext context, {required WidgetBuilder builder}) => showGeneralDialog<void>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Tutup',
  barrierColor: Colors.black54,
  transitionDuration: const Duration(milliseconds: 200),
  transitionBuilder: (_, a, _, child) => SlideTransition(
    position: Tween(
      begin: const Offset(1, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: a, curve: Curves.easeOut)),
    child: child,
  ),
  pageBuilder: (context, _, _) => Align(
    alignment: Alignment.centerRight,
    child: Material(
      color: context.tokens.surface,
      child: SizedBox(
        width: 540,
        height: double.infinity,
        child: SafeArea(left: false, child: Builder(builder: builder)),
      ),
    ),
  ),
);

class SidePanelBody extends StatelessWidget {
  const SidePanelBody({
    super.key,
    required this.title,
    required this.badge,
    required this.subtitle,
    required this.children,
  });

  final String title;
  final Widget badge;
  final Widget subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(28, 24, 16, 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        title,
                        key: const Key('side-title'),
                        style: AppFonts.sans(size: 20, weight: FontWeight.w600, color: context.tokens.text),
                      ),
                      badge,
                    ],
                  ),
                  const SizedBox(height: 4),
                  subtitle,
                ],
              ),
            ),
            IconButton(
              key: const Key('side-close'),
              tooltip: 'Tutup',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(HeroiconsOutline.xMark, size: 22),
            ),
          ],
        ),
      ),
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(28, 4, 28, 28), children: children),
      ),
    ],
  );
}

/// Nyalakan, restart, atau hentikan aplikasi, dengan konfirmasi. true bila terkirim.
Future<bool> runCoolifyAction(BuildContext context, WidgetRef ref, CoolApp app, String action) async {
  final (title, text, ok) = switch (action) {
    'start' => ('Nyalakan aplikasi', 'Nyalakan aplikasi ini? Coolify akan menjalankan deploy.', 'Nyalakan'),
    'restart' => ('Restart aplikasi', 'Restart aplikasi ini? Situsnya bisa terputus beberapa detik.', 'Restart'),
    _ => ('Hentikan aplikasi', 'Hentikan aplikasi ini? Situsnya tidak bisa dibuka sampai dinyalakan lagi.', 'Hentikan'),
  };
  if (!await confirmDialog(
    context,
    title: title,
    message: '${app.name}: $text',
    confirmText: ok,
    danger: action == 'stop',
  )) {
    return false;
  }
  if (!context.mounted) return false;
  return runAction(
    context,
    () => ref.read(apiClientProvider).post<dynamic>('/api/coolify/apps/${app.uuid}/$action'),
    done: 'Permintaan dikirim ke Coolify. Status menyusul beberapa detik lagi.',
  );
}

/// Hubungkan satu aplikasi ke langganan yang sudah ada. true bila tersimpan.
Future<bool> linkSubscription(BuildContext context, WidgetRef ref, CoolApp app) async {
  final api = ref.read(apiClientProvider);
  final subs = <SelectOption<int>>[];
  final loaded = await runAction(context, () async {
    for (final s in await ref.read(subscriptionsProvider.future)) {
      if (s.status != 'ended') subs.add(SelectOption(s.id, s.customer, subtitle: s.name));
    }
  });
  if (!loaded || !context.mounted) return false;
  final ok = await showFormSheet<bool>(
    context,
    title: 'Hubungkan langganan',
    subtitle: '${app.name} akan ikut aturan blokir langganan ini kalau tagihannya telat.',
    saveLabel: 'Hubungkan',
    canSave: (f) => f.value<int>('subscription') != null,
    fields: (f) => [
      if (subs.isEmpty)
        const NoteBox('Belum ada langganan. Buat dulu di menu Sistem, bagian Langganan.', tone: Tone.gray)
      else
        f.select('subscription', 'Langganan', subs, hint: 'Pilih klien', required: true),
    ],
    onSave: (f) async {
      await api.post<dynamic>(
        '/api/subscriptions/${f.value<int>('subscription')}/service/apps',
        body: {'uuid': app.uuid},
      );
      return true;
    },
  );
  if (ok != true) return false;
  if (context.mounted) showMessage(context, '${app.name} terhubung');
  return true;
}

/// Alamat dan token Coolify hanya diatur di web.
void openIntegrationSettings(BuildContext context, WidgetRef ref) =>
    openOrWarn(context, ref, Uri.parse(ref.read(serverUrlProvider)).resolve('/settings?tab=integrasi'), 'pengaturan');

(String, Tone)? invoiceBadge(CoolApp a) {
  final s = a.subscription;
  if (s == null) return null;
  if (!s.hasInvoice) return ('Tidak ada tunggakan', Tone.green);
  return s.lateDays > 0 ? ('Telat ${s.lateDays} hari', Tone.red) : ('Jatuh tempo ${dayText(s.dueDate)}', Tone.amber);
}
