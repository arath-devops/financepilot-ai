import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/features/alerts/presentation/controllers/alert_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Bell with the number of unread alerts.
class AlertsButton extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadAlertsProvider);
    return IconButton(
      key: const Key('alerts-button'),
      tooltip: AppLocalizations.of(context).alertsUnread(unread),
      onPressed: () => context.go(Routes.alerts),
      icon: Badge.count(
        count: unread,
        isLabelVisible: unread > 0,
        child: Icon(
          unread > 0 ? Icons.notifications : Icons.notifications_none,
        ),
      ),
    );
  }
}
