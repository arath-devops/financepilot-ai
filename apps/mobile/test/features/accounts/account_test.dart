import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/features/accounts/domain/account.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_account_repository.dart';

void main() {
  test('net worth adds assets and subtracts debts in base currency', () {
    final overview = AccountsOverview(
      baseCurrency: Currency.mxn,
      accounts: [
        FakeAccountRepository.build(
          id: 'a',
          name: 'Nómina',
          type: AccountType.debit,
          balance: 10000,
        ),
        FakeAccountRepository.build(
          id: 'b',
          name: 'USD',
          type: AccountType.savings,
          balance: 100,
          currency: Currency.usd,
        ),
        FakeAccountRepository.build(
          id: 'c',
          name: 'TDC',
          type: AccountType.creditCard,
          balance: 3000,
        ),
      ],
    );
    expect(overview.assets, 12000);
    expect(overview.liabilities, 3000);
    expect(overview.netWorth, 9000);
  });

  test('draft row maps enums and drops fields that do not apply', () {
    const draft = AccountDraft(
      name: '  Débito  ',
      type: AccountType.debit,
      currency: Currency.usd,
      balance: 50,
      creditLimit: 1000,
      last4: '',
      visibility: AccountVisibility.private,
    );
    expect(draft.toRow(), {
      'name': 'Débito',
      'type': 'debit',
      'currency': 'USD',
      'current_balance': 50.0,
      'institution_id': null,
      'credit_limit': null,
      'last4': null,
      'visibility': 'private',
    });
    expect(AccountType.parse('credit_card'), AccountType.creditCard);
    expect(AccountType.creditCard.dbValue, 'credit_card');
  });

  test('fromRow reads the balances view', () {
    final a = Account.fromRow({
      'id': 'x',
      'owner_id': 'u1',
      'name': 'Nu',
      'type': 'credit_card',
      'currency': 'MXN',
      'current_balance': 1500,
      'base_currency': 'USD',
      'balance_base': 75,
      'net_worth_base': -75,
      'institution_id': 'nu',
      'credit_limit': 20000,
      'last4': '1234',
      'visibility': 'household',
      'is_active': true,
    });
    expect(a.type, AccountType.creditCard);
    expect(a.baseCurrency, Currency.usd);
    expect(a.netWorthBase, -75);
    expect(a.creditLimit, 20000);
  });
}
