// Fills fake_data/ in the project root with a made-up ledger to play with.
//
//   dart run tool/generate_fake_data.dart [--months=24] [--seed=1]
//
// Replaces the ledger files already there. The same seed gives the same ledger
// for a given day (apart from line ids). To use it, pick fake_data as the sync
// folder in the app; restart the app after generating again.
import 'dart:io';
import 'dart:math';

import 'package:decimal/decimal.dart';
import 'package:expense_tracker/data/repositories/transaction_repository.dart';
import 'package:expense_tracker/models/account.dart';
import 'package:expense_tracker/models/category.dart';
import 'package:expense_tracker/models/currency.dart';
import 'package:expense_tracker/models/ids.dart';
import 'package:expense_tracker/models/leg.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/services/ledger_service.dart';
import 'package:expense_tracker/services/seed_currencies.dart';

Future<void> main(List<String> args) async {
  var months = 24;
  var seed = 1;
  for (final arg in args) {
    final [name, ...rest] = arg.split('=');
    final value = int.tryParse(rest.join('='));
    if (name == '--months' && value != null && value > 0) {
      months = value;
    } else if (name == '--seed' && value != null) {
      seed = value;
    } else {
      stderr.writeln('Unknown option $arg. '
          'Usage: dart run tool/generate_fake_data.dart [--months=24] [--seed=1]');
      exitCode = 64;
      return;
    }
  }
  final out = Directory.fromUri(Platform.script.resolve('../fake_data'));
  final count = await generateFakeData(out, months: months, seed: seed);
  stdout.writeln('Wrote $count transactions over $months months to ${out.path}');
}

/// Writes the ledger into [out] and returns how many transactions it holds.
Future<int> generateFakeData(
  Directory out, {
  int months = 24,
  int seed = 1,
  DateTime? today,
}) async {
  await out.create(recursive: true);
  // Conflict copies too ("transactions (1).jsonl"): they'd be merged back in.
  final ledgerFile =
      RegExp(r'^(accounts|categories|currencies|transactions)\b.*\.jsonl$');
  await for (final entry in out.list()) {
    if (entry is File && ledgerFile.hasMatch(entry.uri.pathSegments.last)) {
      await entry.delete();
    }
  }
  final now = today ?? DateTime.now();
  return _Generator(out, months, Random(seed), DateTime(now.year, now.month, now.day))
      .run();
}

const _checking = AccountId('fake-checking');
const _savings = AccountId('fake-savings');
const _card = AccountId('fake-card');
const _cash = AccountId('fake-cash');
const _euros = AccountId('fake-euros');
const _broker = AccountId('fake-broker');
const _opening = AccountId('fake-opening');
const _holidayPot = AccountId('fake-holiday-pot');
const _closed = AccountId('fake-closed');

const _usd = CurrencyCode('USD');
const _eur = CurrencyCode('EUR');
const _aapl = CurrencyCode('AAPL');
const _btc = CurrencyCode('BTC');

/// Path, icon and color (see category_visuals.dart; children inherit theirs).
const _expenseCategories = [
  ('Food', 'food', '#E57373'),
  ('Food::Groceries', null, null),
  ('Food::Restaurants', null, null),
  ('Food::Snacks', null, null),
  ('Food::Snacks::Coffee', null, null),
  ('Home', 'home', '#4DB6AC'),
  ('Home::Rent', null, null),
  ('Home::Furniture', null, null),
  ('Bills', 'bills', '#90A4AE'),
  ('Bills::Electricity', null, null),
  ('Bills::Internet', null, null),
  ('Bills::Phone', null, null),
  ('Transport', 'transport', '#64B5F6'),
  ('Transport::Fuel', null, null),
  ('Transport::Public', null, null),
  ('Shopping', 'shopping', '#FFB74D'),
  ('Shopping::Clothes', null, null),
  ('Shopping::Electronics', null, null),
  ('Health', 'health', '#81C784'),
  ('Entertainment', 'entertainment', '#BA68C8'),
  ('Travel', 'travel', '#7986CB'),
  ('Travel::Hotels', null, null),
  ('Travel::Flights', null, null),
];

