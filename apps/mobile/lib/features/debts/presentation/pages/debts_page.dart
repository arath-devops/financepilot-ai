import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/core/money/money_format.dart';
import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/core/widgets/motion.dart';
import 'package:financepilot/features/debts/domain/debt.dart';
import 'package:financepilot/features/debts/presentation/controllers/debt_providers.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Debts with a payoff plan: which one to pay first and when you're free.
class DebtsPage extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<DebtsPage> createState() => _DebtsPageState();
}

class _DebtsPageState extends ConsumerState<DebtsPage> {
  DebtStrategy _strategy = DebtStrategy.avalanche;
  double _extra = 0;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final canWrite =
        ref.watch(currentHouseholdProvider).value?.myRole.canWrite ?? false;
    final plan = ref.watch(debtPlanProvider(_strategy, _extra)).value;
    final byId = {
      for (final i in plan?.items ?? const <DebtPlanItem>[]) i.id: i,
    };

    return Scaffold(
      appBar: AppBar(title: Text(l.debtsTitle)),
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              key: const Key('debt-new'),
              onPressed: () => _showDebtForm(context),
              icon: const Icon(Icons.add),
              label: Text(l.debtNew),
            )
          : null,
      body: AsyncBody(
        value: ref.watch(debtsProvider),
        onRetry: () => ref.invalidate(debtsProvider),
        data: (debts) {
          if (debts.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(l.debtsEmpty, textAlign: TextAlign.center),
              ),
            );
          }
          // Plan order first; paid-off debts last.
          final sorted = [...debts]
            ..sort(
              (a, b) => (byId[a.id]?.priority ?? 999).compareTo(
                byId[b.id]?.priority ?? 999,
              ),
            );
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
            children: staggerAll([
              SegmentedButton<DebtStrategy>(
                key: const Key('debt-strategy'),
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: DebtStrategy.avalanche,
                    label: Text(l.debtAvalanche),
                  ),
                  ButtonSegment(
                    value: DebtStrategy.snowball,
                    label: Text(l.debtSnowball),
                  ),
                ],
                selected: {_strategy},
                onSelectionChanged: (s) => setState(() => _strategy = s.first),
              ),
              const SizedBox(height: 4),
              Text(
                _strategy == DebtStrategy.avalanche
                    ? l.debtAvalancheHint
                    : l.debtSnowballHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('debt-extra'),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: l.debtExtra,
                  prefixText: '${plan?.currency.symbol ?? r'$'} ',
                ),
                onSubmitted: (v) => setState(
                  () => _extra = (parseAmount(v) ?? 0).toDouble().clamp(
                    0,
                    double.infinity,
                  ),
                ),
              ),
              if (plan != null && plan.items.isNotEmpty)
                ListTile(
                  key: const Key('debt-plan-summary'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    plan.months == null
                        ? l.debtPlanNever
                        : l.debtPlanFree(
                            plan.months!,
                            DateFormat.yMMM(locale).format(
                              plan.items
                                  .map((i) => i.payoffDate!)
                                  .reduce((a, b) => a.isAfter(b) ? a : b),
                            ),
                          ),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  subtitle: Text(
                    l.debtPlanInterest(
                      formatMoney(
                        plan.totalInterest,
                        plan.currency,
                        locale: locale,
                      ),
                    ),
                  ),
                ),
              const Divider(),
              for (final d in sorted)
                _DebtTile(
                  debt: d,
                  item: byId[d.id],
                  planCurrency: plan?.currency,
                  onTap: canWrite
                      ? () => _showDebtForm(context, debt: d)
                      : null,
                ),
            ]),
          );
        },
      ),
    );
  }
}

class _DebtTile extends StatelessWidget {
  const new({
    required this.debt,
    required this.item,
    required this.planCurrency,
    this.onTap,
  });

  final Debt debt;
  final DebtPlanItem? item;
  final Currency? planCurrency;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final i = item;
    final payoff = i?.payoffDate;
    return ListTile(
      key: Key('debt-${debt.id}'),
      onTap: onTap,
      leading: CircleAvatar(
        child: i == null ? const Icon(Icons.check) : Text('${i.priority}'),
      ),
      title: Text(debt.name),
      subtitle: Text(
        [
          '${formatMoney(debt.balance, debt.currency, locale: locale)} · ${(debt.annualRate * 100).toStringAsFixed(1)} %',
          if (i == null)
            l.debtPaidOff
          else ...[
            l.debtPayThisMonth(
              formatMoney(i.recommendedPayment, planCurrency!, locale: locale),
            ),
            if (payoff == null)
              l.debtNeverEnds
            else
              l.debtPayoff(DateFormat.yMMM(locale).format(payoff)),
          ],
        ].join('\n'),
      ),
      isThreeLine: true,
    );
  }
}

Future<void> _showDebtForm(BuildContext context, {Debt? debt}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _DebtForm(debt: debt),
    );

class _DebtForm extends ConsumerStatefulWidget {
  const new({this.debt});

