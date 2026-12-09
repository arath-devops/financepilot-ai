import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/core/money/money_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formats each currency with its own symbol', () {
    expect(formatMoney(1234.5, Currency.mxn), r'$1,234.50');
    expect(formatMoney(1234.5, Currency.usd), r'US$1,234.50');
    expect(formatMoney(-20, Currency.eur), '-€20.00');
  });

  test('uses the locale separators', () {
    expect(
      formatMoney(1234.5, Currency.mxn, locale: 'pt-BR'),
      contains('1.234,50'),
    );
    expect(formatMoney(1234.5, Currency.mxn, locale: 'xx'), r'$1,234.50');
  });

  test('parses common amount formats', () {
    expect(parseAmount('1,234.50'), 1234.5);
    expect(parseAmount(r'$ 1234'), 1234);
    expect(parseAmount('1234,5'), 1234.5);
    expect(parseAmount('1.234,50'), 1234.5);
    expect(parseAmount('-300'), -300);
    expect(parseAmount('abc'), isNull);
    expect(parseAmount(''), isNull);
  });

  test('Currency.parse rejects unknown codes', () {
    expect(Currency.parse('USD'), Currency.usd);
    expect(() => Currency.parse('JPY'), throwsArgumentError);
  });
}