const _incomeCategories = [
  ('Salary', 'salary', '#81C784'),
  ('Freelance', 'education', '#64B5F6'),
  ('Interest', 'savings', '#4DB6AC'),
  ('Gift', 'gift', '#F06292'),
];

/// Everyday spending: how often per month, category, descriptions (may be
/// empty), and the range of the amount in cents.
const _everyday = [
  (7, 'Food::Groceries', ['Trader Joe\'s', 'Safeway', 'Farmers market', ''], 1800, 14000),
  (4, 'Food::Restaurants', ['Pizza', 'Ramen', 'Sushi', 'Burgers'], 1500, 8500),
  (6, 'Food::Snacks::Coffee', ['Coffee', ''], 350, 850),
  (2, 'Transport::Fuel', ['Shell', 'Chevron'], 3000, 6500),
  (3, 'Transport::Public', ['Bus', 'Train'], 250, 1200),
  (1, 'Shopping::Clothes', ['Uniqlo', 'Shoes'], 2500, 16000),
  (1, 'Entertainment', ['Cinema', 'Concert', 'Streaming'], 1200, 9000),
  (1, 'Health', ['Pharmacy', 'Dentist'], 900, 15000),
];

class _Generator {
  final Directory out;
  final int months;
  final Random random;
  final DateTime today;

  late final DateTime start = DateTime(today.year, today.month - months + 1);
  late final LedgerService ledger;
  final List<Transaction> _planned = [];
  var _nextId = 0;

  _Generator(this.out, this.months, this.random, this.today);

  Future<int> run() async {
    ledger = await LedgerService.create(
      accountsPath: '${out.path}/accounts.jsonl',
      categoriesPath: '${out.path}/categories.jsonl',
      currenciesPath: '${out.path}/currencies.jsonl',
      transactionsPath: '${out.path}/transactions.jsonl',
    );
    await _setUp();

    _openingBalances();
    for (var m = 0; m < months; m++) {
      _month(DateTime(start.year, start.month + m), m);
    }
    _planned.removeWhere((t) => t.date.isAfter(today));
    _planned.sort((a, b) => a.date.compareTo(b.date));
    _payOffCard();

    // LedgerService looks up the previous version of everything it saves, which
    // takes a scan of the file each time. Nothing here has one.
    final transactions =
        TransactionRepository(filePath: '${out.path}/transactions.jsonl');
    for (final tx in _planned) {
      final result = tx.validate();
      if (!result.isValid) {
        throw StateError('${tx.description}: ${result.errorMessage}');
      }
      await transactions.save(tx);
    }
    await _rewriteSome(transactions);
    await ledger.dispose();
    return _planned.length;
  }

  Future<void> _setUp() async {
    await seedDefaultCurrenciesIfEmpty(ledger);
    await ledger.save(Currency(
      id: const CurrencyId('fake-aapl'),
      code: _aapl,
      name: 'Apple',
      type: CurrencyType.stock,
      decimalPlaces: 4,
      createdAt: start,
    ));

    Account account(AccountId id, String path,
            {AccountType type = AccountType.asset,
            bool isVirtual = false,
            String? notes}) =>
        Account(
            id: id,
            path: path,
            type: type,
            isVirtual: isVirtual,
            notes: notes,
            createdAt: start);
    for (final a in [
      account(_checking, 'Chase::Checking', notes: 'Main account'),
      account(_savings, 'Chase::Savings'),
      account(_card, 'Amex', type: AccountType.liability),
      account(_cash, 'Cash'),
      account(_euros, 'N26'),
      account(_broker, 'Fidelity', notes: 'Stocks and crypto'),
      account(_holidayPot, 'Holiday pot', isVirtual: true),
      account(_opening, 'Opening balances', type: AccountType.equity),
      account(_closed, 'Old bank::Checking'),
    ]) {
      await ledger.save(a);
    }
    await ledger.delete((await ledger.accounts.get(_closed))!);

    for (final (type, list) in [
      (TransactionType.expense, _expenseCategories),
      (TransactionType.income, _incomeCategories),
    ]) {
      for (final (path, icon, color) in list) {
        await ledger.save(Category(
          id: CategoryId('fake-${path.toLowerCase()}'),
          path: CategoryPath(path),
          parentType: type,
          icon: icon,
          color: color,
          createdAt: start,
        ));
      }
    }
  }

