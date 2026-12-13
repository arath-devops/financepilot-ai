import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/core/money/money_format.dart';
import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/core/widgets/motion.dart';
import 'package:financepilot/features/budgets/domain/budget.dart';
import 'package:financepilot/features/budgets/presentation/controllers/budget_providers.dart';
import 'package:financepilot/features/budgets/presentation/widgets/budget_card.dart';
import 'package:financepilot/features/household/domain/household.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/features/transactions/domain/transaction.dart';
import 'package:financepilot/features/transactions/presentation/controllers/transactions_providers.dart';
import 'package:financepilot/features/transactions/presentation/widgets/transaction_labels.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Every budget of the household with how it's going this period.
class BudgetsPage extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final household = ref.watch(currentHouseholdProvider).value;
    final canWrite = household?.myRole.canWrite ?? false;
    final members = household == null
        ? const <HouseholdMember>[]
        : ref.watch(householdMembersProvider(household.id)).value ??
              const <HouseholdMember>[];
    String? nameOf(String? id) => id == null
        ? null
        : members.where((m) => m.userId == id).firstOrNull?.displayName;

    return Scaffold(
      appBar: AppBar(title: Text(l.budgetsTitle)),
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              key: const Key('budget-new'),
              onPressed: () => showBudgetForm(context),
              icon: const Icon(Icons.add),
              label: Text(l.budgetNew),
            )
          : null,
      body: AsyncBody(
        value: ref.watch(budgetsProvider),
        onRetry: () => ref.invalidate(budgetsProvider),
        data: (budgets) => budgets.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(l.budgetsEmpty, textAlign: TextAlign.center),
                ),
              )
            : RefreshIndicator(
                onRefresh: () => ref.refresh(budgetsProvider.future),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                  children: staggerAll([
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      child: Text(
                        l.budgetAlertsHint,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    for (final b in budgets)
                      BudgetCard(
                        key: Key('budget-${b.categorySlug}'),
                        budget: b,
                        memberName: nameOf(b.memberId),
                        onTap: canWrite
                            ? () => showBudgetForm(context, budget: b)
                            : null,
                      ),
                  ]),
                ),
              ),
      ),
    );
  }
}

/// Opens the create/edit form as a bottom sheet.
Future<void> showBudgetForm(BuildContext context, {Budget? budget}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _BudgetForm(budget: budget),
    );

class _BudgetForm extends ConsumerStatefulWidget {
  const new({this.budget});

  final Budget? budget;

  @override
  ConsumerState<_BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends ConsumerState<_BudgetForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;
  String? _categoryId;
  String? _memberId;
  Currency? _currency;
  late BudgetPeriod _period;
  late bool _rollover;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final b = widget.budget;
    _amount = TextEditingController(
      text: b == null ? '' : b.amount.toStringAsFixed(2),
    );
    _categoryId = b?.categoryId;
    _memberId = b?.memberId;
    _currency = b?.currency;
    _period = b?.period ?? BudgetPeriod.monthly;
    _rollover = b?.rollover ?? false;
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    final household = ref.read(currentHouseholdProvider).value;
    if (household == null || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(budgetRepositoryProvider)
          .save(
            household.id,
            BudgetDraft(
              id: widget.budget?.id,
              categoryId: _categoryId!,
              memberId: _memberId,
              amount: parseAmount(_amount.text)!.toDouble(),
              currency: _currency ?? household.baseCurrency,
              period: _period,
              rollover: _rollover,
            ),
          );
      ref.invalidate(budgetsProvider);
      if (!mounted) return;
      Navigator.pop(context);
      showSnack(context, l.budgetSaved);
    } on BudgetFailure catch (e) {
      if (!mounted) return;
      showSnack(
        context,
        e.duplicate
            ? l.budgetDuplicate
            : e.network
            ? l.authErrorNetwork
            : l.budgetFailed,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final l = AppLocalizations.of(context);
    final b = widget.budget!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l.budgetDeleteConfirm(b.categoryName)),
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
      await ref.read(budgetRepositoryProvider).delete(b.id);
      ref.invalidate(budgetsProvider);
      if (mounted) Navigator.pop(context);
    } on BudgetFailure {
      if (mounted) showSnack(context, l.budgetFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final household = ref.watch(currentHouseholdProvider).value;
    final categories = (ref.watch(categoriesProvider).value ?? const [])
        .where((c) => c.kind == TxDirection.expense)
        .toList();
    final members = household == null
        ? const <HouseholdMember>[]
        : ref.watch(householdMembersProvider(household.id)).value ??
              const <HouseholdMember>[];
    final currency = _currency ?? household?.baseCurrency ?? Currency.mxn;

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
                widget.budget == null ? l.budgetNew : l.budgetEdit,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: const Key('budget-category'),
                initialValue: categories.any((c) => c.id == _categoryId)
                    ? _categoryId
                    : null,
                decoration: InputDecoration(labelText: l.budgetCategory),
                items: [
                  for (final c in categories)
                    DropdownMenuItem(
                      value: c.id,
                      child: Row(
                        children: [
                          Icon(categoryIcon(c.icon), size: 18),
                          const SizedBox(width: 8),
                          Text(c.name),
                        ],
                      ),
                    ),
                ],
                validator: (v) => v == null ? l.budgetCategory : null,
                onChanged: (v) => setState(() => _categoryId = v),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key('budget-amount'),
                      controller: _amount,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: l.budgetAmount,
                        prefixText: '${currency.symbol} ',
                      ),
                      validator: (v) {
                        final n = parseAmount(v ?? '');
                        return n == null || n <= 0
                            ? l.budgetAmountInvalid
                            : null;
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
              const SizedBox(height: 16),
              SegmentedButton<BudgetPeriod>(
                key: const Key('budget-period'),
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: BudgetPeriod.weekly,
                    label: Text(l.budgetWeekly),
                  ),
                  ButtonSegment(
                    value: BudgetPeriod.monthly,
                    label: Text(l.budgetMonthly),
                  ),
                  ButtonSegment(
                    value: BudgetPeriod.yearly,
                    label: Text(l.budgetYearly),
                  ),
                ],
                selected: {_period},
                onSelectionChanged: (s) => setState(() => _period = s.first),
              ),
              if (members.length > 1) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  key: const Key('budget-member'),
                  initialValue: _memberId,
                  decoration: InputDecoration(labelText: l.budgetFor),
                  items: [
                    DropdownMenuItem(child: Text(l.wholeHousehold)),
                    for (final m in members)
                      DropdownMenuItem(
                        value: m.userId,
                        child: Text(m.displayName),
                      ),
                  ],
                  onChanged: (v) => setState(() => _memberId = v),
                ),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.budgetRollover),
                value: _rollover,
                onChanged: (v) => setState(() => _rollover = v),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (widget.budget != null)
                    TextButton.icon(
                      key: const Key('budget-delete'),
                      onPressed: _saving ? null : _delete,
                      icon: const Icon(Icons.delete_outline),
                      label: Text(l.delete),
                    ),
                  const Spacer(),
                  FilledButton(
                    key: const Key('budget-save'),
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
