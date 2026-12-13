import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/core/money/money_format.dart';
import 'package:financepilot/core/theme/app_tokens.dart';
import 'package:financepilot/core/widgets/motion.dart';
import 'package:financepilot/features/dashboard/domain/dashboard.dart';
import 'package:financepilot/features/transactions/presentation/widgets/transaction_labels.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Chart colors (validated for color blindness in light and dark).
/// Slot 1 is "this period / income", slot 2 is "expense", gray is "before".
class ChartColors {
  const new(this.primary, this.secondary, this.previous, this.grid);

  factory of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const ChartColors(
          Color(0xFF338CED),
          Color(0xFFE76624),
          Color(0xFF7A7A7A),
          Color(0x33FFFFFF),
        )
      : const ChartColors(
          Color(0xFF257DE0),
          Color(0xFFF47230),
          Color(0xFFB0B0B0),
          Color(0x1A000000),
        );

  final Color primary;
  final Color secondary;
  final Color previous;
  final Color grid;
}

String _locale(BuildContext context) =>
    Localizations.localeOf(context).toLanguageTag();

String _compact(double v, Currency c, String locale) =>
    '${c.symbol}${NumberFormat.compact(locale: locale == 'es' ? 'es_MX' : locale).format(v)}';

/// Card with a title, an optional legend and a chart of fixed height.
class ChartCard extends StatelessWidget {
  const new({
    required this.title,
    required this.child,
    this.legend = const [],
    this.height = 220,
    this.semantics,
    super.key,
  });

  final String title;
  final List<(Color, String)> legend;
  final Widget child;
  final double height;

  /// Spoken summary for screen readers.
  final String? semantics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            if (legend.isNotEmpty) ...[
              const SizedBox(height: 6),
              Legend(items: legend),
            ],
            const SizedBox(height: 12),
            Semantics(
              label: semantics,
              child: SizedBox(height: height, child: child),
            ),
          ],
        ),
      ),
    );
  }
}

class Legend extends StatelessWidget {
  const new({required this.items, super.key});

  final List<(Color, String)> items;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 16,
    runSpacing: 4,
    children: [
      for (final (color, label) in items)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 6),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
    ],
  );
}

FlGridData _grid(ChartColors c) => FlGridData(
  drawVerticalLine: false,
  getDrawingHorizontalLine: (_) => FlLine(color: c.grid, strokeWidth: 1),
);

/// Plays 0→1 once when a chart appears (or its data changes), so bars grow
/// and lines draw themselves. Instant when the system asks for less motion.
class _Reveal extends StatelessWidget {
  const new({required this.builder, super.key});

  final Widget Function(double t) builder;

  @override
  Widget build(BuildContext context) => reduceMotion(context)
      ? builder(1)
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (context, t, _) => builder(t),
        );
}

/// Fixed Y bounds so the axis does not rescale while values animate.
(double?, double?) _bounds(Iterable<double> ys, {bool fromZero = true}) {
  if (ys.isEmpty) return (null, null);
  var lo = ys.reduce(math.min);
  var hi = ys.reduce(math.max);
  if (fromZero) (lo, hi) = (math.min(lo, 0), math.max(hi, 0));
  return lo == hi ? (null, null) : (lo, hi);
}

AxisTitles _leftAxis(Currency currency, String locale, TextStyle? style) =>
    AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 52,
        getTitlesWidget: (v, meta) => SideTitleWidget(
          meta: meta,
          child: Text(_compact(v, currency, locale), style: style),
        ),
      ),
    );

const _none = AxisTitles();

FlTitlesData _titles({
  required Currency currency,
  required String locale,
  required TextStyle? style,
  required String Function(int i) bottom,
  int every = 1,
}) => FlTitlesData(
  topTitles: _none,
  rightTitles: _none,
  leftTitles: _leftAxis(currency, locale, style),
  bottomTitles: AxisTitles(
    sideTitles: SideTitles(
      showTitles: true,
      reservedSize: 24,
      interval: 1,
      getTitlesWidget: (v, meta) {
        final i = v.round();
        if (v != i || i % every != 0) return const SizedBox.shrink();
        return SideTitleWidget(
          meta: meta,
          child: Text(bottom(i), style: style),
        );
      },
    ),
  ),
);

String _month(DateTime m, String locale) =>
    DateFormat.MMM(locale == 'es' ? 'es_MX' : locale).format(m);

