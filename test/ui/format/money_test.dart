import 'package:decimal/decimal.dart';
import 'package:expense_tracker/models/currency.dart';
import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/ui/format/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Currency currency(String code, int places, [String? symbol]) => Currency(
      id: CurrencyId(code),
      code: CurrencyCode(code),
      name: code,
      type: CurrencyType.fiat,
      symbol: symbol,
      decimalPlaces: places,
      createdAt: DateTime(2026));

  final currencies = {
    for (final c in [
      currency('USD', 2, r'$'),
      currency('JPY', 0, '¥'),
      currency('ETH', 18, 'Ξ'),
      currency('AAPL', 2),
    ])
      c.code: c,
  };

  String format(String amount, String code) =>
      formatMoney(Decimal.parse(amount), CurrencyCode(code), currencies);

  test('uses the symbol and decimal places', () {
    expect(format('1234.5', 'USD'), r'$1,234.50');
    expect(format('-1234.5', 'USD'), r'-$1,234.50');
    expect(format('1234', 'JPY'), '¥1,234');
    expect(format('0', 'USD'), r'$0.00');
  });

  test('falls back to the code without a symbol', () {
    expect(format('-10', 'AAPL'), 'AAPL -10.00');
  });

  test('amounts a double cannot hold stay exact', () {
    expect(format('90071992547409933.17', 'USD'), r'$90,071,992,547,409,933.17');
    expect(format('1.123456789012345678', 'ETH'), 'Ξ1.123456789012345678');
  });

  test('rounds halves away from zero, never to minus zero', () {
    expect(format('1.005', 'USD'), r'$1.01');
    expect(format('-1.005', 'USD'), r'-$1.01');
    expect(format('-0.001', 'USD'), r'$0.00');
  });

  test('an unknown currency keeps its code and every digit', () {
    expect(format('0.00012', 'BTC'), 'BTC 0.00012');
    expect(format('-5', 'XYZ'), 'XYZ -5.00');
  });
}
