import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/core/money/money_format.dart';
import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/core/theme/app_tokens.dart';
import 'package:financepilot/core/widgets/app_shell.dart';
import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/core/widgets/motion.dart';
import 'package:financepilot/features/accounts/presentation/controllers/accounts_providers.dart';
import 'package:financepilot/features/accounts/presentation/pages/accounts_page.dart';
import 'package:financepilot/features/alerts/presentation/controllers/alert_providers.dart';
import 'package:financepilot/features/alerts/presentation/widgets/alerts_button.dart';
import 'package:financepilot/features/budgets/presentation/controllers/budget_providers.dart';
import 'package:financepilot/features/budgets/presentation/widgets/budgets_summary.dart';
import 'package:financepilot/features/dashboard/domain/dashboard.dart';
import 'package:financepilot/features/dashboard/presentation/controllers/dashboard_providers.dart';
import 'package:financepilot/features/dashboard/presentation/widgets/dashboard_charts.dart';
import 'package:financepilot/features/household/domain/household.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Home: 8 KPIs and 7 charts for the chosen period, member and currency.
/// Every number comes from the `dashboard` database function.
class DashboardPage extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final overview = ref.watch(accountsOverviewProvider).value;
    final canWrite =
        ref.watch(currentHouseholdProvider).value?.myRole.canWrite ?? false;
    final Widget body;
    if (overview == null) {
      body = Center(child: Text(l.dashboardEmpty, textAlign: TextAlign.center));
    } else if (overview.accounts.isEmpty) {
      body = EmptyAccounts(
        onAdd: canWrite ? () => context.go(Routes.newAccount) : null,
      );
    } else {
      final data = ref.watch(dashboardDataProvider);
      body = RefreshIndicator(
        onRefresh: () {
          ref
            ..invalidate(budgetsProvider)
            ..invalidate(alertsProvider);
          return ref.refresh(dashboardDataProvider.future);
        },
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const _Filters(),
            AsyncBody(
              value: data,
              onRetry: () => ref.invalidate(dashboardDataProvider),
              data: (d) => d == null ? const SizedBox.shrink() : _Content(d),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        leading: shellMenuButton(context),
        title: Text(l.navDashboard),
        actions: const [AlertsButton()],
      ),
      body: body,
    );
  }
}

