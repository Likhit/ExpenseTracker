import 'dart:convert';

import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/services/query/ledger_group.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> encoded(Object json) =>
      (jsonDecode(jsonEncode(json)) as Map).cast<String, dynamic>();

  // Persisted views depend on these surviving a restart.
  test('every key survives JSON', () {
    for (final key in [
      const GroupKey.account(AccountId('a')),
      const GroupKey.category(CategoryPath('Food')),
      const GroupKey.currency(CurrencyCode('USD')),
      GroupKey.time(DateTime.utc(2026, 6)),
      const GroupKey.transactionType(TransactionType.income),
      const GroupKey.none(),
    ]) {
      expect(GroupKey.fromJson(encoded(key.toJson())), key);
    }
  });

  test('every dimension survives JSON', () {
    for (final dimension in const [
      GroupDimension.byAccount(),
      GroupDimension.byCategory(depth: 2),
      GroupDimension.byCurrency(),
      GroupDimension.byTime(TimeBucket.week),
      GroupDimension.byTransactionType(),
    ]) {
      expect(GroupDimension.fromJson(encoded(dimension.toJson())), dimension);
    }
  });
}
