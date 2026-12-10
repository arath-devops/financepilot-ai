import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/features/admin/domain/admin.dart';
import 'package:financepilot/features/admin/presentation/controllers/admin_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Platform admin panel: users, usage, storage, AI and recent activity.
class AdminPage extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final n = NumberFormat.decimalPattern(locale);
    return Scaffold(
      appBar: AppBar(title: Text(l.adminTitle)),
      body: AsyncBody(
        value: ref.watch(adminOverviewProvider),
        onRetry: () => ref.invalidate(adminOverviewProvider),
        data: (o) {
          String count(String key) => n.format(o.stats[key] as num? ?? 0);
          final ai = (o.stats['ai_by_feature'] as Map? ?? const {})
              .cast<String, Map<String, dynamic>>();
          return RefreshIndicator(
            onRefresh: () => ref.refresh(adminOverviewProvider.future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
              children: [
                _Section(l.adminUsers, [
                  (l.adminRegistered, count('users')),
                  (l.adminNewUsers, count('new_users_last_30d')),
                  (l.adminActiveUsers, count('active_users_last_7d')),
                ]),
                _Section(l.adminUsage, [
                  (l.adminHouseholds, count('households')),
                  (l.adminAccounts, count('accounts')),
                  (l.adminTransactions, count('transactions')),
                  (l.adminImports, count('imports_last_7d')),
                  (l.adminImportsFailed, count('imports_failed_last_7d')),
                  (
                    l.adminStorage,
                    _bytes(o.stats['storage_bytes'] as num? ?? 0),
                  ),
                ]),
                _Section(l.adminAi, [
                  (l.adminAiCalls, count('ai_calls_last_30d')),
                  (l.adminAiFailed, count('ai_failed_last_30d')),
                  (l.adminAiCost, _usd(o.stats['ai_cost_usd_last_30d'])),
                  for (final e in ai.entries)
                    (
                      e.key,
                      '${n.format(e.value['calls'] as num)} · ${_usd(e.value['cost_usd'])}',
                    ),
                ]),
                _Log(l.adminActivity, o.activity, locale),
                _Log(l.adminAudit, o.audit, locale),
              ],
            ),
          );
        },
      ),
    );
  }
}

String _usd(Object? v) => 'US\$${((v as num?) ?? 0).toStringAsFixed(2)}';

String _bytes(num b) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var v = b.toDouble();
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v.toStringAsFixed(i == 0 ? 0 : 1)} ${units[i]}';
}

class _Section extends StatelessWidget {
  const new(this.title, this.rows);

  final String title;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(child: Text(label)),
                  Text(value),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

class _Log extends StatelessWidget {
  const new(this.title, this.entries, this.locale);

  final String title;
  final List<LogEntry> entries;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final date = DateFormat.yMMMd(locale).add_Hm();
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (entries.isEmpty) ListTile(title: Text(l.adminNoActivity)),
            for (final e in entries)
              ListTile(
                dense: true,
                title: Text(e.what),
                subtitle: Text(date.format(e.at.toLocal())),
              ),
          ],
        ),
      ),
    );
  }
}
