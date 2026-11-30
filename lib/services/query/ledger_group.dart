import 'package:freezed_annotation/freezed_annotation.dart';

import '../../models/ids.dart';
import '../../models/leg.dart';
import '../../models/path_helper.dart';
import '../../models/transaction.dart';
import 'time_bucket.dart';

export 'time_bucket.dart';

part 'ledger_group.freezed.dart';
part 'ledger_group.g.dart';

/// One axis to group by. Compose multiple dimensions into a list for
/// nested grouping; `[ByAccount, ByCurrency]` produces a tree keyed by
/// account at the top level, then by currency under each account.
@Freezed(unionKey: 'd')
sealed class GroupDimension with _$GroupDimension {
  const GroupDimension._();

  const factory GroupDimension.byAccount() = ByAccount;

  /// Groups by category truncated to [depth] segments. A leg with
  /// `Food::Snacks::Cake` at depth 2 groups under `Food::Snacks`. If
  /// the leg's category is shorter than [depth], the whole path is used.
  /// Legs without a category fall under [GroupKey.none].
  const factory GroupDimension.byCategory({@Default(1) int depth}) =
      ByCategory;

  const factory GroupDimension.byCurrency() = ByCurrency;

  const factory GroupDimension.byTime(TimeBucket bucket) = ByTime;

  const factory GroupDimension.byTransactionType() = ByTransactionType;

  factory GroupDimension.fromJson(Map<String, dynamic> json) =>
      _$GroupDimensionFromJson(json);

  /// Resolves the group key for [leg] under this dimension. [tx] is
  /// passed for transaction-level fields: [ByTime] uses its date,
  /// [ByTransactionType] its type.
  GroupKey keyFor(Leg leg, Transaction tx) {
    return switch (this) {
      ByAccount() => GroupKey.account(leg.accountId),
      ByCategory(:final depth) => _categoryKey(leg.categoryPath, depth),
      ByCurrency() => GroupKey.currency(leg.currencyCode),
      ByTime(:final bucket) => GroupKey.time(bucket.startOf(tx.date)),
      ByTransactionType() => GroupKey.transactionType(tx.type),
    };
  }

  GroupKey _categoryKey(CategoryPath? path, int depth) {
    if (path == null) return const GroupKey.none();
    return GroupKey.category(path.truncated(depth));
  }
}

/// Key for one group within a [GroupedStats] tree. Each dimension
/// produces its own variant; [GroupKey.none] is the catch-all for legs
/// that lack the grouping field (e.g., legs without a categoryPath when
/// grouping by category) and also marks the root of every result tree.
@Freezed(unionKey: 't')
sealed class GroupKey with _$GroupKey {
  const factory GroupKey.account(@AccountIdConverter() AccountId id) =
      AccountKey;
  const factory GroupKey.category(@CategoryPathConverter() CategoryPath path) =
      CategoryKey;
  const factory GroupKey.currency(@CurrencyCodeConverter() CurrencyCode code) =
      CurrencyKey;
  const factory GroupKey.time(DateTime bucketStart) = TimeKey;
  const factory GroupKey.transactionType(TransactionType type) =
      TransactionTypeKey;
  const factory GroupKey.none() = NoneKey;

  factory GroupKey.fromJson(Map<String, dynamic> json) =>
      _$GroupKeyFromJson(json);
}
