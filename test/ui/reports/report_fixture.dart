import 'package:decimal/decimal.dart';
import 'package:expense_tracker/models/account.dart';
import 'package:expense_tracker/models/category.dart';
import 'package:expense_tracker/models/currency.dart';
import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/models/leg.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/services/ledger_service.dart';

final _at = DateTime(2026, 1, 1);

Leg _leg(String account, num amount, String currency, [String? category]) =>
    Leg(
      accountId: AccountId(account),
      amount: Decimal.parse('$amount'),
      currencyCode: CurrencyCode(currency),
      categoryPath: category == null ? null : CategoryPath(category),
    );

/// An expense when [amount] is negative, otherwise income. The description is
/// the id.
Transaction entry(String id, num amount,
        {DateTime? date,
        String account = 'cash',
        String currency = 'USD',
        String? category}) =>
    Transaction(
      id: TransactionId(id),
      date: date ?? DateTime(2026, 6, 10),
      description: id,
      type: amount < 0 ? TransactionType.expense : TransactionType.income,
      legs: [
        _leg(account, amount, currency, category),
        _leg((amount < 0 ? Account.expenseId : Account.incomeId).value, -amount,
            currency),
      ],
      createdAt: _at,
    );

Transaction transfer(String id, num amount,
        {DateTime? date, String from = 'cash', String to = 'bank'}) =>
    Transaction(
      id: TransactionId(id),
      date: date ?? DateTime(2026, 6, 10),
      description: id,
      type: TransactionType.transfer,
      legs: [_leg(from, -amount, 'USD'), _leg(to, amount, 'USD')],
      createdAt: _at,
    );

/// USD and EUR; accounts cash, bank and card (a liability).
Future<void> seedReports(LedgerService l, List<Transaction> txs) async {
  for (final (code, symbol) in [('USD', r'$'), ('EUR', '€')]) {
    await l.save(Currency(
        id: CurrencyId(code),
        code: CurrencyCode(code),
        name: code,
        type: CurrencyType.fiat,
        symbol: symbol,
        createdAt: _at));
  }
  for (final (id, type) in [
    ('cash', AccountType.asset),
    ('bank', AccountType.asset),
    ('card', AccountType.liability),
  ]) {
    await l.save(
        Account(id: AccountId(id), path: id, type: type, createdAt: _at));
  }
  await l.save(Category(
      id: const CategoryId('food'),
      path: const CategoryPath('Food'),
      parentType: TransactionType.expense,
      createdAt: _at));
  for (final tx in txs) {
    await l.save(tx);
  }
}
