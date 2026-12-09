import 'dart:async';

import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/core/theme/app_tokens.dart';
import 'package:financepilot/features/auth/domain/auth_repository.dart';
import 'package:financepilot/features/auth/domain/validators.dart';
import 'package:financepilot/features/auth/presentation/controllers/auth_providers.dart';
import 'package:financepilot/features/auth/presentation/widgets/auth_messages.dart';
import 'package:financepilot/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:financepilot/features/auth/presentation/widgets/password_field.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class RegisterPage extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends ConsumerState<RegisterPage> {
  final _form = GlobalKey<FormState>();
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _secondLastName = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _accepted = false;
  bool _showAcceptError = false;

  @override
  void initState() {
    super.initState();
    unawaited(
      Future.microtask(() => ref.read(authActionProvider.notifier).clear()),
    );
  }

  @override
  void dispose() {
    for (final c in [
      _firstName,
      _lastName,
      _secondLastName,
      _email,
      _password,
      _confirm,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final valid = _form.currentState!.validate();
    setState(() => _showAcceptError = !_accepted);
    if (!valid || !_accepted) return;

    final locale = switch (Localizations.localeOf(context).languageCode) {
      'en' => 'en-US',
      'pt' => 'pt-BR',
      _ => 'es-MX',
    };
    var needsConfirmation = true;
    final ok = await ref.read(authActionProvider.notifier).run((repo) async {
      needsConfirmation = await repo.signUp(
        SignUpData(
          firstName: _firstName.text,
          lastName: _lastName.text,
          secondLastName: _secondLastName.text,
          email: _email.text,
          password: _password.text,
          locale: locale,
        ),
      );
    });
    if (ok && needsConfirmation && mounted) {
      context.go(
        Uri(
          path: Routes.verifyEmail,
          queryParameters: {'email': _email.text.trim()},
        ).toString(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    const gap = SizedBox(height: AppTokens.space16);
    return AuthScaffold(
      title: l.registerTitle,
      children: [
        const AuthErrorBanner(),
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _firstName,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.givenName],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(labelText: l.firstNameLabel),
                  validator: (v) =>
                      l.fieldError(AuthValidators.requiredName(v)),
                ),
                gap,
                TextFormField(
                  controller: _lastName,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.familyName],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(labelText: l.lastNameLabel),
                  validator: (v) =>
                      l.fieldError(AuthValidators.requiredName(v)),
                ),
                gap,
                TextFormField(
                  controller: _secondLastName,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(labelText: l.secondLastNameLabel),
                  validator: (v) =>
                      l.fieldError(AuthValidators.optionalName(v)),
                ),
                gap,
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(labelText: l.emailLabel),
                  validator: (v) => l.fieldError(AuthValidators.email(v)),
                ),
                gap,
                PasswordField(
                  controller: _password,
                  label: l.passwordLabel,
                  helperText: l.passwordHint,
                  autofillHints: const [AutofillHints.newPassword],
                  validator: (v) => l.fieldError(AuthValidators.newPassword(v)),
                ),
                gap,
                PasswordField(
                  controller: _confirm,
                  label: l.confirmPasswordLabel,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.done,
                  validator: (v) => l.fieldError(
                    AuthValidators.confirmPassword(v, _password.text),
                  ),
                ),
                gap,
                CheckboxListTile(
                  value: _accepted,
                  onChanged: (v) => setState(() {
                    _accepted = v ?? false;
                    _showAcceptError = false;
                  }),
                  title: Text(l.acceptTerms),
                  subtitle: _showAcceptError
                      ? Text(
                          l.acceptTermsRequired,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        )
                      : null,
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                ),
                gap,
                AuthSubmitButton(label: l.createAccount, onPressed: _submit),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppTokens.space8),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l.haveAccount),
            TextButton(
              onPressed: () => context.go(Routes.login),
              child: Text(l.signIn),
            ),
          ],
        ),
      ],
    );
  }
}
