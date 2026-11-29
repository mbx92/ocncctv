import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
              const Text('Alamat aplikasi web OCN, mis. https://ocn.usahaanda.id'),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(hintText: 'https://…'),
                onSubmitted: (v) => Navigator.pop(ctx, v),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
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
              onToggleTheme: () {
                final next = t.name == OcnTokens.workshop.name ? OcnTokens.professional : OcnTokens.workshop;
                ref.read(themeProvider.notifier).set(next);
              },
            );
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: wide ? 96 : 32, vertical: 32),
                  child: wide
                      ? Row(
                          children: [
                            const Expanded(child: _Hero()),
                            const SizedBox(width: 48),
                            SizedBox(width: 424, child: card),
                          ],
                        )
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const _Brand(),
                            const SizedBox(height: 32),
                            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: card),
                          ],
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset('assets/logo-mark.png', width: 56, height: 56),
        const SizedBox(width: 16),
        Text(
          'OCN',
          style: AppFonts.sans(size: 24, weight: FontWeight.w700, color: Palette.white, letterSpacing: 1),
        ),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final mono = AppFonts.mono(size: 12, weight: FontWeight.w500, color: InkColor.c500);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Brand(),
        const SizedBox(height: 88),
        Text(
          'RUANG KERJA OCN',
          style: AppFonts.sans(size: 12, weight: FontWeight.w600, color: const Color(0xFF4FC7C0), letterSpacing: 1.2),
        ),
        const SizedBox(height: 16),
        Text(
          'Menghubungkan perangkat.\nMenggerakkan usaha.',
          style: AppFonts.sans(size: 40, weight: FontWeight.w700, color: Palette.white, height: 1.15),
        ),
        const SizedBox(height: 32),
        Text(
          'Kelola penawaran, instalasi CCTV, dan pekerjaan networking\ndalam satu ruang operasional.',
          style: AppFonts.sans(size: 16, color: InkColor.c300, height: 1.5),
        ),
        const SizedBox(height: 120),
        Wrap(
          spacing: 64,
          children: [
            Text('01 / CCTV', style: mono),
            Text('02 / NETWORKING', style: mono),
            Text('03 / INSTALASI', style: mono),
          ],
        ),
      ],
    );
  }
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
    required this.onToggleTheme,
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
  final VoidCallback onToggleTheme;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final host = Uri.tryParse(serverUrl)?.authority ?? serverUrl;
    return Container(
      padding: const EdgeInsets.fromLTRB(32, 28, 32, 24),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(t.radiusPanel)),
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Image.asset('assets/logo-mark.png', width: 28, height: 28, color: t.text),
                const SizedBox(width: 10),
                Text(
                  'OCN',
                  style: AppFonts.sans(size: 18, weight: FontWeight.w700, color: t.text),
                ),
                const Spacer(),
                Tooltip(
                  message: 'Ganti tema',
                  child: InkWell(
                    onTap: onToggleTheme,
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(
                        t.name.toUpperCase(),
                        style: AppFonts.sans(size: 11, weight: FontWeight.w500, color: t.textMuted, letterSpacing: 1.2),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 32),
            Text(
              'Selamat datang kembali.',
              style: AppFonts.sans(size: 22, weight: FontWeight.w600, color: t.textTitle),
            ),
            const SizedBox(height: 6),
            Text('Masuk dengan akun operasional Anda.', style: AppFonts.sans(size: 14, color: t.textMuted)),
            const SizedBox(height: 28),
            const SmallLabel('Username'),
            const SizedBox(height: 6),
            TextField(
              key: const Key('login-username'),
              controller: username,
              autofillHints: const [AutofillHints.username],
              textInputAction: TextInputAction.next,
              autocorrect: false,
              enabled: !busy,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.person_outline, size: 18)),
              onSubmitted: (_) => passwordFocus.requestFocus(),
            ),
            const SizedBox(height: 16),
            const SmallLabel('Password'),
            const SizedBox(height: 6),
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
                  icon: Icon(showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18),
                  onPressed: onTogglePassword,
                ),
              ),
              onSubmitted: (_) => onSubmit(),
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
                    : const Icon(Icons.chevron_right, size: 18),
                label: Text(busy ? 'Memeriksa…' : 'Masuk'),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Icon(Icons.dns_outlined, size: 14, color: t.textMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    host,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.mono(size: 12, color: t.textMuted),
                  ),
                ),
                TextButton(onPressed: busy ? null : onEditServer, child: const Text('Ubah server')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
