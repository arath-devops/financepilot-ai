import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/features/alerts/domain/alert.dart';
import 'package:financepilot/features/alerts/presentation/controllers/alert_providers.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// The household's notices, newest first. Opening the page reads them.
class AlertsPage extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends ConsumerState<AlertsPage> {
  Future<void> _markAllRead() async {
    final household = ref.read(currentHouseholdProvider).value;
    if (household == null) return;
    try {
      await ref.read(alertRepositoryProvider).markRead(household.id);
    } on AlertFailure {
      return;
    }
    ref.invalidate(alertsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final unread = ref.watch(unreadAlertsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.alertsTitle),
        actions: [
          if (unread > 0)
            IconButton(
              key: const Key('alerts-read-all'),
              tooltip: l.alertsMarkAllRead,
              onPressed: _markAllRead,
              icon: const Icon(Icons.done_all),
            ),
        ],
      ),
      body: AsyncBody(
        value: ref.watch(alertsProvider),
        onRetry: () => ref.invalidate(alertsProvider),
        data: (alerts) => alerts.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(l.alertsEmpty, textAlign: TextAlign.center),
                ),
              )
            : RefreshIndicator(
                onRefresh: () => ref.refresh(alertsProvider.future),
                child: ListView.separated(
                  itemCount: alerts.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) => _AlertTile(alerts[i]),
                ),
              ),
      ),
    );
  }
}

class _AlertTile extends StatelessWidget {
  const new(this.alert);

  final AppAlert alert;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final (icon, color) = switch (alert.severity) {
      AlertSeverity.info => (Icons.info_outline, theme.colorScheme.primary),
      AlertSeverity.warning => (
        Icons.warning_amber_rounded,
        theme.brightness == Brightness.dark
            ? const Color(0xFFF2B84B)
            : const Color(0xFFB26B00),
      ),
      AlertSeverity.critical => (Icons.error_outline, theme.colorScheme.error),
    };
    return ListTile(
      key: Key('alert-${alert.id}'),
      leading: Icon(icon, color: color),
      title: Text(
        alert.title,
        style: alert.unread
            ? const TextStyle(fontWeight: FontWeight.w600)
            : null,
      ),
      subtitle: Text(
        [
          ?alert.body,
          DateFormat.MMMd(locale).add_Hm().format(alert.createdAt),
        ].join('\n'),
      ),
      isThreeLine: alert.body != null,
      trailing: alert.unread
          ? Icon(Icons.circle, size: 10, color: theme.colorScheme.primary)
          : null,
    );
  }
}
