import 'dart:async';

import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/core/theme/app_tokens.dart';
import 'package:financepilot/features/auth/presentation/controllers/auth_providers.dart';
import 'package:financepilot/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Shown after sign-up while the user confirms the email. Resend is rate-limited client-side.
class VerifyEmailPage extends ConsumerStatefulWidget {
  const new({required this.email, super.key});

  final String email;
  static const resendCooldown = 60;

  @override
  ConsumerState<VerifyEmailPage> createState() => _VerifyEmailPageState();
}

class _VerifyEmailPageState extends ConsumerState<VerifyEmailPage> {
  int _secondsLeft = VerifyEmailPage.resendCooldown;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(
      Future.microtask(() => ref.read(authActionProvider.notifier).clear()),
    );
    _startCooldown();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _secondsLeft = VerifyEmailPage.resendCooldown);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_secondsLeft <= 1) t.cancel();
      setState(() => _secondsLeft--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _resend() async {
    final messenger = ScaffoldMessenger.of(context);
    final message = AppLocalizations.of(context).emailResent;
    final ok = await ref
        .read(authActionProvider.notifier)
        .run((repo) => repo.resendVerification(widget.email));
    if (!ok || !mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(message)));
    _startCooldown();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final waiting = _secondsLeft > 0;
    return AuthScaffold(
      title: l.verifyTitle,
      children: [
        Icon(
          Icons.mark_email_unread_outlined,
          size: 56,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: AppTokens.space16),
        Text(l.verifyBody(widget.email), textAlign: TextAlign.center),
        const SizedBox(height: AppTokens.space24),
        const AuthErrorBanner(),
        AuthSubmitButton(
          label: waiting ? l.resendIn(_secondsLeft) : l.resendEmail,
          onPressed: waiting || widget.email.isEmpty ? null : _resend,
        ),
        const SizedBox(height: AppTokens.space8),
        TextButton(
          onPressed: () => context.go(Routes.login),
          child: Text(l.backToLogin),
        ),
      ],
    );
  }
}
