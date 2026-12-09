import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/l10n/app_localizations.dart';

extension CurrencyLabel on Currency {
  String label(AppLocalizations l) => switch (this) {
    Currency.mxn => l.currencyMXN,
    Currency.usd => l.currencyUSD,
    Currency.eur => l.currencyEUR,
  };
}
