import 'package:financepilot/core/theme/app_tokens.dart';
import 'package:financepilot/features/auth/domain/auth_repository.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class SocialSignInButtons extends StatelessWidget {
  const new({required this.onSelected, required this.enabled, super.key});

  final ValueChanged<SocialProvider> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final items = [
      (SocialProvider.google, Icons.g_mobiledata, l.continueWithGoogle),
      (SocialProvider.apple, Icons.apple, l.continueWithApple),
      (SocialProvider.microsoft, Icons.window, l.continueWithMicrosoft),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: Divider()),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space12,
              ),
              child: Text(
                l.orContinueWith,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const Expanded(child: Divider()),
          ],
        ),
        const SizedBox(height: AppTokens.space16),
        for (final (provider, icon, label) in items) ...[
          OutlinedButton.icon(
            onPressed: enabled ? () => onSelected(provider) : null,
            icon: Icon(icon),
            label: Text(label),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
          ),
          const SizedBox(height: AppTokens.space8),
        ],
      ],
    );
  }
}
