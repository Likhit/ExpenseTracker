import 'package:decimal/decimal.dart';

import '../../models/ids.dart';
import '../../models/path_helper.dart';
import '../../models/transaction.dart';
import '../query/ledger_filter.dart';
import '../query/ledger_group.dart';
import '../query/ledger_query.dart';
import '../query/ledger_stats.dart';
import '../standard_views.dart';

/// Expenses in one category, or without one when [category] is null.
class SpendingRow {
  final CategoryPath? category;

  /// Positive for money spent; negative if refunds outweigh it.
  final Decimal amount;

  /// Whether [category] has spending in subcategories to break down.
  final bool hasBreakdown;

  const SpendingRow(this.category, this.amount, {this.hasBreakdown = false});

  @override
  bool operator ==(Object other) =>
      other is SpendingRow &&
      other.category == category &&
      other.amount == amount &&
      other.hasBreakdown == hasBreakdown;

  @override
  int get hashCode => Object.hash(category, amount, hasBreakdown);

  @override
  String toString() => 'SpendingRow($category, $amount, $hasBreakdown)';
}

/// Only expenses, seen from the user's accounts.
final spendingFilter =
    StandardView.flowFilter.copyWith(types: {TransactionType.expense});

/// Spending per currency and category, [depth] path segments deep.
LedgerQuery spendingQuery(LedgerFilter filter, {required int depth}) =>
    LedgerQuery(
      filter: filter,
      groupBy: [
        const GroupDimension.byCurrency(),
        GroupDimension.byCategory(depth: depth),
        GroupDimension.byCategory(depth: depth + 1), // for hasBreakdown
      ],
    );

/// Reads the result of [spendingQuery], largest first.
Map<CurrencyCode, List<SpendingRow>> spendingFrom(QueryResult result) => {
      for (final currency in result.children)
        (currency.key as CurrencyKey).code: [
          for (final row in currency.children)
            SpendingRow(
              _category(row.key),
              -(row.stats.sumByCurrency.values.firstOrNull ?? Decimal.zero),
              hasBreakdown: row.children.any((c) => c.key != row.key),
            ),
        ]..sort((a, b) => b.amount.compareTo(a.amount)),
    };

CategoryPath? _category(GroupKey key) =>
    key is CategoryKey ? key.path : null;

/// [filter] narrowed to [category] and its subcategories, within whatever
/// categories it already allows.
LedgerFilter narrowToCategory(LedgerFilter filter, CategoryPath category) {
  final allowed = filter.categories;
  // Keep the allowed ones inside the category; if one of them contains it
  // instead, all of it is allowed.
  final inside = allowed?.where((c) => c.matches(category)).toSet();
  final all = allowed == null || allowed.any(category.matches);
  return filter.copyWith(categories: all ? {category} : inside);
}
