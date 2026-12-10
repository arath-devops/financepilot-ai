import 'package:financepilot/core/money/money_format.dart';
import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/features/accounts/domain/account.dart';
import 'package:financepilot/features/accounts/presentation/controllers/accounts_providers.dart';
import 'package:financepilot/features/alerts/presentation/controllers/alert_providers.dart';
import 'package:financepilot/features/budgets/presentation/controllers/budget_providers.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/features/transactions/domain/transaction.dart';
import 'package:financepilot/features/transactions/presentation/controllers/transactions_providers.dart';
import 'package:financepilot/features/transactions/presentation/widgets/transaction_labels.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Loads the movement being edited (if any) and shows the form.
class TransactionFormPage extends ConsumerWidget {
  const new({this.transactionId, super.key});

  final String? transactionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final accounts = ref.watch(accountsOverviewProvider);
    final id = transactionId;
    final existing = id == null
        ? const AsyncData<Transaction?>(null)
        : ref.watch(transactionByIdProvider(id));
    return AsyncBody(
      value: accounts,
      onRetry: () => ref.invalidate(accountsOverviewProvider),
      data: (overview) => AsyncBody(
        value: existing,
        onRetry: () => ref.invalidate(transactionByIdProvider),
        data: (tx) {
          final list = overview?.accounts ?? const <Account>[];
          if (id != null && tx == null) {
            return Scaffold(
              appBar: AppBar(),
              body: Center(child: Text(l.transactionNotFound)),
            );
          }
          if (list.isEmpty) {
            return Scaffold(
              appBar: AppBar(),
              body: Center(child: Text(l.needAccountFirst)),
            );
          }
          return _TransactionForm(accounts: list, initial: tx);
        },
      ),
    );
  }
}

class _TransactionForm extends ConsumerStatefulWidget {
  const new({required this.accounts, required this.initial});

  final List<Account> accounts;
  final Transaction? initial;

  @override
  ConsumerState<_TransactionForm> createState() => _TransactionFormState();
}

class _TransactionFormState extends ConsumerState<_TransactionForm> {
  final _form = GlobalKey<FormState>();
  late TxDirection _direction =
      widget.initial?.direction ?? TxDirection.expense;
  late String _accountId =
      widget.initial?.accountId ??
      ref.read(transactionFilterStateProvider).accountId ??
      widget.accounts.first.id;
  late String? _toAccountId = widget.accounts
      .where((a) => a.id != _accountId)
      .firstOrNull
      ?.id;
  late String? _categoryId = widget.initial?.categoryId;
  late DateTime _date = widget.initial?.postedAt ?? DateTime.now();
  late final _amount = TextEditingController(
    text: widget.initial?.amount.toStringAsFixed(2) ?? '',
  );
  final _toAmount = TextEditingController();
  late final _description = TextEditingController(
    text: widget.initial?.description ?? '',
  );
  late final _notes = TextEditingController(text: widget.initial?.notes ?? '');
  bool _busy = false;

  bool get _editing => widget.initial != null;
  bool get _readOnly => widget.initial?.isTransfer ?? false;

  Account _account(String? id) => widget.accounts.firstWhere(
    (a) => a.id == id,
    orElse: () => widget.accounts.first,
  );

  @override
  void dispose() {
    _amount.dispose();
    _toAmount.dispose();
    _description.dispose();
    _notes.dispose();
    super.dispose();
  }

  String? _validateAmount(String? v, {bool required = true}) {
    final l = AppLocalizations.of(context);
    if (v == null || v.trim().isEmpty) return required ? l.errorRequired : null;
    final n = parseAmount(v);
    if (n == null) return l.errorAmount;
    return n <= 0 ? l.errorAmountPositive : null;
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    final l = AppLocalizations.of(context);
    final household = ref.read(currentHouseholdProvider).value;
    if (household == null) return;
    final repo = ref.read(transactionRepositoryProvider);
    final amount = parseAmount(_amount.text)!.toDouble();
    await _act(() {
      if (_direction == TxDirection.transfer) {
        return repo.transfer(
          TransferDraft(
            fromAccountId: _accountId,
            toAccountId: _toAccountId!,
            amount: amount,
            toAmount: parseAmount(_toAmount.text)?.toDouble(),
            postedAt: _date,
            description: _description.text.trim().isEmpty
                ? l.directionTransfer
                : _description.text,
          ),
        );
      }
      final draft = TransactionDraft(
        accountId: _accountId,
        direction: _direction,
        amount: amount,
        postedAt: _date,
        description: _description.text,
        categoryId: _categoryId,
        notes: _notes.text,
        categoryEdited: !_editing || _categoryId != widget.initial!.categoryId,
      );
      return _editing
          ? repo.update(widget.initial!.id, draft)
          : repo.create(household.id, draft);
    }, l.transactionSaved);
  }

  Future<void> _delete() async {
    final l = AppLocalizations.of(context);
    final tx = widget.initial!;
    final ok = await confirmDialog(
      context,
      message: tx.isTransfer
          ? l.deleteTransferConfirm
          : l.deleteTransactionConfirm,
      confirmLabel: l.delete,
    );
    if (!ok || !mounted) return;
    await _act(
      () => ref.read(transactionRepositoryProvider).delete(tx.id),
      l.transactionDeleted,
    );
  }

