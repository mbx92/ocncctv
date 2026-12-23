import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/api/api_client.dart';
import '../../core/app_update.dart' show platformBridgeProvider;
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../auth/auth.dart';
import '../rab/rab_detail_data.dart' show errorText;
import '../rab/rab_share.dart' show openOrWarn;
import 'access_data.dart';
import 'access_dialogs.dart';
import 'handover_sign_screen.dart';

/// Tujuan langsung dari halaman Akses Perangkat.
enum AccessAction { serahkan, kirim }

/// Tab Akses di halaman proyek: daftar password perangkat dan serah terimanya.
class ProjectAccessTab extends ConsumerStatefulWidget {
  const ProjectAccessTab({
    super.key,
    required this.projectId,
    required this.projectName,
    required this.customerName,
    required this.projectDone,
    this.action,
    this.onActionTaken,
  });

  final int projectId;
  final String projectName;
  final String customerName;
  final bool projectDone;

  /// Langsung dibuka begitu datanya siap, sekali saja.
  final AccessAction? action;
  final VoidCallback? onActionTaken;

  @override
  ConsumerState<ProjectAccessTab> createState() => _ProjectAccessTabState();
}

class _ProjectAccessTabState extends ConsumerState<ProjectAccessTab> {
  DateTime? _until;
  final _shown = <int, ({String password, DateTime hideAt})>{};
  Timer? _timer;
  bool _busy = false;
  bool _allLogs = false;
  bool _acted = false;

  AccessRepository get _repo => ref.read(accessRepositoryProvider);
  bool get _unlocked => _until?.isAfter(DateTime.now()) ?? false;

  @override
  void didUpdateWidget(ProjectAccessTab old) {
    super.didUpdateWidget(old);
    if (old.action != widget.action) _acted = false;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _setUntil(DateTime? until) {
    _until = until;
    _timer?.cancel();
    _timer = null;
    if (!_unlocked) {
      _shown.clear();
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final now = DateTime.now();
      setState(() {
        _shown.removeWhere((_, s) => !s.hideAt.isAfter(now));
        if (!_unlocked) _setUntil(null);
      });
    });
  }

  Future<void> _refresh() async {
    ref.invalidate(projectAccessProvider(widget.projectId));
    ref.invalidate(accessListProvider);
  }

  /// Jalankan [call] setelah password akun dimasukkan, langsung bila masih terbuka.
  /// Hasilnya null bila dibatalkan. Kegagalan lain dilempar.
  Future<T?> _guard<T extends Object>(Future<T> Function() call) async {
    while (mounted) {
      if (!_unlocked) {
        final until = await showUnlockDialog(context, widget.projectId);
        if (until == null || !mounted) return null;
        setState(() => _setUntil(until));
        unawaited(_refresh());
      }
      try {
        return await call();
      } on ApiException catch (e) {
        // Izin bisa habis lebih dulu di server.
        if (e.statusCode != 423 || !mounted) rethrow;
        setState(() => _setUntil(null));
      }
    }
    return null;
  }

