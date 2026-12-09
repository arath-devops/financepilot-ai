import 'dart:async';

import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/core/theme/app_tokens.dart';
import 'package:financepilot/features/auth/domain/auth_repository.dart';
import 'package:financepilot/features/auth/domain/validators.dart';
import 'package:financepilot/features/auth/presentation/controllers/auth_providers.dart';
import 'package:financepilot/features/auth/presentation/widgets/auth_messages.dart';
import 'package:financepilot/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:financepilot/features/auth/presentation/widgets/password_field.dart';
import 'package:financepilot/features/auth/presentation/widgets/social_sign_in_buttons.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class LoginPage extends ConsumerStatefulWidget {
  const new({this.from, super.key});

  /// Location to return to after signing in (set by the route guard).
  final String? from;

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _rememberMe = true;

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
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    // On success the route guard moves to the dashboard (or `from`).
    await ref
        .read(authActionProvider.notifier)
        .run(
          (repo) => repo.signIn(
            email: _email.text,
            password: _password.text,
            rememberMe: _rememberMe,
          ),
        );
  }

  Future<void> _social(SocialProvider provider) => ref
      .read(authActionProvider.notifier)
      .run(
        (repo) => repo.signInWithProvider(provider, rememberMe: _rememberMe),
      );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final loading = ref.watch(authActionProvider).isLoading;
    return AuthScaffold(
      title: l.signIn,
      subtitle: l.authTagline,
      children: [
        const AuthErrorBanner(),
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(labelText: l.emailLabel),
                  validator: (v) => l.fieldError(AuthValidators.email(v)),
                ),
                const SizedBox(height: AppTokens.space16),
                PasswordField(
                  controller: _password,
                  label: l.passwordLabel,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  validator: (v) => l.fieldError(AuthValidators.notEmpty(v)),
                ),
                // Wrap so the link drops below the checkbox on narrow phones.
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: _rememberMe,
                          onChanged: (v) =>
                              setState(() => _rememberMe = v ?? true),
                        ),
                        GestureDetector(
                          onTap: () =>
                              setState(() => _rememberMe = !_rememberMe),
                          child: Text(l.rememberMe),
                        ),
                      ],
                    ),
                    TextButton(
                      onPressed: () => context.go(Routes.forgotPassword),
                      child: Text(l.forgotPasswordLink),
                    ),
                  ],
                ),
                const SizedBox(height: AppTokens.space8),
                AuthSubmitButton(label: l.signIn, onPressed: _submit),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppTokens.space24),
        SocialSignInButtons(onSelected: _social, enabled: !loading),
        const SizedBox(height: AppTokens.space8),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l.noAccount),
            TextButton(
              onPressed: () => context.go(Routes.register),
              child: Text(l.createAccount),
            ),
          ],
        ),
      ],
    );
  }
}
