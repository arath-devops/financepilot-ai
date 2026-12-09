import 'package:financepilot/core/money/currency.dart';
import 'package:intl/intl.dart';

/// Formats amounts with the user's locale and an explicit symbol per
/// currency, so MXN and USD never look the same (`$` vs `US$`).
String formatMoney(num amount, Currency currency, {String locale = 'es_MX'}) {
  final format = NumberFormat.currency(
    locale: _supported(locale),
    name: currency.code,
    symbol: currency.symbol,
    decimalDigits: 2,
  );
  return format.format(amount);
}

/// Parses user input such as `1,234.50`, `1234,50` or `$ 1 234`.
/// Returns null when the text is not a number.
num? parseAmount(String input) {
  var text = input.replaceAll(RegExp(r'[^0-9,.\-]'), '');
  if (text.isEmpty || text == '-') return null;
  final lastComma = text.lastIndexOf(',');
  final lastDot = text.lastIndexOf('.');
  if (lastComma > lastDot) {
    // Comma is the decimal separator when it is followed by 1-2 digits.
    final decimals = text.length - lastComma - 1;
    text = decimals <= 2
        ? text.replaceAll('.', '').replaceAll(',', '.')
        : text.replaceAll(',', '');
  } else {
    text = text.replaceAll(',', '');
  }
  return num.tryParse(text);
}

/// The app ships language-only locales; money follows the main market of each.
const _regionFor = {'es': 'es_MX', 'en': 'en_US', 'pt': 'pt_BR'};

String _supported(String locale) {
  final raw = locale.replaceAll('-', '_');
  final normalized = _regionFor[raw] ?? raw;
  return NumberFormat.localeExists(normalized)
      ? normalized
      : (NumberFormat.localeExists(normalized.split('_').first)
            ? normalized.split('_').first
            : 'es_MX');
}