  Future<T?> _guardOrWarn<T extends Object>(Future<T> Function() call) async {
    if (_busy) return null;
    setState(() => _busy = true);
    try {
      return await _guard(call);
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _show(DeviceAccess a, int hideSeconds) async {
    if (_shown.containsKey(a.id)) return setState(() => _shown.remove(a.id));
    final password = await _guardOrWarn(() => _repo.password(a.id));
    if (password == null || !mounted) return;
    setState(() => _shown[a.id] = (password: password, hideAt: DateTime.now().add(Duration(seconds: hideSeconds))));
    await _refresh();
  }

  Future<void> _copy(DeviceAccess a) async {
    final password = _shown[a.id]?.password ?? await _guardOrWarn(() => _repo.password(a.id));
    if (password == null) return;
    await Clipboard.setData(ClipboardData(text: password));
    if (!mounted) return;
    showMessage(context, 'Password disalin', info: true);
    await _refresh();
  }

  Future<void> _showOld(DeviceAccess a) async {
    final rows = await _guardOrWarn(() => _repo.oldPasswords(a.id));
    if (rows == null || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Password lama'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(a.name, style: AppFonts.sans(color: context.tokens.textMuted)),
                for (final (i, r) in rows.indexed)
                  ListLine(
                    title: r.password.isEmpty ? 'Tidak bisa dibuka' : r.password,
                    subtitle: [
                      if (r.username.isNotEmpty) 'user ${r.username}',
                      'diganti ${shortDateTime(r.replacedAt)} oleh ${r.replacedBy}',
                    ].join(', '),
                    last: i == rows.length - 1,
                  ),
              ],
            ),
          ),
        ),
        actions: [OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup'))],
      ),
    );
  }

  Future<void> _edit([DeviceAccess? a]) async {
    final id = await showAccessForm(context, projectId: widget.projectId, access: a);
    if (id == null || !mounted) return;
    setState(_shown.clear);
    showMessage(context, a == null ? 'Akses disimpan' : 'Akses diubah');
    await _refresh();
  }

  Future<void> _remove(DeviceAccess a) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus akses',
      message: '${a.name} dihapus bersama riwayat password lamanya. Bukti serah terima tetap ada.',
      confirmText: 'Hapus',
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await _repo.remove(a.id);
      if (mounted) showMessage(context, 'Akses dihapus');
      await _refresh();
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    }
  }

  Future<void> _handover(ProjectAccess d) async {
    HandoverLink? link;
    final onsite = await showHandoverForm(
      context,
      due: d.due,
      subtitle: [widget.projectName, widget.customerName].where((s) => s.isNotEmpty).join(', '),
      last: d.open ?? d.latest,
      onLink: (input) async {
        try {
          link = await _guard(() => _repo.createLink(widget.projectId, input));
          return link == null ? '' : null;
        } catch (e) {
          return errorText(e);
        }
      },
    );
    if (!mounted) return;
    if (link != null) return _showLink(link!);
    if (onsite == null) return;
    Handover? signed;
    await showHandoverSign(
      context,
      customer: widget.customerName.isEmpty ? widget.projectName : widget.customerName,
      items: [
        for (final a in d.due)
          if (onsite.accessIds.contains(a.id)) a,
      ],
      statements: handoverStatements(d.statements, keepCopy: onsite.keepCopy),
      name: onsite.name,
      onSign: (name, signature) async {
        try {
          signed = await _repo.signOnsite(widget.projectId, onsite, name, signature);
          return null;
        } catch (e) {
          return errorText(e);
        }
      },
    );
    if (signed == null || !mounted) return;
    await _refresh();
    if (!mounted) return;
    final h = signed!;
    final send = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Akses sudah diterima'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Text(
            'Ditandatangani ${h.signerName}, ${shortDateTime(h.signedAt)}. Buktinya tersimpan di proyek.\n\n'
            'Kirim juga passwordnya ke pelanggan lewat tautan dan kode?'
            '${h.keepCopy ? '' : ' OCN tidak menyimpan salinan, jadi ini hanya bisa dilakukan dalam 24 jam.'}',
          ),
        ),
        actions: [
          OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('Nanti saja')),
          FilledButton.icon(
            key: const Key('signed-link'),
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(HeroiconsOutline.link),
            label: const Text('Buat tautan'),
          ),
        ],
      ),
    );
    if (send == true && mounted) await _resend(h);
  }

  Future<void> _resend(Handover h) async {
    final link = await _guardOrWarn(() => _repo.resend(h.id));
    if (link != null && mounted) await _showLink(link);
  }

  Future<void> _showLink(HandoverLink link) async {
    unawaited(_refresh());
    await showHandoverLink(context, link, widget.projectName);
  }

  Future<void> _pdf(Handover h) async {
    showMessage(context, 'Membuka bukti ${h.number}', info: true);
    try {
      final path = await _repo.receiptPdf(h);
      await ref.read(platformBridgeProvider).openFile(path, 'application/pdf');
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(projectAccessProvider(widget.projectId));
    ref.listen(projectAccessProvider(widget.projectId), (_, next) {
      final until = next.value?.unlockedUntil;
      // Masih terbuka dari kunjungan sebelumnya.
      if (_until == null && until != null && until.isAfter(DateTime.now())) setState(() => _setUntil(until));
    });
    return switch (async) {
      AsyncValue(:final value?) => _body(value),
      AsyncValue(:final error?) => ErrorView(error: error, onRetry: _refresh),
      _ => const LoadingView(),
    };
  }

  Widget _body(ProjectAccess d) {
    final wish = widget.action;
    if (wish != null && !_acted) {
      _acted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.onActionTaken?.call();
        if (wish == AccessAction.kirim && d.open != null) {
          _resend(d.open!);
        } else if (d.due.isNotEmpty) {
          _handover(d);
        }
      });
    }
    const gap = SizedBox(height: 16);
    final handover = d.due.isNotEmpty || d.latest != null ? _handoverPanel(d) : null;
    final logs = d.logs.isNotEmpty ? _logPanel(d) : null;
    return LayoutBuilder(
      builder: (context, c) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _devices(d),
          if (handover != null || logs != null) gap,
          if (handover != null && logs != null && c.maxWidth >= 640)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: handover),
                const SizedBox(width: 16),
                Expanded(child: logs),
              ],
            )
          else ...[
            ?handover,
            if (handover != null && logs != null) gap,
            ?logs,
          ],
        ],
      ),
    );
  }

  Widget _devices(ProjectAccess d) {
    if (d.accesses.isEmpty) {
      return Panel(
        child: EmptyState(
          icon: HeroiconsOutline.key,
          title: 'Belum ada akses',
          text: 'Catat NVR, kamera, WiFi, dan akun aplikasi yang dipasang di sini.',
          action: FilledButton.icon(
            key: const Key('access-add'),
            onPressed: _edit,
            icon: const Icon(HeroiconsOutline.plus),
            label: const Text('Tambah akses'),
          ),
        ),
      );
    }
    final left = _until?.difference(DateTime.now()).inSeconds ?? 0;
    return Panel(
      title: 'Perangkat dan akses',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_unlocked) ...[
            LinkAction(
              'Kunci, sisa ${(left / 60).ceil().clamp(1, 999)} menit',
              key: const Key('access-lock'),
              onTap: () {
                setState(() => _setUntil(null));
                _repo.lock().then<void>((_) => _refresh(), onError: (_) {});
              },
            ),
            const SizedBox(width: 12),
          ],
          OutlinedButton.icon(
            key: const Key('access-add'),
            onPressed: _edit,
            icon: const Icon(HeroiconsOutline.plus),
            label: const Text('Tambah akses'),
          ),
        ],
      ),
      child: Column(children: [for (final (i, a) in d.accesses.indexed) _device(d, a, i == d.accesses.length - 1)]),
    );
  }

  Widget _device(ProjectAccess d, DeviceAccess a, bool last) {
    final t = context.tokens;
    final isAdmin = ref.watch(authControllerProvider).value?.isAdmin ?? false;
    final shown = _shown[a.id];
    final note = AppFonts.sans(size: 12, color: t.textMuted, height: 1.45);
    final detail = a.details.isEmpty && !a.handover ? 'Tidak diserahkan ke pelanggan' : a.details;
    return Container(
      key: Key('access-${a.id}'),
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: t.surfaceMuted, borderRadius: BorderRadius.circular(t.radiusControl)),
            child: Icon(a.kind.icon, size: 22, color: t.textMuted),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      a.name,
                      style: AppFonts.sans(weight: FontWeight.w600, color: t.text),
                    ),
                    if (!a.handover) const StatusBadge('Khusus OCN', tone: Tone.gray),
                    if (a.hasPassword && a.passwordWeak) const StatusBadge('Password bawaan', tone: Tone.amber),
                  ],
                ),
                if (a.place.isNotEmpty) Text(a.place, style: note),
                if (detail.isNotEmpty) Text(detail, style: note),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 128,
            child: shown != null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        shown.password,
                        key: Key('access-password-${a.id}'),
                        style: AppFonts.sans(weight: FontWeight.w600, color: t.text),
                      ),
                      Text(
                        'Tertutup dalam ${(shown.hideAt.difference(DateTime.now()).inMilliseconds / 1000).ceil().clamp(0, 999)} detik',
                        style: AppFonts.sans(size: 12, color: Tone.amber.fg),
                      ),
                    ],
                  )
                : a.hasPassword
                ? Text(
                    '••••••••••',
                    semanticsLabel: 'Password tersembunyi',
                    style: AppFonts.sans(color: t.textMuted),
                  )
                : Text(a.passwordCleared ? 'Tidak disimpan OCN' : 'Password belum diisi', style: note),
          ),
          const SizedBox(width: 8),
          if (a.hasPassword) ...[
            OutlinedButton(
              key: Key('access-show-${a.id}'),
              onPressed: _busy ? null : () => _show(a, d.hideSeconds),
              child: Text(shown == null ? 'Lihat' : 'Tutup'),
            ),
            IconButton(
              key: Key('access-copy-${a.id}'),
              tooltip: 'Salin password',
              onPressed: _busy ? null : () => _copy(a),
              icon: const Icon(HeroiconsOutline.documentDuplicate, size: 20),
            ),
          ],
          PopupMenuButton<VoidCallback>(
            key: Key('access-menu-${a.id}'),
            tooltip: 'Aksi untuk ${a.name}',
            icon: const Icon(HeroiconsOutline.ellipsisVertical, size: 20),
            onSelected: (f) => f(),
            itemBuilder: (_) => [
              PopupMenuItem(value: () => _edit(a), child: const Text('Ubah')),
              if (a.url != null)
                PopupMenuItem(
                  value: () => openOrWarn(context, ref, a.url!, 'alamat'),
                  child: const Text('Buka alamat'),
                ),
              if (a.oldPasswords > 0) PopupMenuItem(value: () => _showOld(a), child: const Text('Password lama')),
              if (isAdmin) PopupMenuItem(value: () => _remove(a), child: const Text('Hapus')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _handoverPanel(ProjectAccess d) {
    final t = context.tokens;
    final latest = d.latest;
    final open = d.open;
    final text = AppFonts.sans(color: t.textMuted, height: 1.5);
    const gap = SizedBox(height: 8);
    final List<Widget> body;
    if (d.status == HandoverStatus.accepted && latest != null) {
      final own = d.accesses.length - d.due.length;
      body = [
        for (final (k, v) in [
          ('Penerima', latest.signerName),
          ('Jabatan', latest.recipientRole),
          ('Tanggal', shortDateTime(latest.signedAt)),
          ('Isi', '${latest.itemCount} akses${own > 0 ? ', $own khusus OCN' : ''}'),
          ('Diminta ulang', latest.resendCount > 0 ? '${latest.resendCount} kali' : ''),
        ])
          if (v.isNotEmpty) SumRow(k, v),
        if (!latest.canResend) ...[
          gap,
          Text('OCN tidak menyimpan password ini, jadi tidak bisa dikirim ulang.', style: text),
        ],
        const SizedBox(height: 16),
        if (latest.canResend) ...[
          FilledButton.icon(
            key: const Key('handover-resend'),
            onPressed: _busy ? null : () => _resend(latest),
            icon: const Icon(HeroiconsOutline.arrowPath),
            label: Text(latest.sentAt == null ? 'Kirim tautan' : 'Kirim ulang'),
          ),
          gap,
        ],
        OutlinedButton.icon(
          key: const Key('handover-pdf'),
          onPressed: () => _pdf(latest),
          icon: const Icon(HeroiconsOutline.documentText),
          label: const Text('Bukti PDF'),
        ),
      ];
    } else if (d.status == HandoverStatus.waiting && open != null) {
      body = [
        Text(
          'Tautan untuk ${[open.recipientName, open.phoneMasked].where((s) => s.isNotEmpty).join(', ')} dibuat ${shortDateTime(open.sentAt)}. Berlaku sampai ${shortDateTime(open.linkExpiresAt)}.',
          style: text,
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const Key('handover-resend'),
          onPressed: _busy ? null : () => _resend(open),
          icon: const Icon(HeroiconsOutline.arrowPath),
          label: const Text('Kirim ulang'),
        ),
        gap,
        OutlinedButton(
          key: const Key('handover-start'),
          onPressed: () => _handover(d),
          child: const Text('Ganti penerima atau isi'),
        ),
      ];
    } else {
      body = [
        Text(switch (d.reason) {
          'locked' => 'Kode salah 5 kali, jadi tautannya terkunci. Kirim tautan dan kode baru.',
          'expired' => 'Tautannya kedaluwarsa sebelum ditandatangani. Kirim yang baru.',
          'changed' =>
            'Ada akses yang ditambah atau diubah setelah diterima ${latest?.signerName ?? 'pelanggan'}. Serahkan lagi supaya pelanggan memegang yang terbaru.',
          _ =>
            widget.projectDone
                ? 'Proyek sudah selesai, tapi aksesnya belum diserahkan. Kirim tautan, atau minta tanda tangan di tempat.'
                : 'Setelah pemasangan selesai, kirim tautan ke pelanggan atau minta tanda tangan di tempat.',
        }, style: text),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('handover-start'),
          onPressed: () => _handover(d),
          child: const Text('Serahkan ke pelanggan'),
        ),
        if (latest != null) ...[
          gap,
          OutlinedButton.icon(
            key: const Key('handover-pdf'),
            onPressed: () => _pdf(latest),
            icon: const Icon(HeroiconsOutline.documentText),
            label: const Text('Bukti sebelumnya'),
          ),
        ],
      ];
    }
    return Panel(
      title: 'Serah terima',
      badge: StatusBadge(d.status.label, tone: d.status.tone),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body),
    );
  }

  Widget _logPanel(ProjectAccess d) => Panel(
    title: 'Riwayat',
    trailing: d.logs.length > 4
        ? LinkAction(_allLogs ? 'Ringkas' : 'Semua', onTap: () => setState(() => _allLogs = !_allLogs))
        : null,
    child: Column(
      children: [
        for (final (i, l) in (_allLogs ? d.logs : d.logs.take(4)).indexed)
          ListLine(
            title: l.summary,
            subtitle: [shortDateTime(l.at), l.actor].where((s) => s.isNotEmpty).join(', '),
            last: i == (_allLogs ? d.logs.length : d.logs.length.clamp(0, 4)) - 1,
          ),
      ],
    ),
  );
}
