import 'package:flutter/material.dart';
import 'auth.dart';
import 'data.dart';
import 'l10n.dart';
import 'legal.dart';

class LoginPage extends StatefulWidget {
  final AppState st;
  const LoginPage(this.st, {super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool _busy = false;
  String? _err;

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final a = await googleSignIn();
      if (a != null) await widget.st.setAccount(a);
    } catch (e) {
      final m = '$e';
      _err = m.contains('ApiException: 10') || m.contains('sign_in_failed')
          ? L.t('فشل تسجيل الدخول: إعداد OAuth في Google Cloud غير مكتمل (اسم الحزمة أو بصمة SHA-1).', 'Sign-in failed: the OAuth setup in Google Cloud is incomplete (package name or SHA-1 fingerprint).')
          : L.t('فشل تسجيل الدخول: $m', 'Sign-in failed: $m');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(
                        color: cs.primaryContainer,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.auto_awesome_rounded,
                          size: 42, color: cs.onPrimaryContainer),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text('AI Chat',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 8),
                  Text(L.t('سجّل الدخول لحفظ محادثاتك ومفاتيحك مرتبطة بحسابك.', 'Sign in to keep your chats and keys tied to your account.'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 32),
                  FilledButton.icon(
                    onPressed: _busy ? null : _signIn,
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.login_rounded),
                    label: Text(L.t('المتابعة بحساب Google', 'Continue with Google')),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _busy ? null : widget.st.skipLogin,
                    child: Text(L.t('تخطي الآن', 'Skip for now')),
                  ),
                  const SizedBox(height: 12),
                  const LegalFooter(agree: true),
                  if (_err != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cs.errorContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(_err!, style: TextStyle(color: cs.onErrorContainer)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
