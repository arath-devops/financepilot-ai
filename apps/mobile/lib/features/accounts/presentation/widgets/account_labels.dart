import 'package:financepilot/features/accounts/domain/account.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

extension AccountTypeLabel on AccountType {
  String label(AppLocalizations l) => switch (this) {
    AccountType.debit => l.typeDebit,
    AccountType.savings => l.typeSavings,
    AccountType.creditCard => l.typeCreditCard,
    AccountType.loan => l.typeLoan,
    AccountType.investment => l.typeInvestment,
    AccountType.cash => l.typeCash,
    AccountType.wallet => l.typeWallet,
  };

  IconData get icon => switch (this) {
    AccountType.debit => Icons.account_balance_outlined,
    AccountType.savings => Icons.savings_outlined,
    AccountType.creditCard => Icons.credit_card,
    AccountType.loan => Icons.request_quote_outlined,
    AccountType.investment => Icons.trending_up,
    AccountType.cash => Icons.payments_outlined,
    AccountType.wallet => Icons.account_balance_wallet_outlined,
  };
}
