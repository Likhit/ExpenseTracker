import 'dart:math' as math;

import 'package:decimal/decimal.dart';
import 'package:decimal/intl.dart';
import 'package:intl/intl.dart';

import '../../models/currency.dart';
import '../../models/ids.dart';

/// Formats [amount] with the currency's symbol and `decimalPlaces`, exactly (no
/// trip through `double`). A currency missing from [currencies] shows as its
/// code with every digit of the amount.
String formatMoney(Decimal amount, CurrencyCode code,
    Map<CurrencyCode, Currency> currencies) {
  final currency = currencies[code];
  final decimals = currency?.decimalPlaces ?? math.max(2, amount.scale);
  final rounded = amount.round(scale: decimals);
  final number = DecimalFormatter(
    NumberFormat.decimalPatternDigits(decimalDigits: decimals),
  ).format(rounded.abs());
  // From the rounded amount, so that nothing shows as minus zero.
  final sign = rounded < Decimal.zero ? '-' : '';
  final symbol = currency?.symbol;
  return symbol != null && symbol.isNotEmpty
      ? '$sign$symbol$number'
      : '${code.value} $sign$number';
}

/// [amounts] in display order: the [first] currency, then by code.
List<MapEntry<CurrencyCode, Decimal>> inDisplayOrder(
    Map<CurrencyCode, Decimal> amounts, CurrencyCode? first) {
  int rank(CurrencyCode code) => code == first ? 0 : 1;
  return amounts.entries.toList()
    ..sort((a, b) {
      final byRank = rank(a.key).compareTo(rank(b.key));
      return byRank != 0 ? byRank : a.key.value.compareTo(b.key.value);
    });
}
