import 'package:freezed_annotation/freezed_annotation.dart';

import 'ledger_filter.dart';
import 'ledger_group.dart';

part 'ledger_query.freezed.dart';

/// The arguments of `LedgerService.query` as one value, compared by content so
/// it can key a provider.
@freezed
abstract class LedgerQuery with _$LedgerQuery {
  const factory LedgerQuery({
    @Default(LedgerFilter()) LedgerFilter filter,
    @Default(<GroupDimension>[]) List<GroupDimension> groupBy,
  }) = _LedgerQuery;
}
