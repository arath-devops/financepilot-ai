import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/auth/presentation/controllers/auth_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Settings hub. For now: account summary and sign out (profile, family and preferences come later).
class MorePage extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final status = ref.watch(authStatusProvider).value;
    final user = status is Authenticated ? status.user : null;
    return Scaffold(
      appBar: AppBar(title: Text(l.navMore)),
      body: ListView(
        children: [
          if (user != null)
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person_outline)),
              title: Text(user.firstName ?? user.email),
              subtitle: Text(user.email),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: Text(l.signOut),
            onTap: () => ref
                .read(authActionProvider.notifier)
                .run((repo) => repo.signOut()),
          ),
        ],
      ),
    );
  }
}