  Future<void> _act(Future<void> Function() action, String success) async {
    final l = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      // Balances change with every movement.
      ref
        ..invalidate(transactionListProvider)
        ..invalidate(accountsOverviewProvider)
        // A new expense can move a budget and leave an alert.
        ..invalidate(budgetsProvider)
        ..invalidate(alertsProvider);
      showSnack(context, success);
      context.pop();
    } on TransactionFailure catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, e.network ? l.authErrorNetwork : l.authErrorUnknown);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final categories = (ref.watch(categoriesProvider).value ?? const [])
        .where((c) => c.kind == _direction)
        .toList();
    final from = _account(_accountId);
    final to = _toAccountId == null ? null : _account(_toAccountId);
    final isTransfer = _direction == TxDirection.transfer;
    final crossCurrency =
        isTransfer && to != null && to.currency != from.currency;
    final enabled = !_busy && !_readOnly;

    DropdownButtonFormField<String> accountField({
      required String label,
      required String? value,
      required ValueChanged<String?> onChanged,
      Key? key,
    }) => DropdownButtonFormField<String>(
      key: key,
      isExpanded: true,
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final a in widget.accounts)
          DropdownMenuItem(
            value: a.id,
            child: Text('${a.name} (${a.currency.code})'),
          ),
      ],
      onChanged: enabled ? onChanged : null,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? l.editTransaction : l.addTransaction),
        actions: [
          if (_editing)
            IconButton(
              tooltip: l.delete,
              icon: const Icon(Icons.delete_outline),
              onPressed: _busy ? null : _delete,
            ),
        ],
      ),
      body: Form(
        key: _form,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_readOnly) ...[
                  Text(l.transferReadOnly),
                  const SizedBox(height: 16),
                ],
                SegmentedButton<TxDirection>(
                  segments: [
                    for (final d in TxDirection.values)
                      ButtonSegment(value: d, label: Text(d.label(l))),
                  ],
                  selected: {_direction},
                  onSelectionChanged: enabled && !_editing
                      ? (s) => setState(() {
                          _direction = s.first;
                          _categoryId = null;
                        })
                      : null,
                ),
                const SizedBox(height: 16),
                accountField(
                  key: const Key('tx-account'),
                  label: isTransfer ? l.fromAccount : l.filterAccount,
                  value: _accountId,
                  onChanged: (id) =>
                      setState(() => _accountId = id ?? _accountId),
                ),
                if (isTransfer) ...[
                  const SizedBox(height: 12),
                  if (widget.accounts.length < 2)
                    Text(l.needTwoAccounts)
                  else
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _toAccountId,
                      decoration: InputDecoration(labelText: l.toAccount),
                      items: [
                        for (final a in widget.accounts)
                          DropdownMenuItem(
                            value: a.id,
                            child: Text('${a.name} (${a.currency.code})'),
                          ),
                      ],
                      validator: (id) => id == null
                          ? l.errorRequired
                          : (id == _accountId ? l.errorSameAccount : null),
                      onChanged: enabled
                          ? (id) => setState(() => _toAccountId = id)
                          : null,
                    ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('tx-amount'),
                  controller: _amount,
                  enabled: enabled,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: l.amount,
                    prefixText: '${from.currency.symbol} ',
                  ),
                  validator: _validateAmount,
                ),
                if (crossCurrency) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _toAmount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: l.amountReceived(to.currency.code),
                      helperText: l.amountReceivedHelp,
                      helperMaxLines: 2,
                      prefixText: '${to.currency.symbol} ',
                    ),
                    validator: (v) => _validateAmount(v, required: false),
                  ),
                ],
                const SizedBox(height: 12),
                InputDecorator(
                  decoration: InputDecoration(labelText: l.date),
                  child: InkWell(
                    onTap: enabled
                        ? () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _date,
                              firstDate: DateTime(DateTime.now().year - 10),
                              lastDate: DateTime.now().add(
                                const Duration(days: 365),
                              ),
                            );
                            if (picked != null) setState(() => _date = picked);
                          }
                        : null,
                    child: Text(DateFormat.yMMMd(locale).format(_date)),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('tx-description'),
                  controller: _description,
                  enabled: enabled,
                  maxLength: 500,
                  decoration: InputDecoration(
                    labelText: l.description,
                    hintText: l.descriptionHint,
                  ),
                  validator: (v) =>
                      !isTransfer && (v == null || v.trim().isEmpty)
                      ? l.errorRequired
                      : null,
                ),
                if (!isTransfer) ...[
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: categories.any((c) => c.id == _categoryId)
                        ? _categoryId
                        : null,
                    decoration: InputDecoration(
                      labelText: l.filterCategory,
                      helperText: _editing ? l.categoryLearnHint : null,
                      helperMaxLines: 2,
                    ),
                    items: [
                      DropdownMenuItem(child: Text(l.noCategory)),
                      for (final c in categories)
                        DropdownMenuItem(
                          value: c.id,
                          child: Row(
                            children: [
                              Icon(categoryIcon(c.icon), size: 20),
                              const SizedBox(width: 8),
                              Text(c.name),
                            ],
                          ),
                        ),
                    ],
                    onChanged: enabled
                        ? (id) => setState(() => _categoryId = id)
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _notes,
                    enabled: enabled,
                    maxLength: 1000,
                    maxLines: 3,
                    minLines: 1,
                    decoration: InputDecoration(labelText: l.notes),
                  ),
                ],
                const SizedBox(height: 24),
                if (!_readOnly)
                  FilledButton(
                    key: const Key('tx-save'),
                    onPressed: _busy ? null : _save,
                    child: Text(l.save),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
