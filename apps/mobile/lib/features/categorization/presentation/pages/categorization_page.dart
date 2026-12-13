import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/core/widgets/motion.dart';
import 'package:financepilot/features/categorization/domain/categorization.dart';
import 'package:financepilot/features/categorization/presentation/controllers/categorization_providers.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/features/transactions/domain/transaction.dart';
import 'package:financepilot/features/transactions/presentation/controllers/transactions_providers.dart';
import 'package:financepilot/features/transactions/presentation/widgets/transaction_labels.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// What the app learned about the household's merchants, and a button to let
/// the AI categorize what no rule covers.
class CategorizationPage extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<CategorizationPage> createState() => _CategorizationPageState();
}

class _CategorizationPageState extends ConsumerState<CategorizationPage> {
  bool _running = false;
  AiRunResult? _result;

  void _refresh() => ref
    ..invalidate(categorizationStatsProvider)
    ..invalidate(categoryRulesProvider)
    ..invalidate(transactionListProvider);

  Future<void> _runAi() async {
    final l = AppLocalizations.of(context);
    final household = ref.read(currentHouseholdProvider).value;
    if (household == null) return;
    setState(() {
      _running = true;
      _result = null;
    });
    try {
      final result = await ref
          .read(categorizationRepositoryProvider)
          .runAi(household.id);
      if (!mounted) return;
      setState(() => _result = result);
      _refresh();
    } on CategorizationFailure catch (e) {
      if (!mounted) return;
      showSnack(
        context,
        e.aiUnavailable
            ? l.aiUnavailable
            : e.network
            ? l.authErrorNetwork
            : l.aiFailed,
      );
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _changeRule(CategoryRule rule) async {
    final l = AppLocalizations.of(context);
    final categories = (ref.read(categoriesProvider).value ?? const [])
        .where((c) => c.kind != TxDirection.transfer)
        .toList();
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(title: Text(l.ruleChangeTitle(rule.merchant))),
            for (final c in categories)
              ListTile(
                leading: Icon(categoryIcon(c.icon)),
                title: Text(c.name),
                selected: c.id == rule.categoryId,
                onTap: () => Navigator.pop(context, c.id),
              ),
          ],
        ),
      ),
    );
    if (id == null || id == rule.categoryId || !mounted) return;
    await _guard(
      () => ref.read(categorizationRepositoryProvider).updateRule(rule.id, id),
      l.ruleUpdated,
    );
  }

  Future<void> _deleteRule(CategoryRule rule) async {
    final l = AppLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      message: l.ruleDeleteConfirm(rule.merchant),
      confirmLabel: l.delete,
    );
    if (!ok || !mounted) return;
    await _guard(
      () => ref.read(categorizationRepositoryProvider).deleteRule(rule.id),
      l.ruleDeleted,
    );
  }

  Future<void> _guard(Future<void> Function() body, String done) async {
    final l = AppLocalizations.of(context);
    try {
      await body();
      if (!mounted) return;
      _refresh();
      showSnack(context, done);
    } on CategorizationFailure catch (e) {
      if (!mounted) return;
      showSnack(context, e.network ? l.authErrorNetwork : l.authErrorUnknown);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final stats = ref.watch(categorizationStatsProvider);
    final rules = ref.watch(categoryRulesProvider);
    // Loaded ahead so the "change category" sheet opens instantly.
    ref.watch(categoriesProvider);
    final canWrite =
        ref.watch(currentHouseholdProvider).value?.myRole.canWrite ?? false;
    return Scaffold(
      appBar: AppBar(title: Text(l.categorizationTitle)),
      body: AsyncBody(
        value: stats,
        onRetry: _refresh,
        data: (stats) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: staggerAll([
                _StatsCard(stats: stats),
                if (stats.uncategorized > 0) ...[
                  const SizedBox(height: 12),
                  Text(
                    l.categorizationPending(stats.pending, stats.review),
                    key: const Key('pending-text'),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (canWrite && stats.pending > 0)
                        FilledButton.icon(
                          key: const Key('run-ai'),
                          onPressed: _running ? null : _runAi,
                          icon: _running
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.auto_awesome),
                          label: Text(l.runAi),
                        ),
                      OutlinedButton(
                        onPressed: () {
                          ref
                              .read(transactionFilterStateProvider.notifier)
                              .set(
                                const TransactionFilter(uncategorized: true),
                              );
                          context.go(Routes.transactions);
                        },
                        child: Text(l.reviewPending),
                      ),
                    ],
                  ),
                ],
                if (_result case final r?) ...[
                  const SizedBox(height: 8),
                  Text(
                    l.aiResult(r.categorized, r.review),
                    key: const Key('ai-result'),
                  ),
                ],
                const SizedBox(height: 24),
                Text(
                  l.learnedTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  l.learnedIntro,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                ...switch (rules) {
                  AsyncData(:final value) when value.isEmpty => [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(l.learnedEmpty),
                    ),
                  ],
                  AsyncData(:final value) => [
                    for (final rule in value)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          child: Icon(categoryIcon(rule.categoryIcon)),
                        ),
                        title: Text(rule.merchant),
                        subtitle: Text(
                          '${rule.categoryName} · ${l.ruleHits(rule.hits)}',
                        ),
                        onTap: canWrite ? () => _changeRule(rule) : null,
                        trailing: canWrite
                            ? IconButton(
                                tooltip: l.delete,
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => _deleteRule(rule),
                              )
                            : null,
                      ),
                  ],
                  _ => [
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ],
                },
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const new({required this.stats});

  final CategorizationStats stats;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final percent = (stats.automaticShare * 100).round();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              stats.total == 0
                  ? l.categorizationEmpty
                  : l.categorizationShare(percent),
              key: const Key('auto-share'),
              style: theme.textTheme.titleMedium,
            ),
            if (stats.total > 0) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(value: stats.automaticShare),
              const SizedBox(height: 12),
              Text(
                l.categorizationBreakdown(
                  stats.byRule,
                  stats.byKeyword,
                  stats.byAi,
                  stats.byUser,
                ),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
