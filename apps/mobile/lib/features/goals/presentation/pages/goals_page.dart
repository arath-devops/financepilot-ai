import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/core/money/money_format.dart';
import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/core/widgets/motion.dart';
import 'package:financepilot/features/goals/domain/goal.dart';
import 'package:financepilot/features/goals/presentation/controllers/goal_providers.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Savings goals with progress and when each will be reached.
class GoalsPage extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final canWrite =
        ref.watch(currentHouseholdProvider).value?.myRole.canWrite ?? false;
    return Scaffold(
      appBar: AppBar(title: Text(l.goalsTitle)),
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              key: const Key('goal-new'),
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => const _GoalForm(),
              ),
              icon: const Icon(Icons.add),
              label: Text(l.goalNew),
            )
          : null,
      body: AsyncBody(
        value: ref.watch(goalsProvider),
        onRetry: () => ref.invalidate(goalsProvider),
        data: (goals) => goals.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(l.goalsEmpty, textAlign: TextAlign.center),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                children: staggerAll([
                  for (final g in goals) _GoalCard(g, canWrite: canWrite),
                ]),
              ),
      ),
    );
  }
}

class _GoalCard extends ConsumerWidget {
  const new(this.goal, {required this.canWrite});

  final Goal goal;
  final bool canWrite;

  Future<void> _contribute(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final household = ref.read(currentHouseholdProvider).value;
    var text = '';
    final amount = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(goal.name),
        content: TextField(
          key: const Key('goal-contribution'),
          autofocus: true,
          onChanged: (v) => text = v,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          decoration: InputDecoration(
            labelText: l.goalContribute,
            helperText: l.goalContributeHint,
            prefixText: '${goal.currency.symbol} ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          FilledButton(
            key: const Key('goal-contribution-save'),
            onPressed: () =>
                Navigator.pop(context, parseAmount(text)?.toDouble()),
            child: Text(l.save),
          ),
        ],
      ),
    );
    if (household == null || amount == null || amount == 0) return;
    try {
      await ref
          .read(goalRepositoryProvider)
          .contribute(household.id, goal.id, amount);
      ref.invalidate(goalsProvider);
    } on GoalFailure {
      if (context.mounted) showSnack(context, l.goalFailed);
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      message: l.goalDeleteConfirm(goal.name),
      confirmLabel: l.delete,
    );
    if (!ok) return;
    try {
      await ref.read(goalRepositoryProvider).delete(goal.id);
      ref.invalidate(goalsProvider);
    } on GoalFailure {
      if (context.mounted) showSnack(context, l.goalFailed);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    String money(double v) => formatMoney(v, goal.currency, locale: locale);
    String date(DateTime d) => DateFormat.yMMM(locale).format(d);
    final hint = goal.completed
        ? l.goalCompleted
        : goal.monthlyNeeded != null
        ? l.goalMonthlyNeeded(
            money(goal.monthlyNeeded!),
            date(goal.targetDate!),
          )
        : goal.estimatedDate != null
        ? l.goalEstimated(date(goal.estimatedDate!))
        : l.goalNoPace;
    return Card(
      key: Key('goal-${goal.id}'),
      child: InkWell(
        onTap: canWrite ? () => _contribute(context, ref) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 4, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      goal.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  Text('${(goal.progress * 100).round()} %'),
                  if (canWrite)
                    IconButton(
                      key: Key('goal-delete-${goal.id}'),
                      tooltip: l.delete,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _delete(context, ref),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: LinearProgressIndicator(value: goal.progress),
              ),
              const SizedBox(height: 8),
              Text(
                l.goalProgress(
                  money(goal.currentAmount),
                  money(goal.targetAmount),
                ),
              ),
              Text(hint, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoalForm extends ConsumerStatefulWidget {
  const new();

  @override
  ConsumerState<_GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends ConsumerState<_GoalForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _target = TextEditingController();
  Currency? _currency;
  DateTime? _date;
  var _private = false;
  var _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    final household = ref.read(currentHouseholdProvider).value;
    if (household == null || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(goalRepositoryProvider)
          .create(
            household.id,
            GoalDraft(
              name: _name.text.trim(),
              targetAmount: parseAmount(_target.text)!.toDouble(),
              currency: _currency ?? household.baseCurrency,
              targetDate: _date,
              isPrivate: _private,
            ),
          );
      ref.invalidate(goalsProvider);
      if (mounted) Navigator.pop(context);
    } on GoalFailure {
      if (mounted) showSnack(context, l.goalFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final currency =
        _currency ??
        ref.watch(currentHouseholdProvider).value?.baseCurrency ??
        Currency.mxn;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l.goalNew, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('goal-name'),
              controller: _name,
              decoration: InputDecoration(
                labelText: l.goalName,
                hintText: l.goalNameHint,
              ),
              validator: (v) => (v ?? '').trim().isEmpty ? l.goalName : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: const Key('goal-target'),
                    controller: _target,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: l.goalTarget,
                      prefixText: '${currency.symbol} ',
                    ),
                    validator: (v) {
                      final n = parseAmount(v ?? '');
                      return n == null || n <= 0 ? l.budgetAmountInvalid : null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                DropdownButton<Currency>(
                  value: currency,
                  items: [
                    for (final c in Currency.values)
                      DropdownMenuItem(value: c, child: Text(c.code)),
                  ],
                  onChanged: (c) => setState(() => _currency = c),
                ),
              ],
            ),
            const SizedBox(height: 12),
            InputDecorator(
              decoration: InputDecoration(labelText: l.goalDate),
              child: InkWell(
                onTap: () async {
                  final now = DateTime.now();
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _date ?? DateTime(now.year + 1, now.month),
                    firstDate: now,
                    lastDate: DateTime(now.year + 50),
                  );
                  if (picked != null) setState(() => _date = picked);
                },
                child: Text(
                  _date == null
                      ? l.goalNoDate
                      : DateFormat.yMMMd(locale).format(_date!),
                ),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.visibilityPrivate),
              value: _private,
              onChanged: (v) => setState(() => _private = v),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                key: const Key('goal-save'),
                onPressed: _saving ? null : _save,
                child: Text(l.save),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
