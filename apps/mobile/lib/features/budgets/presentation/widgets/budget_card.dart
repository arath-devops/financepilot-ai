import 'package:financepilot/core/money/money_format.dart';
import 'package:financepilot/features/budgets/domain/budget.dart';
import 'package:financepilot/features/transactions/presentation/widgets/transaction_labels.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Status colors are reserved for state and always travel with an icon and a
/// label, never color alone.
({Color color, IconData icon, String label}) budgetHealthStyle(
  BuildContext context,
  BudgetHealth health,
) {
  final l = AppLocalizations.of(context);
  final scheme = Theme.of(context).colorScheme;
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (health) {
    BudgetHealth.ok => (
      color: scheme.primary,
      icon: Icons.check_circle_outline,
      label: l.budgetHealthOk,
    ),
    BudgetHealth.warning => (
      color: dark ? const Color(0xFFF2B84B) : const Color(0xFFB26B00),
      icon: Icons.warning_amber_rounded,
      label: l.budgetHealthWarning,
    ),
    BudgetHealth.over => (
      color: scheme.error,
      icon: Icons.error_outline,
      label: l.budgetHealthOver,
    ),
  };
}

/// One budget: how much went out, how much is left and where the pace leads.
class BudgetCard extends StatelessWidget {
  const new({
    required this.budget,
    this.memberName,
    this.onTap,
    this.compact = false,
    super.key,
  });

  final Budget budget;
  final String? memberName;
  final VoidCallback? onTap;

  /// Dashboard version: no pace, carry-over or days left.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    String money(double v) => formatMoney(v, budget.currency, locale: locale);
    final style = budgetHealthStyle(context, budget.health);
    final b = budget;

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(categoryIcon(b.categoryIcon), size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      memberName == null
                          ? b.categoryName
                          : '${b.categoryName} · $memberName',
                      style: theme.textTheme.titleSmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(style.icon, size: 16, color: style.color),
                  const SizedBox(width: 4),
                  Text(
                    style.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: style.color,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: b.ratio.clamp(0, 1).toDouble(),
                  minHeight: 8,
                  color: style.color,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  // The bar stops at 100 %; the real share goes in the label.
                  semanticsLabel:
                      '${b.categoryName}, ${(b.ratio * 100).round()} %',
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l.budgetSpentOf(money(b.spent), money(b.available)),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  Text(
                    b.remaining >= 0
                        ? l.budgetLeft(money(b.remaining))
                        : l.budgetOver(money(-b.remaining)),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: b.remaining >= 0 ? null : style.color,
                      fontWeight: b.remaining >= 0 ? null : FontWeight.w600,
                    ),
                  ),
                ],
              ),
              if (!compact) ...[
                const SizedBox(height: 4),
                Text(
                  [
                    l.budgetDaysLeft(b.daysLeft),
                    if (b.trendingOver) l.budgetTrending(money(b.projected)),
                    if (b.carried > 0) l.budgetCarried(money(b.carried)),
                  ].join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
