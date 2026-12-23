import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/api/api_client.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import 'auth.dart';

/// U1 · Masuk.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _busy = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_username.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Isi username dan password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).login(_username.text, _password.text);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editServer() async {
    final current = ref.read(serverUrlProvider);
    final controller = TextEditingController(text: current);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Alamat server'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Alamat aplikasi web OCN, misalnya https://ocn.usahaanda.id'),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(hintText: 'https://ocn.usahaanda.id'),
                onSubmitted: (v) => Navigator.pop(ctx, v),
              ),
            ],
          ),
        ),
        actions: [
          OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text), child: const Text('Simpan')),
        ],
      ),
    );
    controller.dispose();
    if (result == null) return;
    await ref.read(serverUrlProvider.notifier).set(result);
    await ref.read(authControllerProvider.notifier).retry();
    if (mounted) setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final auth = ref.watch(authControllerProvider);
    final startupError = auth.hasError && auth.error is ApiException ? (auth.error as ApiException).message : null;

    return Scaffold(
      backgroundColor: t.navBg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 900;
            final card = _LoginCard(
              username: _username,
              password: _password,
              passwordFocus: _passwordFocus,
              busy: _busy,
              showPassword: _showPassword,
              error: _error ?? startupError,
              serverUrl: ref.watch(serverUrlProvider),
              onTogglePassword: () => setState(() => _showPassword = !_showPassword),
              onSubmit: _submit,
              onEditServer: _editServer,
            );
            final form = Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(32),
                child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: card),
              ),
            );
            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Expanded(flex: 7, child: _Hero()),
                  Expanded(
                    flex: 9,
                    child: ColoredBox(color: t.surface, child: form),
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Papan ketik terbuka di potret: sisakan ruang untuk formulir.
                if (MediaQuery.viewInsetsOf(context).bottom == 0) const SizedBox(height: 300, child: _Hero()),
                Expanded(
                  child: ColoredBox(color: t.surface, child: form),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(48),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Image.asset('assets/logo-mark.png', width: 72, height: 72),
        const Spacer(),
        Text(
          'Semua pekerjaan lapangan, tagihan, dan stok di satu tempat.',
          style: AppFonts.sans(size: 28, weight: FontWeight.w600, color: Palette.white, height: 1.2),
        ),
        const SizedBox(height: 10),
        Text('OCN, CCTV & Networking', style: AppFonts.sans(color: NightPanel.muted)),
      ],
    ),
  );
}

class _LoginCard extends StatelessWidget {
  const _LoginCard({
    required this.username,
    required this.password,
    required this.passwordFocus,
    required this.busy,
    required this.showPassword,
    required this.error,
    required this.serverUrl,
    required this.onTogglePassword,
    required this.onSubmit,
    required this.onEditServer,
  });

  final TextEditingController username;
  final TextEditingController password;
  final FocusNode passwordFocus;
  final bool busy;
  final bool showPassword;
  final String? error;
  final String serverUrl;
  final VoidCallback onTogglePassword;
  final VoidCallback onSubmit;
  final VoidCallback onEditServer;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final host = Uri.tryParse(serverUrl)?.authority ?? serverUrl;
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Masuk ke OCN',
            style: AppFonts.sans(size: 28, weight: FontWeight.w600, color: t.textTitle),
          ),
          const SizedBox(height: 4),
          Text('Pakai akun operasional Anda', style: AppFonts.sans(color: t.textMuted)),
          const SizedBox(height: 24),
          Labeled(
            'Username',
            TextField(
              key: const Key('login-username'),
              controller: username,
              autofillHints: const [AutofillHints.username],
              textInputAction: TextInputAction.next,
              autocorrect: false,
              enabled: !busy,
              onSubmitted: (_) => passwordFocus.requestFocus(),
            ),
          ),
          const SizedBox(height: 16),
          Labeled(
            'Password',
            TextField(
              key: const Key('login-password'),
              controller: password,
              focusNode: passwordFocus,
              obscureText: !showPassword,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              enabled: !busy,
              decoration: InputDecoration(
                suffixIcon: IconButton(
                  tooltip: showPassword ? 'Sembunyikan password' : 'Tampilkan password',
                  icon: Icon(showPassword ? HeroiconsOutline.eyeSlash : HeroiconsOutline.eye, size: 18),
                  onPressed: onTogglePassword,
                ),
              ),
              onSubmitted: (_) => onSubmit(),
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 16),
            Container(
              key: const Key('login-error'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: Palette.red100, borderRadius: BorderRadius.circular(t.radiusControl)),
              child: Text(error!, style: AppFonts.sans(size: 13, color: Palette.red700)),
            ),
          ],
          const SizedBox(height: 24),
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              key: const Key('login-submit'),
              onPressed: busy ? null : onSubmit,
              icon: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Palette.white),
                    )
                  : null,
              label: Text(busy ? 'Memeriksa' : 'Masuk'),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Server: $host',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(color: t.textMuted),
                ),
              ),
              TextButton(onPressed: busy ? null : onEditServer, child: const Text('Ubah server')),
            ],
          ),
        ],
      ),
    );
  }
}
