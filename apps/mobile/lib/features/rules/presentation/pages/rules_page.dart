import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/features/rules/domain/rule.dart';
import 'package:financepilot/features/rules/presentation/controllers/rule_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

String metricLabel(AppLocalizations l, String metric) => switch (metric) {
  'budget_usage' => l.ruleMetricBudgetUsage,
  'category_spend_change' => l.ruleMetricCategorySpendChange,
  'goal_progress' => l.ruleMetricGoalProgress,
  'account_balance' => l.ruleMetricAccountBalance,
  _ => l.ruleMetricSavingsRate,
};

String actionLabel(AppLocalizations l, String action) => switch (action) {
  'alert' => l.ruleActionAlert,
  'recommendation' => l.ruleActionRecommendation,
  _ => l.ruleActionInsight,
};

/// Ratio metrics are shown and typed as percentages (0.3 ↔ 30).
String _thresholdText(String metric, double? t) {
  if (t == null) return '';
  final n = metricIsRatio(metric) ? t * 100 : t;
  return n == n.roundToDouble() ? n.toStringAsFixed(0) : '$n';
}

/// "Budget usage >= 80 % → Alert".
String _summary(AppLocalizations l, FinancialRule r) {
  final limit = r.threshold == null
      ? l.ruleAuto
      : '${_thresholdText(r.metric, r.threshold)}'
            '${metricIsRatio(r.metric) ? ' %' : ''}';
  return '${metricLabel(l, r.metric)} ${r.operator} $limit → '
      '${actionLabel(l, r.action)}';
}

/// The household's rules (toggle, create, edit) and what they produced.
class RulesPage extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<RulesPage> createState() => _RulesPageState();
}

class _RulesPageState extends ConsumerState<RulesPage> {
  Future<void> _toggle(FinancialRule rule, bool enabled) async {
    try {
      await ref
          .read(ruleRepositoryProvider)
          .setEnabled(rule.id!, enabled: enabled);
    } on RuleFailure {
      if (mounted) showSnack(context, AppLocalizations.of(context).ruleFailed);
    }
    ref.invalidate(rulesProvider);
  }

