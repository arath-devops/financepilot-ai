/// Supported currencies. Values match the `currency_code` enum in Postgres.
enum Currency {
  mxn('MXN', r'$'),
  usd('USD', r'US$'),
  eur('EUR', '€');

  new(this.code, this.symbol);

  final String code;
  final String symbol;

  static Currency parse(String code) => Currency.values.firstWhere(
    (c) => c.code == code,
    orElse: () => throw ArgumentError.value(code, 'code', 'Unknown currency'),
  );
}