  final Debt? debt;

  @override
  ConsumerState<_DebtForm> createState() => _DebtFormState();
}

class _DebtFormState extends ConsumerState<_DebtForm> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.debt?.name);
  late final _balance = TextEditingController(
    text: widget.debt?.balance.toStringAsFixed(2),
  );
  late final _rate = TextEditingController(
    text: widget.debt == null
        ? ''
        : (widget.debt!.annualRate * 100).toStringAsFixed(2),
  );
  late final _minimum = TextEditingController(
    text: widget.debt?.minimumPayment.toStringAsFixed(2),
  );
  late final _dueDay = TextEditingController(
    text: widget.debt?.dueDay?.toString(),
  );
  late DebtType _type = widget.debt?.type ?? DebtType.creditCard;
  late Currency? _currency = widget.debt?.currency;
  late bool _private = widget.debt?.isPrivate ?? false;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _balance, _rate, _minimum, _dueDay]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    final l = AppLocalizations.of(context);
    setState(() => _saving = true);
    try {
      await action();
      ref.invalidate(debtsProvider);
      if (mounted) Navigator.pop(context);
    } on DebtFailure {
      if (mounted) showSnack(context, l.debtFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _save() async {
    final household = ref.read(currentHouseholdProvider).value;
    if (household == null || !_formKey.currentState!.validate()) return;
    await _run(
      () => ref
          .read(debtRepositoryProvider)
          .save(
            household.id,
            Debt(
              id: widget.debt?.id,
              name: _name.text.trim(),
              type: _type,
              currency: _currency ?? household.baseCurrency,
              balance: parseAmount(_balance.text)!.toDouble(),
              annualRate: (parseAmount(_rate.text) ?? 0) / 100,
              minimumPayment: (parseAmount(_minimum.text) ?? 0).toDouble(),
              dueDay: int.tryParse(_dueDay.text),
              isPrivate: _private,
            ),
          ),
    );
  }

  Future<void> _delete() async {
    final l = AppLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      message: l.debtDeleteConfirm(widget.debt!.name),
      confirmLabel: l.delete,
    );
    if (ok && mounted) {
      await _run(
        () => ref.read(debtRepositoryProvider).delete(widget.debt!.id!),
      );
    }
  }

  String? _number(String? v, {double min = 0, double max = double.infinity}) {
    final n = parseAmount(v ?? '');
    return n == null || n < min || n > max
        ? AppLocalizations.of(context).debtNumberInvalid
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final currency =
        _currency ??
        ref.watch(currentHouseholdProvider).value?.baseCurrency ??
        Currency.mxn;
    String typeLabel(DebtType t) => switch (t) {
      DebtType.creditCard => l.debtTypeCreditCard,
      DebtType.personalLoan => l.debtTypePersonalLoan,
      DebtType.mortgage => l.debtTypeMortgage,
      DebtType.autoLoan => l.debtTypeAutoLoan,
      DebtType.studentLoan => l.debtTypeStudentLoan,
      DebtType.other => l.debtTypeOther,
    };
    const numeric = TextInputType.numberWithOptions(decimal: true);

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
                widget.debt == null ? l.debtNew : l.debtEdit,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('debt-name'),
                controller: _name,
                decoration: InputDecoration(labelText: l.debtName),
                validator: (v) => (v ?? '').trim().isEmpty ? l.debtName : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<DebtType>(
                initialValue: _type,
                decoration: InputDecoration(labelText: l.debtType),
                items: [
                  for (final t in DebtType.values)
                    DropdownMenuItem(value: t, child: Text(typeLabel(t))),
                ],
                onChanged: (t) => setState(() => _type = t!),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key('debt-balance'),
                      controller: _balance,
                      keyboardType: numeric,
                      decoration: InputDecoration(
                        labelText: l.debtBalance,
                        prefixText: '${currency.symbol} ',
                      ),
                      validator: _number,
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
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key('debt-rate'),
                      controller: _rate,
                      keyboardType: numeric,
                      decoration: InputDecoration(
                        labelText: l.debtRate,
                        suffixText: '%',
                      ),
                      validator: (v) => _number(v, max: 500),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      key: const Key('debt-minimum'),
                      controller: _minimum,
                      keyboardType: numeric,
                      decoration: InputDecoration(
                        labelText: l.debtMinimum,
                        prefixText: '${currency.symbol} ',
                      ),
                      validator: _number,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('debt-due-day'),
                controller: _dueDay,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: l.debtDueDay),
                validator: (v) =>
                    (v ?? '').isEmpty ? null : _number(v, min: 1, max: 31),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.visibilityPrivate),
                value: _private,
                onChanged: (v) => setState(() => _private = v),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (widget.debt != null)
                    TextButton.icon(
                      key: const Key('debt-delete'),
                      onPressed: _saving ? null : _delete,
                      icon: const Icon(Icons.delete_outline),
                      label: Text(l.delete),
                    ),
                  const Spacer(),
                  FilledButton(
                    key: const Key('debt-save'),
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