  Future<void> _markAllRead() async {
    final household = ref.read(currentHouseholdProvider).value;
    if (household == null) return;
    try {
      await ref.read(ruleRepositoryProvider).markInsightsRead(household.id);
    } on RuleFailure {
      return;
    }
    ref.invalidate(insightsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final canWrite =
        ref.watch(currentHouseholdProvider).value?.myRole.canWrite ?? false;
    final unread = (ref.watch(insightsProvider).value ?? const <Insight>[]).any(
      (i) => i.unread,
    );
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.rulesTitle),
          actions: [
            if (unread)
              IconButton(
                key: const Key('insights-read-all'),
                tooltip: l.alertsMarkAllRead,
                onPressed: _markAllRead,
                icon: const Icon(Icons.done_all),
              ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(key: const Key('rules-tab'), text: l.rulesTab),
              Tab(key: const Key('insights-tab'), text: l.insightsTab),
            ],
          ),
        ),
        floatingActionButton: canWrite
            ? FloatingActionButton.extended(
                key: const Key('rule-new'),
                onPressed: () => showRuleForm(context),
                icon: const Icon(Icons.add),
                label: Text(l.ruleNew),
              )
            : null,
        body: TabBarView(
          children: [
            AsyncBody(
              value: ref.watch(rulesProvider),
              onRetry: () => ref.invalidate(rulesProvider),
              data: (rules) => rules.isEmpty
                  ? _Empty(l.rulesEmpty)
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 96),
                      children: [
                        for (final r in rules)
                          SwitchListTile(
                            key: Key('rule-${r.id}'),
                            title: Text(r.name),
                            subtitle: Text(_summary(l, r)),
                            value: r.enabled,
                            onChanged: canWrite ? (v) => _toggle(r, v) : null,
                            secondary: canWrite
                                ? IconButton(
                                    key: Key('rule-edit-${r.id}'),
                                    tooltip: l.ruleEdit,
                                    icon: const Icon(Icons.edit_outlined),
                                    onPressed: () =>
                                        showRuleForm(context, rule: r),
                                  )
                                : null,
                          ),
                      ],
                    ),
            ),
            AsyncBody(
              value: ref.watch(insightsProvider),
              onRetry: () => ref.invalidate(insightsProvider),
              data: (items) => items.isEmpty
                  ? _Empty(l.insightsEmpty)
                  : RefreshIndicator(
                      onRefresh: () => ref.refresh(insightsProvider.future),
                      child: ListView.separated(
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, i) => _InsightTile(items[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}

class _InsightTile extends StatelessWidget {
  const new(this.insight);

  final Insight insight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    return ListTile(
      key: Key('insight-${insight.id}'),
      leading: Icon(
        insight.kind == 'recommendation'
            ? Icons.lightbulb_outline
            : Icons.insights_outlined,
        color: theme.colorScheme.primary,
      ),
      title: Text(
        insight.title,
        style: insight.unread
            ? const TextStyle(fontWeight: FontWeight.w600)
            : null,
      ),
      subtitle: Text(
        '${insight.body}\n'
        '${DateFormat.MMMd(locale).add_Hm().format(insight.createdAt)}',
      ),
      isThreeLine: true,
    );
  }
}

/// Opens the create/edit form as a bottom sheet.
Future<void> showRuleForm(BuildContext context, {FinancialRule? rule}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RuleForm(rule: rule),
    );

class _RuleForm extends ConsumerStatefulWidget {
  const new({this.rule});

  final FinancialRule? rule;

  @override
  ConsumerState<_RuleForm> createState() => _RuleFormState();
}

class _RuleFormState extends ConsumerState<_RuleForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _threshold;
  late String _metric;
  late String _operator;
  late String _action;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final r = widget.rule;
    _name = TextEditingController(text: r?.name ?? '');
    _metric = r?.metric ?? ruleMetrics.first;
    _operator = r?.operator ?? '>=';
    _action = r?.action ?? 'alert';
    _threshold = TextEditingController(
      text: _thresholdText(_metric, r?.threshold),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _threshold.dispose();
    super.dispose();
  }

  double? get _parsedThreshold {
    final n = double.tryParse(_threshold.text.trim().replaceAll(',', '.'));
    if (n == null) return null;
    return metricIsRatio(_metric) ? n / 100 : n;
  }

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    final household = ref.read(currentHouseholdProvider).value;
    if (household == null || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(ruleRepositoryProvider)
          .save(
            household.id,
            FinancialRule(
              id: widget.rule?.id,
              name: _name.text.trim(),
              metric: _metric,
              operator: _operator,
              threshold: _parsedThreshold,
              action: _action,
              enabled: widget.rule?.enabled ?? true,
            ),
          );
      ref
        ..invalidate(rulesProvider)
        ..invalidate(insightsProvider);
      if (!mounted) return;
      Navigator.pop(context);
      showSnack(context, l.ruleSaved);
    } on RuleFailure catch (e) {
      if (mounted) {
        showSnack(context, e.network ? l.authErrorNetwork : l.ruleFailed);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final l = AppLocalizations.of(context);
    final r = widget.rule!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l.ruleDeleteConfirm(r.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.delete),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(ruleRepositoryProvider).delete(r.id!);
      ref.invalidate(rulesProvider);
      if (mounted) Navigator.pop(context);
    } on RuleFailure {
      if (mounted) showSnack(context, l.ruleFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final editing = widget.rule != null;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                editing ? l.ruleEdit : l.ruleNew,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('rule-name'),
                controller: _name,
                maxLength: 80,
                decoration: InputDecoration(labelText: l.ruleName),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? l.ruleNameRequired : null,
              ),
              DropdownButtonFormField<String>(
                key: const Key('rule-metric'),
                isExpanded: true,
                initialValue: _metric,
                decoration: InputDecoration(labelText: l.ruleMetric),
                items: [
                  for (final m in ruleMetrics)
                    DropdownMenuItem(value: m, child: Text(metricLabel(l, m))),
                ],
                // The metric of a saved rule is fixed: its params depend on it.
                onChanged: editing ? null : (v) => setState(() => _metric = v!),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  DropdownButton<String>(
                    key: const Key('rule-operator'),
                    value: _operator,
                    items: [
                      for (final o in ruleOperators)
                        DropdownMenuItem(value: o, child: Text(o)),
                    ],
                    onChanged: (v) => setState(() => _operator = v!),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      key: const Key('rule-threshold'),
                      controller: _threshold,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: InputDecoration(
                        labelText: l.ruleThreshold,
                        helperText: l.ruleThresholdHint,
                        helperMaxLines: 2,
                        suffixText: metricIsRatio(_metric) ? '%' : null,
                      ),
                      validator: (v) =>
                          (v ?? '').trim().isNotEmpty &&
                              _parsedThreshold == null
                          ? l.ruleThresholdInvalid
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const Key('rule-action'),
                initialValue: _action,
                decoration: InputDecoration(labelText: l.ruleAction),
                items: [
                  for (final a in ruleActions)
                    DropdownMenuItem(value: a, child: Text(actionLabel(l, a))),
                ],
                onChanged: (v) => setState(() => _action = v!),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (editing)
                    TextButton.icon(
                      key: const Key('rule-delete'),
                      onPressed: _saving ? null : _delete,
                      icon: const Icon(Icons.delete_outline),
                      label: Text(l.delete),
                    ),
                  const Spacer(),
                  FilledButton(
                    key: const Key('rule-save'),
                    onPressed: _saving ? null : _save,
                    child: Text(l.save),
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
