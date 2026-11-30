import 'dart:convert';

import 'package:intl/intl.dart';

import '../../data/storage/jsonl_storable.dart';
import '../../models/account.dart';
import '../../models/category.dart';
import '../../models/currency.dart';
import '../../models/ids.dart';
import '../../models/leg.dart';
import '../../models/transaction.dart';

/// What kind of thing [entity] is, for headings.
String entityKind(JsonlEntity entity) => switch (entity) {
      Transaction() => 'Transaction',
      Account() => 'Account',
      Category() => 'Category',
      Currency() => 'Currency',
      _ => 'Entry',
    };

/// Every user-visible field of [entity] as label → text, in display order. Two
/// versions of one entity always produce the same labels.
Map<String, String> conflictFields(
  JsonlEntity entity,
  Map<AccountId, String> accountPaths,
) =>
    {
      ...switch (entity) {
        Transaction t => {
            'Description': _text(t.description),
            'Type': t.type.name,
            'Date': _date(t.date),
            'Entries': [for (final l in t.legs) _leg(l, accountPaths)].join('\n'),
            'Exchange rate': exchangeRateText(t.metadata),
            'Other details': _otherMetadata(t.metadata),
          },
        Account a => {
            'Path': a.path,
            'Type': a.type.name,
            'Virtual': a.isVirtual ? 'Yes' : 'No',
            'Notes': _text(a.notes),
          },
        Category c => {
            'Path': c.path.value,
            'Type': c.parentType.name,
            'Icon': _text(c.icon),
            'Color': _text(c.color),
          },
        Currency c => {
            'Code': c.code.value,
            'Name': c.name,
            'Type': c.type.name,
            'Symbol': _text(c.symbol),
            'Decimal places': '${c.decimalPlaces}',
          },
        _ => {'Data': jsonEncode(entity.toJson())},
      },
      'Status': entity.deleted ? 'Deleted' : 'Active',
    };

/// When this version was written.
String lastChanged(JsonlEntity entity) => DateFormat('d MMM yyyy, HH:mm')
    .format((entity.updatedAt ?? entity.createdAt).toLocal());

String _text(String? value) => value == null || value.isEmpty ? '—' : value;

/// Includes the time only when there is one, so dates that differ only by time
/// of day don't look identical.
String _date(DateTime d) {
  final midnight = d.hour == 0 && d.minute == 0 && d.second == 0;
  return DateFormat(midnight ? 'd MMM yyyy' : 'd MMM yyyy, HH:mm:ss').format(d);
}

/// Amounts are printed exactly, not rounded to the currency's decimals, so any
/// difference between the two versions is visible.
String _leg(Leg leg, Map<AccountId, String> accountPaths) {
  final account = accountPaths[leg.accountId] ?? leg.accountId.value;
  final category = leg.categoryPath;
  return '$account: ${leg.amount} ${leg.currencyCode.value}'
      '${category == null ? '' : ' (${category.value})'}';
}

/// `1 USD = 0.9 EUR`, or a dash when there is no rate.
String exchangeRateText(Map<String, dynamic>? metadata) =>
    switch (metadata?['exchangeRate']) {
      {'from': final from, 'to': final to, 'rate': final rate} =>
        '1 $from = $rate $to',
      null => '—',
      final other => jsonEncode(other),
    };

String _otherMetadata(Map<String, dynamic>? metadata) {
  final rest = {...?metadata}..remove('exchangeRate');
  return rest.isEmpty ? '—' : jsonEncode(rest);
}
