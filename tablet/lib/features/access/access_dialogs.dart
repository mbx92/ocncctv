import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../projects/project_data.dart' show ProjectSummary;
import '../rab/rab_detail_data.dart' show errorText;
import '../rab/rab_share.dart' show openOrWarn;
import 'access_data.dart';

/// Saklar dengan judul dan keterangan.
class SwitchLine extends StatelessWidget {
  const SwitchLine({
    super.key,
    required this.title,
    this.text,
    required this.value,
    required this.onChanged,
    this.switchKey,
  });

  final String title;
  final String? text;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Key? switchKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppFonts.sans(weight: FontWeight.w600, color: t.text),
              ),
              if (text != null) Text(text!, style: AppFonts.sans(size: 13, color: t.textMuted, height: 1.4)),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Switch(key: switchKey, value: value, onChanged: onChanged),
      ],
    );
  }
}

/// Baris centang yang seluruh barisnya bisa diketuk.
class CheckLine extends StatelessWidget {
  const CheckLine({super.key, required this.title, this.subtitle, required this.value, required this.onChanged});

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return MergeSemantics(
      child: InkWell(
        borderRadius: BorderRadius.circular(t.radiusControl),
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 40,
                height: 40,
                child: Checkbox(value: value, onChanged: (v) => onChanged(v ?? false)),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 9, bottom: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppFonts.sans(color: t.text, height: 1.45)),
                      if (subtitle != null && subtitle!.isNotEmpty)
                        Text(subtitle!, style: AppFonts.sans(size: 12, color: t.textMuted, height: 1.4)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tambah atau ubah akses

/// Hasilnya id proyek yang aksesnya disimpan. Tanpa [projectId], proyek dipilih dari [projects].
Future<int?> showAccessForm(
  BuildContext context, {
  int? projectId,
  DeviceAccess? access,
  List<ProjectSummary> projects = const [],
}) => showDialog<int>(
  context: context,
  builder: (_) => _AccessForm(projectId: projectId, access: access, projects: projects),
);

class _AccessForm extends ConsumerStatefulWidget {
  const _AccessForm({this.projectId, this.access, required this.projects});

  final int? projectId;
  final DeviceAccess? access;
  final List<ProjectSummary> projects;

  @override
  ConsumerState<_AccessForm> createState() => _AccessFormState();
}

class _AccessFormState extends ConsumerState<_AccessForm> {
  DeviceAccess? get _a => widget.access;
  late int? _project = widget.projectId;
  late AccessKind _kind = _a?.kind ?? AccessKind.recorder;
  late bool _handover = _a?.handover ?? true;
  late final _name = TextEditingController(text: _a?.name);
  late final _address = TextEditingController(text: _a?.address);
  late final _port = TextEditingController(text: _a?.port);
  late final _user = TextEditingController(text: _a?.username);
  late final _password = TextEditingController();
  late final _serial = TextEditingController(text: _a?.serialNumber);
  late final _location = TextEditingController(text: _a?.location);
  late final _notes = TextEditingController(text: _a?.notes);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _address, _port, _user, _password, _serial, _location, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  void _pickKind(AccessKind k) => setState(() {
    // Akun teknisi biasanya tidak diserahkan, kecuali pilihannya sudah diubah sendiri.
    if (_handover == (_kind != AccessKind.technician)) _handover = k != AccessKind.technician;
    _kind = k;
  });

  Future<void> _save() async {
    final project = _project;
    if (project == null) return setState(() => _error = 'Pilih proyeknya dulu.');
    if (_name.text.trim().isEmpty) return setState(() => _error = 'Isi nama perangkat atau akunnya.');
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(accessRepositoryProvider)
          .save(
            id: _a?.id,
            projectId: project,
            body: {
              'kind': _kind.name,
              'name': _name.text.trim(),
              'address': _address.text.trim(),
              'port': _port.text.trim(),
              'username': _user.text.trim(),
              'password': _password.text,
              'serialNumber': _serial.text.trim(),
              'location': _location.text.trim(),
              'notes': _notes.text.trim(),
              'handover': _handover,
            },
          );
      if (mounted) Navigator.pop(context, project);
    } catch (e) {
      if (mounted)
        setState(() {
          _saving = false;
          _error = errorText(e);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    TextField field(String key, TextEditingController c, String hint) => TextField(
      key: Key('access-form-$key'),
      controller: c,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(hintText: hint),
    );
    return FormDialog(
      title: _a == null ? 'Tambah akses' : 'Ubah akses',
      width: 640,
      saveKey: const Key('access-form-save'),
      saving: _saving,
      onSave: _save,
      error: _error,
      errorKey: const Key('access-form-error'),
      children: [
        if (widget.projectId == null) ...[
          const FieldLabel('Proyek', first: true),
          AppSelect<int>(
            key: const Key('access-form-project'),
            value: _project,
            hint: 'Pilih proyek',
            options: [
              for (final p in widget.projects)
                SelectOption(p.id, [p.name, p.customerName ?? ''].where((s) => s.isNotEmpty).join(', ')),
            ],
            onChanged: (v) => setState(() => _project = v),
          ),
          const SizedBox(height: 16),
        ],
        FieldPair(
          Labeled(
            'Jenis',
            AppSelect<AccessKind>(
              key: const Key('access-form-kind'),
              value: _kind,
              options: [for (final k in AccessKind.values) SelectOption(k, k.label)],
              onChanged: (v) => _pickKind(v ?? _kind),
            ),
          ),
          Labeled('Nama', field('name', _name, _kind.example)),
        ),
        const SizedBox(height: 16),
        FieldPair(
          Labeled('Alamat IP atau domain', field('address', _address, '192.168.1.64')),
          Labeled('Port', field('port', _port, '8000')),
          leftFlex: 2,
        ),
        const SizedBox(height: 16),
        FieldPair(
          Labeled('Username', field('user', _user, 'admin')),
          Labeled(
            'Password',
            TextField(
              key: const Key('access-form-password'),
              controller: _password,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                hintText: _a?.hasPassword == true ? 'Kosongkan bila tetap' : 'Password perangkat',
                suffixIcon: TextButton(
                  key: const Key('access-form-random'),
                  onPressed: () => setState(() => _password.text = randomPassword()),
                  child: const Text('Buat acak'),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        FieldPair(
          Labeled('Nomor seri', field('serial', _serial, 'DS-7616NI-K2')),
          Labeled('Lokasi', field('location', _location, 'Ruang server lantai 1')),
        ),
        const SizedBox(height: 16),
        Labeled('Catatan', field('notes', _notes, 'Email pemulihan atau hal lain')),
        const SizedBox(height: 20),
        SwitchLine(
          title: 'Serahkan ke pelanggan',
          text: 'Matikan untuk akun khusus teknisi OCN.',
          switchKey: const Key('access-form-handover'),
          value: _handover,
          onChanged: (v) => setState(() => _handover = v),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Buka password

/// Minta password akun sebelum password perangkat ditampilkan. Hasilnya batas waktu terbuka.
Future<DateTime?> showUnlockDialog(BuildContext context, int projectId) => showDialog<DateTime>(
  context: context,
  builder: (_) => _UnlockDialog(projectId: projectId),
);

class _UnlockDialog extends ConsumerStatefulWidget {
  const _UnlockDialog({required this.projectId});

  final int projectId;

  @override
  ConsumerState<_UnlockDialog> createState() => _UnlockDialogState();
}

class _UnlockDialogState extends ConsumerState<_UnlockDialog> {
  final _password = TextEditingController();
  String _reason = unlockReasons.first;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_password.text.isEmpty) return setState(() => _error = 'Isi password akun OCN Anda.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final until = await ref.read(accessRepositoryProvider).unlock(widget.projectId, _password.text, _reason);
      if (mounted) Navigator.pop(context, until);
    } catch (e) {
      if (mounted)
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
    }
  }

  @override
  Widget build(BuildContext context) => FormDialog(
    title: 'Buka password',
    subtitle: 'Nama Anda, waktu, dan alasannya masuk ke riwayat proyek.',
    width: 440,
    saveLabel: 'Buka',
    saveIcon: HeroiconsOutline.eye,
    saveKey: const Key('unlock-submit'),
    saving: _busy,
    onSave: _submit,
    error: _error,
    errorKey: const Key('unlock-error'),
    children: [
      const FieldLabel('Password akun OCN Anda', first: true),
      TextField(
        key: const Key('unlock-password'),
        controller: _password,
        autofocus: true,
        obscureText: true,
        onSubmitted: (_) => _submit(),
      ),
      const FieldLabel('Alasan'),
      AppSelect<String>(
        value: _reason,
        options: [for (final r in unlockReasons) SelectOption(r, r)],
        onChanged: (v) => setState(() => _reason = v ?? _reason),
      ),
    ],
  );
}

// ---------------------------------------------------------------------------
// Serahkan ke pelanggan

/// Isi serah terima. [onLink] membuat tautan dan mengembalikan pesan gagal, atau null bila berhasil
/// (pesan kosong berarti dibatalkan). Hasil dialog berisi isian bila pelanggan tanda tangan di tempat.
Future<HandoverInput?> showHandoverForm(
  BuildContext context, {
  required List<DeviceAccess> due,
  required String subtitle,
  Handover? last,
  required Future<String?> Function(HandoverInput input) onLink,
}) => showDialog<HandoverInput>(
  context: context,
  builder: (_) => _HandoverForm(due: due, subtitle: subtitle, last: last, onLink: onLink),
);

class _HandoverForm extends StatefulWidget {
  const _HandoverForm({required this.due, required this.subtitle, this.last, required this.onLink});

  final List<DeviceAccess> due;
  final String subtitle;
  final Handover? last;
  final Future<String?> Function(HandoverInput input) onLink;

  @override
  State<_HandoverForm> createState() => _HandoverFormState();
}

class _HandoverFormState extends State<_HandoverForm> {
  late final _name = TextEditingController(text: widget.last?.recipientName);
  late final _role = TextEditingController(text: widget.last?.recipientRole);
  late final _phone = TextEditingController(text: widget.last?.phone);
  late final _ids = {for (final a in widget.due) a.id};
  late bool _keep = widget.last?.keepCopy ?? true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _role.dispose();
    _phone.dispose();
    super.dispose();
  }

  HandoverInput? _input() {
    final error = _name.text.trim().isEmpty
        ? 'Isi nama penerima.'
        : _ids.isEmpty
        ? 'Pilih paling sedikit satu akses.'
        : null;
    setState(() => _error = error);
    if (error != null) return null;
    return HandoverInput(
      name: _name.text.trim(),
      role: _role.text.trim(),
      phone: _phone.text.trim(),
      accessIds: [
        for (final a in widget.due)
          if (_ids.contains(a.id)) a.id,
      ],
      keepCopy: _keep,
    );
  }

  Future<void> _link() async {
    final input = _input();
    if (input == null) return;
    setState(() => _saving = true);
    final error = await widget.onLink(input);
    if (!mounted) return;
    if (error == null) return Navigator.pop(context);
    setState(() {
      _saving = false;
      _error = error.isEmpty ? null : error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cleared = [
      for (final a in widget.due)
        if (_ids.contains(a.id) && !a.hasPassword && a.passwordCleared) a.name,
    ];
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Serahkan ke pelanggan'),
          Text(widget.subtitle, style: AppFonts.sans(color: context.tokens.textMuted, height: 1.45)),
        ],
      ),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FieldPair(
                Labeled(
                  'Nama penerima',
                  TextField(
                    key: const Key('handover-name'),
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(hintText: 'Nama lengkap'),
                  ),
                ),
                Labeled(
                  'Jabatan',
                  TextField(
                    controller: _role,
                    decoration: const InputDecoration(hintText: 'Pemilik atau kepala IT'),
                  ),
                ),
              ),
              const FieldLabel('Nomor WhatsApp'),
              TextField(
                key: const Key('handover-phone'),
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(hintText: '0812 0000 0000'),
              ),
              const FieldLabel('Yang diserahkan'),
              for (final a in widget.due)
                CheckLine(
                  key: Key('handover-access-${a.id}'),
                  title: a.name,
                  subtitle: a.place,
                  value: _ids.contains(a.id),
                  onChanged: (v) => setState(() => v ? _ids.add(a.id) : _ids.remove(a.id)),
                ),
              if (cleared.isNotEmpty) ...[
                const SizedBox(height: 12),
                NoteBox(
                  'Password ${cleared.join(', ')} sudah tidak disimpan OCN, jadi tidak ikut tampil di tautan. Isi lagi lewat Ubah bila perlu.',
                  tone: Tone.amber,
                ),
              ],
              const SizedBox(height: 16),
              SwitchLine(
                title: 'OCN menyimpan salinan untuk perawatan',
                text: _keep
                    ? 'Password tetap bisa dikirim ulang bila pelanggan lupa.'
                    : 'Password dihapus dari OCN setelah pelanggan menerimanya.',
                switchKey: const Key('handover-keep'),
                value: _keep,
                onChanged: (v) => setState(() => _keep = v),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                NoteBox(_error!, key: const Key('handover-error'), tone: Tone.red),
              ],
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Batal')),
        OutlinedButton.icon(
          key: const Key('handover-onsite'),
          onPressed: _saving
              ? null
              : () {
                  final input = _input();
                  if (input != null) Navigator.pop(context, input);
                },
          icon: const Icon(HeroiconsOutline.pencil),
          label: const Text('Tanda tangan di sini'),
        ),
        FilledButton.icon(
          key: const Key('handover-link'),
          onPressed: _saving ? null : _link,
          icon: const Icon(HeroiconsOutline.link),
          label: Text(_saving ? 'Membuat' : 'Buat tautan'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Tautan siap dikirim

/// Tautan dan kode hanya tampil sekali. Keduanya dikirim lewat pesan terpisah.
Future<void> showHandoverLink(BuildContext context, HandoverLink link, String projectName) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _LinkDialog(link: link, projectName: projectName),
);

class _LinkDialog extends ConsumerWidget {
  const _LinkDialog({required this.link, required this.projectName});

  final HandoverLink link;
  final String projectName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final h = link.handover;
    final url = '${ref.watch(serverUrlProvider)}/a/${link.token}';
    final hours = h.linkExpiresAt?.difference(DateTime.now()).inHours ?? 0;
    final days = (hours / 24).round() < 1 ? 1 : (hours / 24).round();

    Widget copyable(String label, String value, String note, Key key, {double size = 14}) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(label),
        Row(
          children: [
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: t.surfaceMuted, borderRadius: BorderRadius.circular(t.radiusControl)),
                child: SelectableText(
                  value,
                  key: key,
                  style: AppFonts.sans(size: size, weight: FontWeight.w600, color: t.text),
                ),
              ),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: value));
                if (context.mounted) showMessage(context, '$label disalin', info: true);
              },
              icon: const Icon(HeroiconsOutline.documentDuplicate),
              label: const Text('Salin'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SmallLabel(note),
      ],
    );

    Future<void> send(String text) => openOrWarn(context, ref, whatsappUri(h.phone, text), 'WhatsApp');
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Tautan siap dikirim'),
          Text(
            [h.recipientName, h.phone].where((s) => s.isNotEmpty).join(', '),
            style: AppFonts.sans(color: t.textMuted, height: 1.45),
          ),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const NoteBox('Kirim tautan dan kodenya di pesan terpisah. Keduanya hanya tampil sekali di sini.'),
              copyable('Tautan', url, 'Berlaku $days hari', const Key('handover-url')),
              copyable('Kode', link.shownCode, 'Diminta saat tautan dibuka', const Key('handover-code'), size: 22),
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          key: const Key('handover-link-done'),
          onPressed: () => Navigator.pop(context),
          child: const Text('Selesai'),
        ),
        OutlinedButton.icon(
          key: const Key('handover-send-code'),
          onPressed: () => send('Kode untuk membuka tautan akses: ${link.shownCode}'),
          icon: const Icon(HeroiconsOutline.chatBubbleOvalLeft),
          label: const Text('Kirim kode'),
        ),
        FilledButton.icon(
          key: const Key('handover-send-link'),
          onPressed: () => send(
            'Halo ${h.recipientName}, ini akses perangkat untuk $projectName:\n$url\n\nKodenya saya kirim di pesan terpisah.',
          ),
          icon: const Icon(HeroiconsOutline.chatBubbleOvalLeft),
          label: const Text('Kirim tautan'),
        ),
      ],
    );
  }
}
