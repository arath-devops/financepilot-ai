import 'package:financepilot/core/money/money_format.dart';
import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/features/dashboard/presentation/widgets/dashboard_charts.dart';
import 'package:financepilot/features/forecast/domain/financial_health.dart';
import 'package:financepilot/features/forecast/presentation/controllers/financial_health_providers.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Financial score (0-100) and the cash-flow forecast at 3, 6 and 12 months.
class ForecastPage extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.forecastTitle)),
      body: AsyncBody(
        value: ref.watch(financialHealthProvider),
        onRetry: () => ref.invalidate(financialHealthProvider),
        data: (health) => health.scores.isEmpty && health.forecasts.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(l.forecastEmpty, textAlign: TextAlign.center),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
                children: [
                  if (health.scores.isNotEmpty) _ScoreCard(health.scores),
                  if (health.forecasts.isNotEmpty)
                    _ForecastCard(health.forecasts),
                ],
              ),
      ),
    );
  }
}

class _ScoreCard extends StatelessWidget {
  const new(this.scores);

  /// Newest first.
  final List<FinancialScore> scores;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final now = scores.first;
    final delta = scores.length > 1 ? now.score - scores[1].score : 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.scoreTitle, style: theme.textTheme.titleMedium),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text('${now.score}', style: theme.textTheme.displayMedium),
                const Text(' / 100'),
                const Spacer(),
                if (delta != 0)
                  Text(delta > 0 ? l.scoreUp(delta) : l.scoreDown(-delta)),
              ],
            ),
            if (scores.length > 1) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 80,
                child: Semantics(
                  label: l.scoreTrend,
                  child: LineChart(
                    LineChartData(
                      minY: 0,
                      maxY: 100,
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      titlesData: const FlTitlesData(show: false),
                      lineBarsData: [
                        LineChartBarData(
                          spots: [
                            for (final (i, s) in scores.reversed.indexed)
                              FlSpot(i.toDouble(), s.score.toDouble()),
                          ],
                          color: ChartColors.of(context).primary,
                          barWidth: 2,
                          dotData: const FlDotData(show: false),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            for (final c in now.components) _ComponentRow(c),
          ],
        ),
      ),
    );
  }
}

class _ComponentRow extends StatelessWidget {
  const new(this.c);

  final ScoreComponent c;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final small = Theme.of(context).textTheme.bodySmall;
    final points = c.points;
    final (name, tip) = switch (c.key) {
      'savings_rate' => (l.scoreSavingsRate, l.scoreSavingsRateTip),
      'emergency_fund' => (l.scoreEmergencyFund, l.scoreEmergencyFundTip),
      'debt_load' => (l.scoreDebtLoad, l.scoreDebtLoadTip),
      'credit_use' => (l.scoreCreditUse, l.scoreCreditUseTip),
      'budget_adherence' => (l.scoreBudgets, l.scoreBudgetsTip),
      'income_stability' => (l.scoreIncomeStability, l.scoreIncomeStabilityTip),
      _ => (l.scoreGoals, l.scoreGoalsTip),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(name)),
              Text(
                points == null
                    ? l.scoreNoData
                    : l.scorePoints(
                        NumberFormat.decimalPattern().format(points),
                        c.weight,
                      ),
                style: small,
              ),
            ],
          ),
          LinearProgressIndicator(
            value: points == null ? 0 : points / c.weight,
          ),
          if (points != null && points < c.weight * 0.8)
            Text(tip, style: small),
        ],
      ),
    );
  }
}

class _ForecastCard extends ConsumerStatefulWidget {
  const new(this.forecasts);

  final List<Forecast> forecasts;

  @override
  ConsumerState<_ForecastCard> createState() => _ForecastCardState();
}

class _ForecastCardState extends ConsumerState<_ForecastCard> {
  int _days = 90;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = ChartColors.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final currency = ref.watch(currentHouseholdProvider).value?.baseCurrency;
    String money(double v) => currency == null
        ? v.toStringAsFixed(2)
        : formatMoney(v, currency, locale: locale);
    String date(DateTime d) => DateFormat.yMMMd(locale).format(d);

    final scenarios = [
      ('conservative', l.forecastConservative, c.secondary),
      ('probable', l.forecastProbable, c.primary),
      ('optimistic', l.forecastOptimistic, c.previous),
    ];
    final shown = [
      for (final (key, name, color) in scenarios)
        if (widget.forecasts
                .where((f) => f.horizonDays == _days && f.scenario == key)
                .firstOrNull
            case final f?)
          (f, name, color),
    ];
    final probable = shown
        .where((s) => s.$1.scenario == 'probable')
        .firstOrNull
        ?.$1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        SegmentedButton<int>(
          segments: [
            ButtonSegment(value: 90, label: Text(l.forecastMonths(3))),
            ButtonSegment(value: 180, label: Text(l.forecastMonths(6))),
            ButtonSegment(value: 365, label: Text(l.forecastMonths(12))),
          ],
          selected: {_days},
          onSelectionChanged: (s) => setState(() => _days = s.first),
        ),
        ChartCard(
          title: l.forecastChartTitle,
          legend: [for (final (_, name, color) in shown) (color, name)],
          semantics: [
            for (final (f, name, _) in shown)
              '$name: ${money(f.points.last.$2)}',
          ].join('. '),
          child: LineChart(
            LineChartData(
              gridData: const FlGridData(drawVerticalLine: false),
              borderData: FlBorderData(show: false),
              titlesData: const FlTitlesData(
                topTitles: AxisTitles(),
                rightTitles: AxisTitles(),
                bottomTitles: AxisTitles(),
                leftTitles: AxisTitles(),
              ),
              lineBarsData: [
                for (final (f, _, color) in shown)
                  LineChartBarData(
                    spots: [
                      for (final (i, p) in f.points.indexed)
                        FlSpot(i.toDouble(), p.$2),
                    ],
                    color: color,
                    barWidth: 2,
                    dotData: const FlDotData(show: false),
                  ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (f, name, _) in shown)
                  Row(
                    children: [
                      Expanded(child: Text(name)),
                      Text(money(f.points.last.$2)),
                    ],
                  ),
                if (probable != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    l.forecastBasis(
                      money(probable.monthlyIncome),
                      money(probable.monthlyExpense),
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (probable.negativeOn != null)
                    Text(
                      l.forecastNegative(date(probable.negativeOn!)),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  if (probable.historyMonths < 3)
                    Text(
                      l.forecastFewData,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