  void _openingBalances() {
    _transfer(start, 'Opening balance', _opening, _checking, '3500');
    _transfer(start, 'Opening balance', _opening, _savings, '8000');
    _transfer(start, 'Opening balance', _opening, _euros, '1200', code: _eur);
  }

  void _month(DateTime month, int index) {
    DateTime day(int d) => DateTime(month.year, month.month, d);
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    DateTime anyDay() => day(1 + random.nextInt(lastDay));

    // The salary rises once a year.
    _income(day(1), 'Salary', _checking, '${4200 + 180 * (index ~/ 12)}', 'Salary');
    _expense(day(2), 'Rent', _checking, '1650', 'Home::Rent');
    _expense(day(6), 'Electricity', _checking, _amount(4500, 13000), 'Bills::Electricity');
    _expense(day(8), 'Internet', _checking, '59.99', 'Bills::Internet');
    _expense(day(9), 'Phone', _card, '35', 'Bills::Phone');
    _transfer(day(3), 'Monthly saving', _checking, _savings, '450');
    _transfer(day(4), 'Cash withdrawal', _checking, _cash, '120');
    _income(day(lastDay), 'Interest', _savings, _amount(800, 2500), 'Interest');

    for (final (times, category, descriptions, low, high) in _everyday) {
      final count = max(1, times + random.nextInt(3) - 1);
      for (var i = 0; i < count; i++) {
        final description = descriptions[random.nextInt(descriptions.length)];
        final account = category.contains('Coffee') || category.endsWith('Public')
            ? _cash
            : _card;
        _expense(anyDay(), description, account, _amount(low, high), category);
      }
    }

    // Now and then.
    if (index % 2 == 0) {
      _income(day(17), 'Design work', _euros, _amount(30000, 90000), 'Freelance', code: _eur);
      _expense(anyDay(), 'Coworking', _euros, _amount(6000, 12000), 'Entertainment', code: _eur);
    }
    if (index % 3 == 1) {
      _exchange(day(11), 'Move to Europe', _checking, _usd, '300', _euros, _eur, '276');
      _expense(anyDay(), '', _cash, _amount(300, 2500), null); // uncategorized
    }
    if (index % 3 == 2) {
      final shares = 1 + random.nextInt(3);
      _exchange(day(12), 'Buy AAPL', _checking, _usd,
          '${shares * (180 + index)}', _broker, _aapl, '$shares');
    }
    if (index % 4 == 0) {
      _expense(anyDay(), 'Desk lamp', _card, _amount(2500, 9000), 'Home::Furniture');
      _transfer(day(20), 'Put aside', _checking, _holidayPot, '100');
    }
    if (index % 5 == 3) {
      _expense(day(14), 'Headphones', _card, '199', 'Shopping::Electronics');
      // A refund: an expense with the signs turned around.
      _expense(day(22), 'Headphones returned', _card, '-199', 'Shopping::Electronics');
    }
    if (month.month == 7) {
      _expense(day(5), 'Flight to Lisbon', _card, _amount(45000, 80000), 'Travel::Flights');
      _expense(day(15), 'Hotel in Lisbon', _euros, _amount(30000, 60000), 'Travel::Hotels', code: _eur);
      _expense(day(16), 'Museum', _euros, _amount(1000, 4000), 'Travel', code: _eur);
    }
    if (month.month == 12) {
      _income(day(24), 'Christmas gift', _cash, '150', 'Gift');
      _exchange(day(28), 'Buy BTC', _checking, _usd, '250', _broker, _btc, '0.0041');
    }
  }

