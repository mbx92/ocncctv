import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_client.dart';
import '../../core/app_update.dart' show platformBridgeProvider;
import '../../core/json.dart';
import '../../core/providers.dart';
import '../../widgets/common.dart';
import '../auth/auth.dart';
import '../projects/project_files_tab.dart' show ProjectFile, projectFileRepositoryProvider;
import '../rab/rab_detail_data.dart' show errorText;
import '../rab/rab_share.dart' show openOrWarn;
import '../subscriptions/subscription_data.dart';
import 'document_share.dart';
import 'system_data.dart';
import 'system_dialogs.dart';

/// Aksi satu proyek yang dipakai bersama oleh semua tab detail.
class SystemHost {
  SystemHost(this.context, this.ref, this.p, this.go);

  final BuildContext context;
  final WidgetRef ref;
  final SystemProject p;

  /// Pindah tab.
  final ValueChanged<String> go;

  ApiClient get api => ref.read(apiClientProvider);
  bool get isAdmin => ref.read(authControllerProvider).value?.isAdmin ?? false;

  void refresh() {
    ref.invalidate(systemProjectProvider(p.id));
    ref.invalidate(systemProjectsProvider);
    ref.invalidate(subscriptionsProvider);
  }

  /// Tunggu dialog isian; bila tersimpan, muat ulang dan beri tahu.
  Future<bool> saved(Future<bool?> dialog, [String? message]) async {
    if (await dialog != true || !context.mounted) return false;
    refresh();
    if (message != null) showMessage(context, message);
    return true;
  }

  Future<bool> run(Future<void> Function() action, {String? done}) async {
    final ok = await runAction(context, action, done: done);
    if (ok) refresh();
    return ok;
  }

  Future<void> confirmRun(
    String title,
    String message,
    String confirmText,
    Future<void> Function() action, {
    String? done,
    bool danger = true,
  }) async {
    if (!await confirmDialog(context, title: title, message: message, confirmText: confirmText, danger: danger)) return;
    if (context.mounted) await run(action, done: done);
  }

  Future<void> edit() => saved(showEditSystemProject(context, ref, p), 'Proyek tersimpan.');

  Future<void> contract() async {
    if (await saved(showContractForm(context, ref, p), 'Kontrak dibuat. Termin dan modul disalin dari penawaran.')) {
      go('termin');
    }
  }

  Future<void> handover() async {
    final withSubscription = await showHandoverForm(context, ref, p);
    if (withSubscription == null || !context.mounted) return;
    refresh();
    showMessage(context, withSubscription ? 'BAST dicatat. Langganan pemeliharaan dibuat.' : 'BAST dicatat.');
  }

  Future<void> payment(PaymentForm type, [SystemPayment? pay]) =>
      saved(showSystemPayment(context, ref, p, type, pay), switch (type) {
        PaymentForm.invoice => 'Invoice terbit.',
        PaymentForm.pay => 'Pembayaran dicatat.',
        _ => 'Termin tersimpan.',
      });

  Future<void> addReturn([InvestmentReturn? r]) => saved(
    showReturnForm(context, ref, p, r),
    r == null ? 'Hasil dicatat, masuk Laporan dan kas.' : 'Hasil diperbarui.',
  );

  /// Penawaran kosong, atau versi baru dari [from]; lalu buka editornya.
  Future<void> createQuote([QuoteRow? from]) async {
    try {
      final r = asMap(await api.post<dynamic>('/api/system-projects/${p.id}/quotes', body: {'fromQuoteId': ?from?.id}));
      refresh();
      if (context.mounted) context.go('/system-projects/quotes/${asInt(r['id'])}');
    } catch (e) {
      if (context.mounted) showMessage(context, errorText(e), error: true);
    }
  }

  void openQuote(QuoteRow q) => context.go('/system-projects/quotes/${q.id}');

  Future<void> shareQuote(QuoteRow q) => shareDocument(
    context,
    ref,
    '/api/system-quotes/${q.id}/share',
    title: 'Penawaran ${q.number}',
    contact: p.contact,
  );

  Future<void> sharePayment(SystemPayment pay, {required bool receipt, bool open = false}) => shareDocument(
    context,
    ref,
    '/api/system-payments/${pay.id}/share',
    title: receipt ? 'Kwitansi ${pay.receipt}' : 'Invoice ${pay.invoice}',
    body: {'kind': receipt ? 'receipt' : 'invoice'},
    contact: p.contact,
    open: open,
  );

  /// Tautan dibuka di browser; file diunduh dulu lalu dibuka aplikasi lain.
  Future<void> openDocument(SystemDocument d) async {
    if (d.url.isNotEmpty) return openOrWarn(context, ref, Uri.parse(d.url), 'tautan');
    showMessage(context, 'Membuka ${d.title}', info: true);
    final file = ProjectFile(
      id: d.id,
      filename: d.filename,
      size: asInt(d.j['sizeBytes']),
      contentType: asStr(d.j['contentType']).isEmpty ? 'application/octet-stream' : asStr(d.j['contentType']),
      base: '/api/system-project-documents',
    );
    await runAction(context, () async {
      final path = await ref.read(projectFileRepositoryProvider).download(file);
      await ref.read(platformBridgeProvider).openFile(path, file.contentType);
    });
  }

  Future<void> setStage(String stage) => run(
    () => api.put<dynamic>('/api/system-projects/${p.id}', body: {'stage': stage}),
    done: 'Tahap diubah ke ${stageLabel(stage, investment: p.isInvestment)}.',
  );

  Future<void> moveStage(Stage s) async {
    if (await confirmDialog(
          context,
          title: 'Ubah tahap',
          message: 'Pindahkan proyek ke tahap ${s.label}?',
          confirmText: 'Ya, ubah',
          danger: false,
        ) &&
        context.mounted) {
      await setStage(s.value);
    }
  }

  Future<void> pickStage() async {
    final s = await showStagePicker(context, p);
    if (s != null && context.mounted) await moveStage(s);
  }
}
