import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/account.dart';
import '../../models/currency.dart';
import '../../models/ids.dart';
import '../../models/transaction.dart';
import '../transaction_actions.dart';
import 'transaction_row.dart';

/// Newest first. Same-day transactions usually share a date, so the latest
/// entered wins.
int newestFirst(Transaction a, Transaction b) {
  final byDate = b.date.compareTo(a.date);
  return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
}

/// [transactions], already sorted by [newestFirst], in month sections and day
/// groups with the usual row actions.
class TransactionsList extends ConsumerWidget {
  final List<Transaction> transactions;
  final Map<AccountId, Account> accountsById;
  final Map<CurrencyCode, Currency> currenciesByCode;

  /// When set, rows show what each transaction did to this account.
  final AccountId? perspective;

  /// Scrolls with the list, above it.
  final List<Widget> header;

  const TransactionsList({
    required this.transactions,
    required this.accountsById,
    required this.currenciesByCode,
    this.perspective,
    this.header = const [],
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Walk newest-first, emitting a header each time the month or day changes.
    final children = <Widget>[];
    DateTime? month;
    DateTime? day;
    for (final tx in transactions) {
      final txMonth = DateTime(tx.date.year, tx.date.month);
      final txDay = DateTime(tx.date.year, tx.date.month, tx.date.day);
      if (txMonth != month) children.add(_MonthHeader(month: txMonth));
      if (txDay != day) children.add(_DayHeader(date: tx.date));
      month = txMonth;
      day = txDay;
      children.add(TransactionRow(
        transaction: tx,
        accountsById: accountsById,
        currenciesByCode: currenciesByCode,
        perspective: perspective,
        onTap: () => openTransaction(context, tx),
        onEdit: () => editTransaction(context, tx),
        onDuplicate: () => duplicateTransaction(context, tx),
        onDelete: () => deleteTransaction(context, ref, tx),
        onRestore: () => restoreTransaction(ref, tx),
      ));
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 80),
      children: [...header, ...children],
    );
  }
}

class _MonthHeader extends StatelessWidget {
  final DateTime month;

  const _MonthHeader({required this.month});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Text(
          DateFormat.yMMMM().format(month),
          style: Theme.of(context).textTheme.titleLarge,
        ),
      );
}

class _DayHeader extends StatelessWidget {
  final DateTime date;

  const _DayHeader({required this.date});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final day = DateTime(date.year, date.month, date.day);
    final String label;
    if (day == today) {
      label = 'Today';
    } else if (day == yesterday) {
      label = 'Yesterday';
    } else {
      label = DateFormat.yMMMMEEEEd().format(date);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        label,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