  /// On the 25th, pays what the card is owed by then.
  void _payOffCard() {
    final payments = <Transaction>[];
    var owed = Decimal.zero;
    var due = DateTime(start.year, start.month, 25);
    void pay() {
      if (owed > Decimal.zero) {
        payments.add(_build(due, 'Amex payment', TransactionType.transfer, [
          _leg(_checking, -owed, _usd),
          _leg(_card, owed, _usd),
        ]));
        owed = Decimal.zero;
      }
      due = DateTime(due.year, due.month + 1, 25);
    }

    for (final tx in _planned) {
      while (!tx.date.isBefore(due)) {
        pay();
      }
      for (final leg in tx.legs.where((l) => l.accountId == _card)) {
        owed -= leg.amount;
      }
    }
    while (!due.isAfter(today)) {
      pay();
    }
    _planned
      ..addAll(payments)
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  /// Edits a few transactions and deletes a few others, as the app would.
  Future<void> _rewriteSome(TransactionRepository transactions) async {
    final ordinary = [
      for (final t in _planned)
        if (t.type == TransactionType.expense && t.legs.first.accountId == _cash)
          t,
    ];
    for (var i = 0; i < ordinary.length; i += 15) {
      await transactions.save(ordinary[i].copyWith(
          description: '${ordinary[i].description} (edited)'.trim(),
          updatedAt: today));
    }
    for (var i = 7; i < ordinary.length; i += 30) {
      await transactions.save(ordinary[i].withDeleted(today));
    }
  }

  void _expense(DateTime date, String description, AccountId account,
      String amount, String? category,
      {CurrencyCode code = _usd}) {
    final value = Decimal.parse(amount);
    _add(date, description, TransactionType.expense, [
      _leg(account, -value, code, category),
      _leg(Account.expenseId, value, code),
    ]);
  }

  void _income(DateTime date, String description, AccountId account,
      String amount, String category,
      {CurrencyCode code = _usd}) {
    final value = Decimal.parse(amount);
    _add(date, description, TransactionType.income, [
      _leg(Account.incomeId, -value, code),
      _leg(account, value, code, category),
    ]);
  }

  void _transfer(DateTime date, String description, AccountId from,
      AccountId to, String amount,
      {CurrencyCode code = _usd}) {
    final value = Decimal.parse(amount);
    _add(date, description, TransactionType.transfer,
        [_leg(from, -value, code), _leg(to, value, code)]);
  }

  void _exchange(DateTime date, String description, AccountId from,
      CurrencyCode sold, String paid, AccountId to, CurrencyCode bought,
      String received) {
    final out = Decimal.parse(paid);
    final into = Decimal.parse(received);
    _add(date, description, TransactionType.transfer,
        [_leg(from, -out, sold), _leg(to, into, bought)],
        metadata: {
          'exchangeRate': {
            'from': sold.value,
            'to': bought.value,
            'rate': (into / out)
                .toDecimal(scaleOnInfinitePrecision: 20)
                .toString(),
          },
        });
  }

  void _add(DateTime date, String description, TransactionType type,
          List<Leg> legs, {Map<String, dynamic>? metadata}) =>
      _planned.add(_build(date, description, type, legs, metadata: metadata));

  Transaction _build(DateTime date, String description, TransactionType type,
          List<Leg> legs, {Map<String, dynamic>? metadata}) =>
      Transaction(
        id: TransactionId('fake-tx-${_nextId++}'),
        date: date,
        description: description,
        type: type,
        legs: legs,
        metadata: metadata,
        createdAt: date.add(Duration(hours: 8, minutes: random.nextInt(720))),
      );

  Leg _leg(AccountId account, Decimal amount, CurrencyCode code,
          [String? category]) =>
      Leg(
        accountId: account,
        amount: amount,
        currencyCode: code,
        categoryPath: category == null ? null : CategoryPath(category),
      );

  /// A random amount between [low] and [high] cents.
  String _amount(int low, int high) {
    final cents = low + random.nextInt(high - low + 1);
    return '${cents ~/ 100}.${'${cents % 100}'.padLeft(2, '0')}';
  }
}