/// 1. Income vs expenses, last 12 months.
class IncomeExpenseChart extends StatelessWidget {
  const new({required this.data, super.key});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = ChartColors.of(context);
    final locale = _locale(context);
    final style = Theme.of(context).textTheme.labelSmall;
    final months = data.monthly;
    final (minY, maxY) = _bounds([
      for (final m in months) ...[m.income, m.expense],
    ]);
    return ChartCard(
      title: l.chartIncomeExpense,
      legend: [(c.primary, l.kpiIncome), (c.secondary, l.kpiExpense)],
      semantics: l.chartIncomeExpense,
      child: _Reveal(
        key: ObjectKey(data),
        builder: (t) => BarChart(
          duration: Duration.zero,
          BarChartData(
            minY: minY,
            maxY: maxY,
            gridData: _grid(c),
            borderData: FlBorderData(show: false),
            titlesData: _titles(
              currency: data.currency,
              locale: locale,
              style: style,
              every: 2,
              bottom: (i) =>
                  i < months.length ? _month(months[i].month, locale) : '',
            ),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipItem: (group, _, rod, rodIndex) => BarTooltipItem(
                  '${_month(months[group.x].month, locale)}\n'
                  '${rodIndex == 0 ? l.kpiIncome : l.kpiExpense}: '
                  '${formatMoney(rod.toY, data.currency, locale: locale)}',
                  const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ),
            barGroups: [
              for (final (i, m) in months.indexed)
                BarChartGroupData(
                  x: i,
                  barsSpace: 2,
                  barRods: [
                    _rod(m.income, c.primary, t: t),
                    _rod(m.expense, c.secondary, t: t),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

BarChartRodData _rod(double y, Color color, {double width = 6, double t = 1}) =>
    BarChartRodData(
      toY: y * t,
      width: width,
      // Fades toward the zero line, so the value end of the bar stands out.
      gradient: LinearGradient(
        begin: y >= 0 ? Alignment.bottomCenter : Alignment.topCenter,
        end: y >= 0 ? Alignment.topCenter : Alignment.bottomCenter,
        colors: [color.withValues(alpha: 0.55), color],
      ),
      borderRadius: BorderRadius.vertical(
        top: y >= 0 ? Radius.circular(width / 2) : Radius.zero,
        bottom: y < 0 ? Radius.circular(width / 2) : Radius.zero,
      ),
    );

/// 2. Spending by category: horizontal bars with the share of the total.
class CategoryBreakdown extends StatelessWidget {
  const new({required this.data, super.key});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = ChartColors.of(context);
    final locale = _locale(context);
    final items = data.byCategory;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.chartByCategory, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(l.chartNoSpending),
              ),
            for (final (i, item) in items.take(8).indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.1,
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            categoryIcon(item.icon),
                            size: 16,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.name.isEmpty ? l.noCategory : item.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          '${formatMoney(item.amount, data.currency, locale: locale)}'
                          ' · ${(item.share * 100).round()} %',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    _GrowBar(
                      share: item.share.clamp(0, 1).toDouble(),
                      track: c.grid,
                      delay: Duration(milliseconds: 60 * i),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Rounded share bar filled with the brand gradient; grows in, staggered.
class _GrowBar extends StatelessWidget {
  const new({
    required this.share,
    required this.track,
    this.delay = Duration.zero,
  });

  final double share;
  final Color track;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    final still = reduceMotion(context);
    final total = delay + AppTokens.slow;
    return Container(
      height: 8,
      decoration: BoxDecoration(
        color: track,
        borderRadius: BorderRadius.circular(4),
      ),
      alignment: Alignment.centerLeft,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: still ? share : 0, end: share),
        duration: still ? Duration.zero : total,
        curve: Interval(
          delay.inMilliseconds / total.inMilliseconds,
          1,
          curve: Curves.easeOutCubic,
        ),
        builder: (context, v, _) => FractionallySizedBox(
          widthFactor: v,
          child: Container(
            decoration: BoxDecoration(
              gradient: AppTokens.brandGradient,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
      ),
    );
  }
}

/// 3-7: one card with tabs, as in the design (sección 8).
class TrendsCard extends StatelessWidget {
  const new({required this.data, super.key});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Card(
      child: DefaultTabController(
        length: 5,
        child: Column(
          children: [
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(text: l.chartNetWorth),
                Tab(text: l.chartCashFlow),
                Tab(text: l.chartMonthCompare),
                Tab(text: l.chartYearCompare),
                Tab(text: l.chartSpendingTrend),
              ],
            ),
            SizedBox(
              height: 300,
              child: TabBarView(
                children: [
                  _NetWorthChart(data: data),
                  _CashFlowChart(data: data),
                  _CategoryCompareChart(data: data),
                  _YearCompareChart(data: data),
                  _SpendingTrendChart(data: data),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pane extends StatelessWidget {
  const new({required this.child, this.legend = const [], this.note});

  final Widget child;
  final List<(Color, String)> legend;
  final String? note;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (legend.isNotEmpty) Legend(items: legend),
        if (note != null)
          Text(note!, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        Expanded(child: child),
      ],
    ),
  );
}

/// A smooth line drawn left to right up to [t]; solid lines get a soft fill.
LineChartBarData _line(
  List<double> ys,
  Color color, {
  bool dashed = false,
  double t = 1,
}) {
  final end = t * (ys.length - 1);
  final cut = end.floor();
  return LineChartBarData(
    spots: [
      for (final (i, y) in ys.indexed)
        if (i <= cut) FlSpot(i.toDouble(), y),
      if (cut < ys.length - 1)
        FlSpot(end, lerpDouble(ys[cut], ys[cut + 1], end - cut)!),
    ],
    color: color,
    barWidth: dashed ? 2 : 3,
    isCurved: true,
    preventCurveOverShooting: true,
    isStrokeCapRound: true,
    dashArray: dashed ? [4, 4] : null,
    dotData: const FlDotData(show: false),
    belowBarData: BarAreaData(
      show: !dashed,
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color.withValues(alpha: 0.28), color.withValues(alpha: 0)],
      ),
    ),
  );
}

LineTouchData _lineTouch(
  Currency currency,
  String locale,
  List<String> names,
  String Function(int x) label,
) => LineTouchData(
  touchTooltipData: LineTouchTooltipData(
    getTooltipItems: (spots) => [
      for (final s in spots)
        LineTooltipItem(
          '${s.barIndex == 0 ? '${label(s.x.round())}\n' : ''}'
          '${names[s.barIndex]}: ${formatMoney(s.y, currency, locale: locale)}',
          const TextStyle(color: Colors.white, fontSize: 12),
        ),
    ],
  ),
);

/// 3. Net worth at the end of each month.
class _NetWorthChart extends StatelessWidget {
  const new({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = ChartColors.of(context);
    final locale = _locale(context);
    final style = Theme.of(context).textTheme.labelSmall;
    final points = data.netWorth;
    final (minY, maxY) = _bounds([
      for (final p in points) p.value,
    ], fromZero: false);
    return _Pane(
      note: l.chartNetWorthNote,
      child: _Reveal(
        key: ObjectKey(data),
        builder: (t) => LineChart(
          duration: Duration.zero,
          LineChartData(
            minY: minY,
            maxY: maxY,
            minX: 0,
            maxX: points.length > 1 ? points.length - 1.0 : null,
            gridData: _grid(c),
            borderData: FlBorderData(show: false),
            titlesData: _titles(
              currency: data.currency,
              locale: locale,
              style: style,
              every: 2,
              bottom: (i) =>
                  i < points.length ? _month(points[i].month, locale) : '',
            ),
            lineTouchData: _lineTouch(data.currency, locale, [
              l.kpiNetWorth,
            ], (x) => x < points.length ? _month(points[x].month, locale) : ''),
            lineBarsData: [
              _line([for (final p in points) p.value], c.primary, t: t),
            ],
          ),
        ),
      ),
    );
  }
}

/// 4. Cash flow per month: positive months up, negative down.
class _CashFlowChart extends StatelessWidget {
  const new({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = ChartColors.of(context);
    final locale = _locale(context);
    final style = Theme.of(context).textTheme.labelSmall;
    final months = data.monthly;
    final (minY, maxY) = _bounds([for (final m in months) m.cashFlow]);
    return _Pane(
      legend: [(c.primary, l.cashIn), (c.secondary, l.cashOut)],
      child: _Reveal(
        key: ObjectKey(data),
        builder: (t) => BarChart(
          duration: Duration.zero,
          BarChartData(
            minY: minY,
            maxY: maxY,
            gridData: _grid(c),
            borderData: FlBorderData(show: false),
            titlesData: _titles(
              currency: data.currency,
              locale: locale,
              style: style,
              every: 2,
              bottom: (i) =>
                  i < months.length ? _month(months[i].month, locale) : '',
            ),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                  '${_month(months[group.x].month, locale)}\n'
                  '${formatMoney(rod.toY, data.currency, locale: locale)}',
                  const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ),
            barGroups: [
              for (final (i, m) in months.indexed)
                BarChartGroupData(
                  x: i,
                  barRods: [
                    _rod(
                      m.cashFlow,
                      m.cashFlow >= 0 ? c.primary : c.secondary,
                      width: 12,
                      t: t,
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 5. Top categories: this period next to the previous one.
class _CategoryCompareChart extends StatelessWidget {
  const new({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = ChartColors.of(context);
    final locale = _locale(context);
    final style = Theme.of(context).textTheme.labelSmall;
    final items = data.categoryCompare;
    if (items.isEmpty) return Center(child: Text(l.chartNoSpending));
    String short(String s) {
      final name = s.isEmpty ? l.noCategory : s;
      return name.length > 9 ? '${name.substring(0, 8)}…' : name;
    }

    final (minY, maxY) = _bounds([
      for (final i in items) ...[i.current, i.previous],
    ]);
    return _Pane(
      legend: [(c.primary, l.periodCurrent), (c.previous, l.periodPrevious)],
      child: _Reveal(
        key: ObjectKey(data),
        builder: (t) => BarChart(
          duration: Duration.zero,
          BarChartData(
            minY: minY,
            maxY: maxY,
            gridData: _grid(c),
            borderData: FlBorderData(show: false),
            titlesData: _titles(
              currency: data.currency,
              locale: locale,
              style: style,
              bottom: (i) => i < items.length ? short(items[i].label) : '',
            ),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipItem: (group, _, rod, rodIndex) => BarTooltipItem(
                  '${items[group.x].label.isEmpty ? l.noCategory : items[group.x].label}\n'
                  '${rodIndex == 0 ? l.periodCurrent : l.periodPrevious}: '
                  '${formatMoney(rod.toY, data.currency, locale: locale)}',
                  const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ),
            barGroups: [
              for (final (i, item) in items.indexed)
                BarChartGroupData(
                  x: i,
                  barsSpace: 2,
                  barRods: [
                    _rod(item.current, c.primary, width: 10, t: t),
                    _rod(item.previous, c.previous, width: 10, t: t),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 6. Spending by month: this year vs last year.
class _YearCompareChart extends StatelessWidget {
  const new({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final c = ChartColors.of(context);
    final locale = _locale(context);
    final style = Theme.of(context).textTheme.labelSmall;
    final year = data.to.year;
    String month(int i) => _month(DateTime(year, i + 1), locale);
    final (minY, maxY) = _bounds([
      for (final y in data.yearly) ...[y.current, y.previous],
    ], fromZero: false);
    return _Pane(
      legend: [(c.primary, '$year'), (c.previous, '${year - 1}')],
      child: _Reveal(
        key: ObjectKey(data),
        builder: (t) => LineChart(
          duration: Duration.zero,
          LineChartData(
            minY: minY,
            maxY: maxY,
            minX: 0,
            maxX: data.yearly.length > 1 ? data.yearly.length - 1.0 : null,
            gridData: _grid(c),
            borderData: FlBorderData(show: false),
            titlesData: _titles(
              currency: data.currency,
              locale: locale,
              style: style,
              every: 2,
              bottom: month,
            ),
            lineTouchData: _lineTouch(data.currency, locale, [
              '$year',
              '${year - 1}',
            ], month),
            lineBarsData: [
              _line([for (final y in data.yearly) y.current], c.primary, t: t),
              _line(
                [for (final y in data.yearly) y.previous],
                c.previous,
                dashed: true,
                t: t,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 7. Cumulative spending day by day vs the previous period.
class _SpendingTrendChart extends StatelessWidget {
  const new({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = ChartColors.of(context);
    final locale = _locale(context);
    final style = Theme.of(context).textTheme.labelSmall;
    final days = data.daily;
    final every = math.max(1, (days.length / 6).ceil());
    String day(int i) =>
        DateFormat.MMMd(locale == 'es' ? 'es_MX' : locale)
            .format(data.from.add(Duration(days: i)));
    final (minY, maxY) = _bounds([
      for (final d in days) ...[d.current, d.previous],
    ], fromZero: false);
    return _Pane(
      legend: [(c.secondary, l.periodCurrent), (c.previous, l.periodPrevious)],
      child: _Reveal(
        key: ObjectKey(data),
        builder: (t) => LineChart(
          duration: Duration.zero,
          LineChartData(
            minY: minY,
            maxY: maxY,
            minX: 0,
            maxX: days.length > 1 ? days.length - 1.0 : null,
            gridData: _grid(c),
            borderData: FlBorderData(show: false),
            titlesData: _titles(
              currency: data.currency,
              locale: locale,
              style: style,
              every: every,
              bottom: day,
            ),
            lineTouchData: _lineTouch(data.currency, locale, [
              l.periodCurrent,
              l.periodPrevious,
            ], day),
            lineBarsData: [
              _line([for (final d in days) d.current], c.secondary, t: t),
              _line(
                [for (final d in days) d.previous],
                c.previous,
                dashed: true,
                t: t,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