class _Filters extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final filter = ref.watch(dashboardFilterStateProvider);
    final household = ref.watch(currentHouseholdProvider).value;
    final members = household == null
        ? const <HouseholdMember>[]
        : ref.watch(householdMembersProvider(household.id)).value ??
              const <HouseholdMember>[];
    void set(DashboardFilter f) =>
        ref.read(dashboardFilterStateProvider.notifier).set(f);
    final currency = filter.currency ?? household?.baseCurrency;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final p in DashboardPeriod.values)
            ChoiceChip(
              key: Key('period-${p.name}'),
              label: Text(_periodLabel(l, p)),
              selected: filter.period == p,
              onSelected: (_) => set(filter.copyWith(period: p)),
            ),
          if (members.length > 1)
            DropdownButton<String?>(
              key: const Key('member-filter'),
              value: members.any((m) => m.userId == filter.memberId)
                  ? filter.memberId
                  : null,
              underline: const SizedBox.shrink(),
              items: [
                DropdownMenuItem(child: Text(l.wholeHousehold)),
                for (final m in members)
                  DropdownMenuItem(value: m.userId, child: Text(m.displayName)),
              ],
              onChanged: (id) => set(filter.copyWith(memberId: () => id)),
            ),
          SegmentedButton<Currency>(
            key: const Key('currency-filter'),
            showSelectedIcon: false,
            segments: [
              for (final c in Currency.values)
                ButtonSegment(value: c, label: Text(c.code)),
            ],
            selected: {?currency},
            emptySelectionAllowed: true,
            onSelectionChanged: (s) => set(
              filter.copyWith(
                currency: () => s.isEmpty || s.first == household?.baseCurrency
                    ? null
                    : s.first,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _periodLabel(AppLocalizations l, DashboardPeriod p) => switch (p) {
  DashboardPeriod.thisMonth => l.periodThisMonth,
  DashboardPeriod.lastMonth => l.periodLastMonth,
  DashboardPeriod.last3Months => l.periodLast3Months,
  DashboardPeriod.thisYear => l.periodThisYear,
};

class _Content extends StatelessWidget {
  const new(this.data);

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        final kpis = _KpiGrid(data: data, columns: wide ? 4 : 2);
        final charts = [IncomeExpenseChart(data: data), TrendsCard(data: data)];
        final side = Column(
          children: [
            CategoryBreakdown(data: data),
            const BudgetsSummary(),
          ],
        );
        return Padding(
          padding: const EdgeInsets.all(12),
          child: wide
              ? Column(
                  children: [
                    kpis,
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 8, child: Column(children: charts)),
                        Expanded(flex: 4, child: side),
                      ],
                    ),
                  ],
                )
              : Column(children: [kpis, charts.first, side, charts.last]),
        );
      },
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const new({required this.data, required this.columns});

  final DashboardData data;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final k = data.kpis;
    final rate = k.savingsRate;
    final cards = [
      (
        'kpi-balance',
        l.kpiBalance,
        k.balance,
        null,
        Icons.account_balance_wallet_rounded,
      ),
      (
        'kpi-income',
        l.kpiIncome,
        k.income,
        _change(l, k.income, k.prevIncome),
        Icons.south_west_rounded,
      ),
      (
        'kpi-expense',
        l.kpiExpense,
        k.expense,
        _change(l, k.expense, k.prevExpense),
        Icons.north_east_rounded,
      ),
      (
        'kpi-savings',
        l.kpiSavings,
        k.savings,
        rate == null ? null : l.kpiSavingsRate((rate * 100).round()),
        Icons.savings_rounded,
      ),
      (
        'kpi-cash-flow',
        l.kpiCashFlow,
        k.cashFlow,
        l.kpiCashFlowHint,
        Icons.waves_rounded,
      ),
      ('kpi-net-worth', l.kpiNetWorth, k.netWorth, null, Icons.diamond_rounded),
      ('kpi-debts', l.kpiDebts, k.debts, null, Icons.credit_card_rounded),
      (
        'kpi-investments',
        l.kpiInvestments,
        k.investments,
        null,
        Icons.trending_up_rounded,
      ),
    ];
    return GridView.count(
      crossAxisCount: columns,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: columns == 4 ? 2.1 : 1.35,
      mainAxisSpacing: 4,
      crossAxisSpacing: 4,
      children: [
        for (final (i, (key, label, value, hint, icon)) in cards.indexed)
          FadeSlideIn(
            delay: Duration(milliseconds: 40 * i),
            child: _KpiCard(
              key: Key(key),
              label: label,
              value: value,
              hint: hint,
              icon: icon,
              highlight: i == 0,
              currency: data.currency,
            ),
          ),
      ],
    );
  }

  static String? _change(AppLocalizations l, double now, double before) {
    if (before == 0) return null;
    final pct = ((now - before) / before * 100).round();
    return l.kpiVsPrevious(pct);
  }
}

class _KpiCard extends StatelessWidget {
  const new({
    required this.label,
    required this.value,
    required this.currency,
    required this.icon,
    this.hint,
    this.highlight = false,
    super.key,
  });

  final String label;
  final double value;
  final Currency currency;
  final IconData icon;
  final String? hint;

  /// The headline card gets the brand gradient.
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final fg = highlight ? Colors.white : scheme.onSurface;
    final muted = highlight
        ? Colors.white.withValues(alpha: 0.8)
        : scheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.all(4),
      child: HoverLift(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: highlight ? AppTokens.brandGradient : null,
            color: highlight ? null : scheme.surface,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            border: highlight ? null : Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: highlight
                          ? Colors.white.withValues(alpha: 0.2)
                          : scheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      icon,
                      size: 16,
                      color: highlight ? Colors.white : scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: muted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              // Counts up from zero the first time the figure appears.
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: value),
                duration: AppTokens.slow,
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatMoney(v, currency, locale: locale),
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
              ),
              if (hint != null)
                Text(
                  hint!,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                )
              else
                const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
