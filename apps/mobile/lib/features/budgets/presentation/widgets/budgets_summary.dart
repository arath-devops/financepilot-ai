import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/features/budgets/presentation/controllers/budget_providers.dart';
import 'package:financepilot/features/budgets/presentation/widgets/budget_card.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Dashboard block: the three budgets closest to (or past) their limit.
class BudgetsSummary extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budgets = ref.watch(budgetsProvider).value ?? const [];
    if (budgets.isEmpty) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    return Column(
      key: const Key('dashboard-budgets'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 0, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l.budgetsTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton(
                onPressed: () => context.go(Routes.budgets),
                child: Text(l.seeAll),
              ),
            ],
          ),
        ),
        for (final b in budgets.take(3))
          BudgetCard(
            budget: b,
            compact: true,
            onTap: () => context.go(Routes.budgets),
          ),
      ],
    );
  }
}
