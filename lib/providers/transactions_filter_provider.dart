import 'package:material_ui/material_ui.dart' show DateTimeRange;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/ids.dart';
import '../models/path_helper.dart';
import '../models/transaction.dart';
import '../services/query/ledger_filter.dart';

part 'transactions_filter_provider.g.dart';

/// Filter state for the transactions list. All constraints are optional — a
/// missing one means "no constraint on that dimension".
class TransactionsFilter {
  final Set<TransactionType>? types;
  final Set<AccountId>? accounts;
  final Set<CategoryPath>? categories;

  /// Whole days, both ends included.
  final DateTimeRange? dateRange;

  /// Not a constraint: widens the list, so it doesn't count for [isEmpty] and
  /// survives [cleared].
  final bool showDeleted;

  const TransactionsFilter({
    this.types,
    this.accounts,
    this.categories,
    this.dateRange,
    this.showDeleted = false,
  });

  bool get isEmpty =>
      types == null && accounts == null && categories == null && dateRange == null;

  TransactionsFilter get cleared => TransactionsFilter(showDeleted: showDeleted);

  bool matches(Transaction tx) {
    if (tx.deleted && !showDeleted) return false;
    if (types case final types? when !types.contains(tx.type)) return false;
    if (dateRange case final range?) {
      final day = _day(tx.date);
      if (day.isBefore(_day(range.start)) || day.isAfter(_day(range.end))) {
        return false;
      }
    }
    if (accounts case final accounts?
        when !tx.legs.any((l) => accounts.contains(l.accountId))) {
      return false;
    }
    if (categories case final categories?) {
      return tx.legs.any((l) {
        final path = l.categoryPath;
        return path != null && categories.any(path.matches);
      });
    }
    return true;
  }

  /// [base] narrowed by these constraints. Types are left to [base].
  LedgerFilter applyTo(LedgerFilter base) => base.copyWith(
        accounts: accounts ?? base.accounts,
        categories: categories ?? base.categories,
        from: from ?? base.from,
        to: to ?? base.to,
      );

  /// First and last instant of [dateRange].
  DateTime? get from => dateRange == null ? null : _day(dateRange!.start);
  DateTime? get to {
    final end = dateRange?.end;
    return end == null
        ? null
        : DateTime(end.year, end.month, end.day + 1)
            .subtract(const Duration(microseconds: 1));
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  TransactionsFilter copyWith({
    Set<TransactionType>? types,
    Set<AccountId>? accounts,
    Set<CategoryPath>? categories,
    DateTimeRange? dateRange,
    bool? showDeleted,
    bool clearTypes = false,
    bool clearAccounts = false,
    bool clearCategories = false,
    bool clearDateRange = false,
  }) =>
      TransactionsFilter(
        types: clearTypes ? null : (types ?? this.types),
        accounts: clearAccounts ? null : (accounts ?? this.accounts),
        categories: clearCategories ? null : (categories ?? this.categories),
        dateRange: clearDateRange ? null : (dateRange ?? this.dateRange),
        showDeleted: showDeleted ?? this.showDeleted,
      );
}

/// The transactions list's filter. `keepAlive`, so it survives switching
/// destinations; it resets when the app restarts.
@Riverpod(keepAlive: true)
class TransactionsFilterState extends _$TransactionsFilterState {
  @override
  TransactionsFilter build() => const TransactionsFilter();

  void set(TransactionsFilter filter) => state = filter;
}

/// The filter shared by all reports, kept for the session like the one above.
@Riverpod(keepAlive: true)
class ReportFilterState extends _$ReportFilterState {
  @override
  TransactionsFilter build() => const TransactionsFilter();

  void set(TransactionsFilter filter) => state = filter;
}
