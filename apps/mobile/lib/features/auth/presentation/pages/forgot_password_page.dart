import 'dart:async';

import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/core/theme/app_tokens.dart';
import 'package:financepilot/features/auth/domain/validators.dart';
import 'package:financepilot/features/auth/presentation/controllers/auth_providers.dart';
import 'package:financepilot/features/auth/presentation/widgets/auth_messages.dart';
import 'package:financepilot/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class ForgotPasswordPage extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends ConsumerState<ForgotPasswordPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  String? _sentTo;

  @override
  void initState() {
    super.initState();
    unawaited(
      Future.microtask(() => ref.read(authActionProvider.notifier).clear()),
    );
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final email = _email.text.trim();
    final ok = await ref
        .read(authActionProvider.notifier)
        .run((repo) => repo.sendPasswordReset(email));
    if (ok && mounted) setState(() => _sentTo = email);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AuthScaffold(
      title: l.forgotTitle,
      subtitle: _sentTo == null ? l.forgotBody : null,
      children: [
        if (_sentTo != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppTokens.space16),
              child: Row(
                children: [
                  const Icon(Icons.mark_email_read_outlined),
                  const SizedBox(width: AppTokens.space12),
                  Expanded(child: Text(l.resetLinkSent(_sentTo!))),
                ],
              ),
            ),
          )
        else ...[
          const AuthErrorBanner(),
          Form(
            key: _form,
            child: TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(labelText: l.emailLabel),
              validator: (v) => l.fieldError(AuthValidators.email(v)),
            ),
          ),
          const SizedBox(height: AppTokens.space16),
          AuthSubmitButton(label: l.sendLink, onPressed: _submit),
        ],
        const SizedBox(height: AppTokens.space8),
        TextButton(
          onPressed: () => context.go(Routes.login),
          child: Text(l.backToLogin),
        ),
      ],
    );
  }
}
