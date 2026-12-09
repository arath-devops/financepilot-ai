import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/core/money/currency_labels.dart';
import 'package:financepilot/core/money/money_format.dart';
import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/features/accounts/domain/account.dart';
import 'package:financepilot/features/accounts/presentation/controllers/accounts_providers.dart';
import 'package:financepilot/features/accounts/presentation/widgets/account_labels.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Creates an account, or edits one when [accountId] is given.
class AccountFormPage extends ConsumerWidget {
  const new({this.accountId, super.key});

  final String? accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final id = accountId;
    if (id == null) {
      return _AccountForm(
        initial: null,
        defaultCurrency:
            ref.watch(currentHouseholdProvider).value?.baseCurrency ??
            Currency.mxn,
      );
    }
    final overview = ref.watch(accountsOverviewProvider);
    return AsyncBody(
      value: overview,
      onRetry: () => ref.invalidate(accountsOverviewProvider),
      data: (overview) {
        final account = overview?.accounts.where((a) => a.id == id).firstOrNull;
        if (account == null) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(child: Text(l.accountNotFound)),
          );
        }
        return _AccountForm(
          initial: account,
          defaultCurrency: account.currency,
        );
      },
    );
  }
}

class _AccountForm extends ConsumerStatefulWidget {
  const new({required this.initial, required this.defaultCurrency});

  final Account? initial;
  final Currency defaultCurrency;

  @override
  ConsumerState<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<_AccountForm> {
  final _form = GlobalKey<FormState>();
  late final AccountDraft _start =
      widget.initial?.toDraft() ??
      AccountDraft(
        name: '',
        type: AccountType.debit,
        currency: widget.defaultCurrency,
        balance: 0,
      );
  late final _name = TextEditingController(text: _start.name);
  late final _balance = TextEditingController(
    text: widget.initial == null ? '' : _start.balance.toStringAsFixed(2),
  );
  late final _limit = TextEditingController(
    text: _start.creditLimit?.toStringAsFixed(2) ?? '',
  );
  late final _last4 = TextEditingController(text: _start.last4 ?? '');
  late AccountType _type = _start.type;
  late Currency _currency = _start.currency;
  late String? _institutionId = _start.institutionId;
  late AccountVisibility _visibility = _start.visibility;
  bool _busy = false;

  bool get _editing => widget.initial != null;

  @override
  void dispose() {
    _name.dispose();
    _balance.dispose();
    _limit.dispose();
    _last4.dispose();
    super.dispose();
  }

  String? _amountValidator(String? v, {required bool required}) {
    final l = AppLocalizations.of(context);
    if (v == null || v.trim().isEmpty) return required ? l.errorRequired : null;
    return parseAmount(v) == null ? l.errorAmount : null;
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    final l = AppLocalizations.of(context);
    final household = ref.read(currentHouseholdProvider).value;
    if (household == null) return;
    final balance = parseAmount(_balance.text)!.toDouble();
    final draft = AccountDraft(
      name: _name.text,
      type: _type,
      currency: _currency,
      // Debts are stored as what is owed (positive); the view makes them negative.
      balance: _type.isLiability ? balance.abs() : balance,
      institutionId: _institutionId,
      creditLimit: parseAmount(_limit.text)?.toDouble(),
      last4: _last4.text.trim(),
      visibility: _visibility,
    );
    await _act(() {
      final repo = ref.read(accountRepositoryProvider);
      return _editing
          ? repo.update(widget.initial!.id, draft)
          : repo.create(household.id, draft);
    }, l.accountSaved);
  }

  Future<void> _delete() async {
    final l = AppLocalizations.of(context);
    final account = widget.initial!;
    final ok = await confirmDialog(
      context,
      message: l.deleteAccountConfirm(account.name),
      confirmLabel: l.delete,
    );
    if (!ok || !mounted) return;
    await _act(
      () => ref.read(accountRepositoryProvider).delete(account.id),
      l.accountDeleted,
    );
  }

  Future<void> _act(Future<void> Function() action, String success) async {
    final l = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      ref.invalidate(accountsOverviewProvider);
      showSnack(context, success);
      context.pop();
    } on AccountFailure catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, e.network ? l.authErrorNetwork : l.authErrorUnknown);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final institutions = ref.watch(institutionsProvider).value ?? const [];
    final isCard = _type == AccountType.creditCard;
    final showLast4 = _type != AccountType.cash;
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? l.editAccount : l.addAccount),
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
                TextFormField(
                  key: const Key('account-name'),
                  controller: _name,
                  maxLength: 80,
                  decoration: InputDecoration(
                    labelText: l.accountName,
                    hintText: l.accountNameHint,
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? l.errorRequired : null,
                ),
                DropdownButtonFormField<AccountType>(
                  isExpanded: true,
                  initialValue: _type,
                  decoration: InputDecoration(labelText: l.accountType),
                  items: [
                    for (final t in AccountType.values)
                      DropdownMenuItem(
                        value: t,
                        child: Row(
                          children: [
                            Icon(t.icon, size: 20),
                            const SizedBox(width: 8),
                            Text(t.label(l)),
                          ],
                        ),
                      ),
                  ],
                  onChanged: (t) => setState(() => _type = t ?? _type),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: _institutionId,
                  decoration: InputDecoration(labelText: l.institution),
                  items: [
                    DropdownMenuItem(child: Text(l.noInstitution)),
                    for (final i in institutions)
                      DropdownMenuItem(value: i.id, child: Text(i.name)),
                  ],
                  onChanged: (id) => setState(() => _institutionId = id),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<Currency>(
                  isExpanded: true,
                  initialValue: _currency,
                  decoration: InputDecoration(labelText: l.currency),
                  items: [
                    for (final c in Currency.values)
                      DropdownMenuItem(value: c, child: Text(c.label(l))),
                  ],
                  onChanged: (c) => setState(() => _currency = c ?? _currency),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('account-balance'),
                  controller: _balance,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: InputDecoration(
                    labelText: l.currentBalance,
                    prefixText: '${_currency.symbol} ',
                    helperText: _type.isLiability ? l.debtBalanceHelp : null,
                  ),
                  validator: (v) => _amountValidator(v, required: true),
                ),
                if (isCard) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _limit,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: l.creditLimit,
                      prefixText: '${_currency.symbol} ',
                    ),
                    validator: (v) => _amountValidator(v, required: false),
                  ),
                ],
                if (showLast4) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('account-last4'),
                    controller: _last4,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: l.last4,
                      helperText: l.last4Help,
                    ),
                    validator: (v) {
                      final t = v?.trim() ?? '';
                      return t.isEmpty || RegExp(r'^\d{4}$').hasMatch(t)
                          ? null
                          : l.errorLast4;
                    },
                  ),
                ],
                const SizedBox(height: 12),
                Text(l.visibilityLabel),
                const SizedBox(height: 8),
                SegmentedButton<AccountVisibility>(
                  segments: [
                    ButtonSegment(
                      value: AccountVisibility.household,
                      icon: const Icon(Icons.groups_outlined),
                      label: Text(l.visibilityHousehold),
                    ),
                    ButtonSegment(
                      value: AccountVisibility.private,
                      icon: const Icon(Icons.lock_outline),
                      label: Text(l.visibilityPrivate),
                    ),
                  ],
                  selected: {_visibility},
                  onSelectionChanged: (s) =>
                      setState(() => _visibility = s.first),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  key: const Key('account-save'),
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
