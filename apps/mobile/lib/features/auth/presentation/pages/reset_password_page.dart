import 'dart:async';

import 'package:financepilot/core/theme/app_tokens.dart';
import 'package:financepilot/features/auth/domain/validators.dart';
import 'package:financepilot/features/auth/presentation/controllers/auth_providers.dart';
import 'package:financepilot/features/auth/presentation/widgets/auth_messages.dart';
import 'package:financepilot/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:financepilot/features/auth/presentation/widgets/password_field.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Reached from the recovery email link (the guard sends RecoveringPassword sessions here).
class ResetPasswordPage extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(
      Future.microtask(() => ref.read(authActionProvider.notifier).clear()),
    );
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final messenger = ScaffoldMessenger.of(context);
    final message = AppLocalizations.of(context).passwordUpdated;
    final ok = await ref
        .read(authActionProvider.notifier)
        .run((repo) => repo.updatePassword(_password.text));
    // The session leaves the recovery state and the guard opens the dashboard.
    if (ok) messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AuthScaffold(
      title: l.resetTitle,
      children: [
        const AuthErrorBanner(),
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PasswordField(
                controller: _password,
                label: l.newPasswordLabel,
                helperText: l.passwordHint,
                autofillHints: const [AutofillHints.newPassword],
                validator: (v) => l.fieldError(AuthValidators.newPassword(v)),
              ),
              const SizedBox(height: AppTokens.space16),
              PasswordField(
                controller: _confirm,
                label: l.confirmPasswordLabel,
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                validator: (v) => l.fieldError(
                  AuthValidators.confirmPassword(v, _password.text),
                ),
              ),
              const SizedBox(height: AppTokens.space24),
              AuthSubmitButton(label: l.savePassword, onPressed: _submit),
            ],
          ),
        ),
      ],
    );
  }
}
