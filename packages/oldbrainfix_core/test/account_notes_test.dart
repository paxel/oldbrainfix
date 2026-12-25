import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'ask_tools_test.dart' show readNote, utc;
import 'conflicts_test.dart' as own show device, exchange;
import 'people_test.dart' show device;
import 'shared_areas_test.dart' show exchange, ticking;

void main() {
  late DateTime Function() clock;
  late Store store;
  late Notes notes;
  late AccountNotes accounts;

  setUp(() {
    clock = ticking();
    store = device(clock, 'Ann');
    notes = Notes(store);
    accounts = AccountNotes(store);
  });

  /// A new Note of [text] made an Account in [currency].
  String account(String text, String currency, {String? place}) {
    final id = notes.capture(text, place: place).id;
    accounts.make(id, currency);
    return id;
  }

  group('currencies', () {
    test('are three letters, each with its decimals', () {
      expect(AccountCurrencies.isCode('EUR'), isTrue);
      for (final code in ['eur', 'EU', 'EURO', 'E1R', '', null]) {
        expect(AccountCurrencies.isCode(code), isFalse, reason: code);
      }
      expect(AccountCurrencies.codeOf(' chf '), 'CHF');
      expect(AccountCurrencies.codeOf('ch'), isNull);
      expect(AccountCurrencies.codeOf('çhf'), isNull);
      expect(AccountCurrencies.decimals('EUR'), 2);
      expect(AccountCurrencies.decimals('JPY'), 0);
      expect(AccountCurrencies.decimals('KWD'), 3);
      expect(AccountCurrencies.decimals('UYW'), 4);
      expect(AccountCurrencies.decimals('XYZ'), 2);
      expect(AccountCurrencies.decimals(null), 2);
    });

    test('of a region are its own, none for one not held', () {
      expect(AccountCurrencies.forRegion('DE'), 'EUR');
      expect(AccountCurrencies.forRegion('ch'), 'CHF');
      expect(AccountCurrencies.forRegion('JP'), 'JPY');
      expect(AccountCurrencies.forRegion('AQ'), isNull);
      expect(AccountCurrencies.forRegion('DEU'), isNull);
      expect(AccountCurrencies.forRegion(''), isNull);
      for (final code in AccountCurrencies.regions.values) {
        expect(AccountCurrencies.isCode(code), isTrue, reason: code);
      }
    });
  });

  group('an amount', () {
    test('shows with its currency\'s decimals', () {
      String shown(int minor, String? currency, [String sign = '.']) =>
          AccountNotes.formatAmount(minor, currency, decimalSign: sign);
      expect(shown(123450, 'EUR'), '1234.50');
      expect(shown(-5, 'EUR'), '-0.05');
      expect(shown(0, 'EUR'), '0.00');
      expect(shown(1250, 'EUR', ','), '12,50');
      expect(shown(1234, 'JPY'), '1234');
      expect(shown(-1234, 'JPY'), '-1234');
      expect(shown(1234, 'KWD'), '1.234');
      expect(shown(12345, 'CLF'), '1.2345');
      expect(shown(7, null), '0.07');
      expect(shown(-0x7fffffffffffffff - 1, 'EUR'), '-92233720368547758.08');
      expect(shown(0x7fffffffffffffff, 'JPY'), '9223372036854775807');
    });

    test('is read as typed, up to its currency\'s decimals', () {
      int? read(String typed, String? currency) =>
          AccountNotes.parseAmount(typed, currency);
      expect(read('12,5', 'EUR'), 1250);
      expect(read('12,5', 'JPY'), isNull);
      expect(read(' -3.75 ', 'EUR'), -375);
      expect(read('+5', 'EUR'), 500);
      expect(read('007', 'EUR'), 700);
      expect(read('-0', 'EUR'), 0);
      expect(read('1.234', 'KWD'), 1234);
      expect(read('1.2345', 'KWD'), isNull);
      expect(read('1500', 'JPY'), 1500);
      expect(read('12', null), 1200);
      for (final typed in ['1.', '.5', '1.234,56', '1 234', '', '-', '1e3']) {
        expect(read(typed, 'EUR'), isNull, reason: typed);
      }
      // At most 10^15 minor units either way.
      expect(read('10000000000000', 'EUR'), AccountNotes.maxAmount);
      expect(read('-10000000000000', 'EUR'), -AccountNotes.maxAmount);
      expect(read('10000000000000.01', 'EUR'), isNull);
      expect(read('1000000000000001', 'JPY'), isNull);
      expect(read('9' * 40, 'EUR'), isNull);
    });

    test('is read from the log only in its one form', () {
      expect(AccountNotes.amountOf('0'), 0);
      expect(AccountNotes.amountOf('-1250'), -1250);
      expect(AccountNotes.amountOf('300000'), 300000);
      expect(AccountNotes.amountOf('1000000000000000'), AccountNotes.maxAmount);
      for (final value in [
        '+5',
        '01',
        '-0',
        '1.0',
        '1000000000000001',
        '9' * 30,
        ' 5',
        '',
        null,
      ]) {
        expect(AccountNotes.amountOf(value), isNull, reason: value);
      }
    });

    test('sums are held at the 64-bit limits', () {
      const max = 0x7fffffffffffffff;
      expect(AccountNotes.addHeld(max, 1), max);
      expect(AccountNotes.addHeld(-max - 1, -1), -max - 1);
      expect(AccountNotes.sumHeld([max, max, -5]), max - 5);
      expect(AccountNotes.sumHeld([]), 0);
    });
  });

  group('making', () {
    test('a Plain Note becomes an Account in one batch and stays one', () {
      final note = notes.capture('Giro\nThe current account').id;
      expect(accounts.mayMake(note), isTrue);
      final before = store.allEntries().length;
      accounts.make(note, 'EUR');
      final written = store.allEntries().skip(before).toList();
      expect(
        [for (final e in written) e.field],
        [ChecklistKeys.kind, AccountKeys.currency, NoteKeys.spawned],
      );
      expect(NoteKinds(store).of(note), NoteKind.account);
      expect(accounts.byNote(note)?.currency, 'EUR');
      expect(notes.byId(note)?.text, 'Giro\nThe current account');
      expect(notes.byId(note)?.isUnsorted, isFalse);
      // An Account stays an Account: nothing makes it another kind.
      expect(accounts.mayMake(note), isFalse);
      expect(PersonNotes(store).mayMake(note), isFalse);
      expect(() => Checklists(store).make(note), throwsA(anything));
      expect(() => Logins(store).make(note), throwsA(anything));
      expect(
        () => Tallies(store).addField(note, name: 'x', unit: 'km'),
        throwsStateError,
      );
      expect(NoteKinds(store).of(note), NoteKind.account);
    });

    test('is refused for other kinds and other currencies', () {
      final plain = notes.capture('Cash').id;
      expect(() => accounts.make(plain, 'eur'), throwsArgumentError);
      expect(() => accounts.make(plain, 'EURO'), throwsArgumentError);
      final code = notes.capture('fn main() {}', format: TextFormats.code).id;
      final list = notes.capture('Trip\nSocks').id;
      Checklists(store).make(list);
      final person = notes.capture('Anna').id;
      PersonNotes(store).make(person);
      final gone = notes.capture('Gone').id;
      notes.trash(gone);
      for (final id in [code, list, person, gone, 'note:none']) {
        expect(accounts.mayMake(id), isFalse, reason: id);
        expect(() => accounts.make(id, 'EUR'), throwsStateError, reason: id);
      }
      expect(accounts.byNote(plain), isNull);
    });

    test('never merges', () {
      final a = account('Giro', 'EUR');
      final b = account('Giro', 'EUR');
      final plain = notes.capture('Giro').id;
      expect(notes.kindMerges(a), isFalse);
      expect(notes.mayMergeInto(a, b), isFalse);
      expect(notes.mayMergeInto(plain, a), isFalse);
      expect(notes.mayMergeInto(a, plain), isFalse);
    });

    test('a currency that is no code reads as none', () {
      final note = account('Box', 'EUR');
      store.append(note, AccountKeys.currency, 'euro');
      expect(accounts.byNote(note)?.currency, isNull);
      expect(accounts.byNote(note)?.decimals, 2);
    });
  });

  group('Transactions', () {
    test('are added, changed, removed and brought back', () {
      final giro = account('Giro', 'EUR');
      final t = accounts.add(
        giro,
        date: Day(2026, 3, 2),
        amount: -1250,
        payee: '  Bakery ',
        category: 'Food',
        text: '',
      );
      expect(t.id, startsWith(TransactionKeys.prefix));
      expect(store.current(t.id, TransactionKeys.type), 'transaction');
      expect(
        (t.date, t.amount, t.payee, t.category, t.text),
        (Day(2026, 3, 2), -1250, 'Bakery', 'Food', null),
      );
      expect(accounts.balance(giro), -1250);
      expect(accounts.mayChangeTransaction(t.id), isTrue);

      final before = store.allEntries().length;
      accounts.editTransaction(
        t.id,
        date: Day(2026, 3, 2),
        amount: -1350,
        payee: 'Bakery',
        category: 'Food',
        text: 'Cake',
      );
      final written = store.allEntries().skip(before).toList();
      expect(
        [for (final e in written) e.field],
        [TransactionKeys.amount, TransactionKeys.text],
      );
      expect(accounts.balance(giro), -1350);

      accounts.trashTransaction(t.id);
      expect(accounts.transactions(giro), isEmpty);
      expect(accounts.balance(giro), 0);
      expect(accounts.mayChangeTransaction(t.id), isFalse);
      expect(() => accounts.trashTransaction(t.id), throwsArgumentError);
      accounts.restoreTransaction(t.id);
      expect([for (final x in accounts.transactions(giro)) x.id], [t.id]);
      expect(() => accounts.restoreTransaction(t.id), throwsArgumentError);
    });

    test('refuse what no app writes', () {
      final giro = account('Giro', 'EUR');
      final plain = notes.capture('Plain').id;
      Day day() => Day(2026, 1, 1);
      expect(
        () => accounts.add(plain, date: day(), amount: 1),
        throwsStateError,
      );
      expect(
        () => accounts.add(giro, date: day(), amount: 1000000000000001),
        throwsArgumentError,
      );
      expect(
        () => accounts.add(giro, date: day(), amount: 1, payee: 'a\nb'),
        throwsArgumentError,
      );
      notes.trash(giro);
      expect(accounts.mayAddTo(giro), isFalse);
      expect(
        () => accounts.add(giro, date: day(), amount: 1),
        throwsStateError,
      );
    });

    test('without a readable date and amount are not read', () {
      final giro = account('Giro', 'EUR');
      void raw(String id, String date, String amount) {
        store.append(id, TransactionKeys.type, 'transaction');
        store.append(id, TransactionKeys.note, giro);
        store.append(id, TransactionKeys.date, date);
        store.append(id, TransactionKeys.amount, amount);
      }

      raw('transaction:a', '2026-02-30', '100');
      raw('transaction:b', '2026-02-03', '+100');
      raw('transaction:c', '2026-02-03', '1.00');
      raw('transaction:d', '2026-02-03', '1000000000000001');
      raw('transaction:e', '2026-02-03', '100');
      expect(
        [for (final t in accounts.transactions(giro)) t.id],
        ['transaction:e'],
      );
      expect(accounts.balance(giro), 100);
    });

    test('list newest first: by date, then when written, then by id', () {
      final giro = account('Giro', 'EUR');
      final a = accounts.add(giro, date: Day(2026, 1, 5), amount: 1);
      final b = accounts.add(giro, date: Day(2026, 1, 9), amount: 2);
      final c = accounts.add(giro, date: Day(2026, 1, 5), amount: 3);
      // Two written at the same moment: the greater id first.
      final at = DateTime.utc(2027, 1, 1);
      for (final id in ['transaction:x1', 'transaction:x2']) {
        store.append(id, TransactionKeys.type, 'transaction', date: at);
        store.append(id, TransactionKeys.note, giro, date: at);
        store.append(id, TransactionKeys.date, '2026-01-05', date: at);
        store.append(id, TransactionKeys.amount, '4', date: at);
      }
      expect(
        [for (final t in accounts.transactions(giro)) t.id],
        [b.id, 'transaction:x2', 'transaction:x1', c.id, a.id],
      );
    });

    test('sum to a balance and months, transfers out of income and '
        'spending', () {
      final giro = account('Giro', 'EUR');
      void add(Day date, int amount, [String? category]) =>
          accounts.add(giro, date: date, amount: amount, category: category);
      add(Day(2026, 1, 1), 300000, 'Salary');
      add(Day(2026, 1, 3), -4520, 'Food');
      add(Day(2026, 1, 4), -1000, 'Food');
      add(Day(2026, 1, 5), -50000, AccountKeys.transferCategory);
      add(Day(2026, 1, 6), -700);
      add(Day(2026, 1, 7), 2000, '🍎');
      add(Day(2026, 1, 8), 100, 'Ａ');
      add(Day(2026, 2, 1), 10000, AccountKeys.transferCategory);
      add(Day(2026, 2, 2), -999, 'Food');
      expect(
        accounts.balance(giro),
        300000 - 4520 - 1000 - 50000 - 700 + 2000 + 100 + 10000 - 999,
      );
      final months = accounts.months(giro);
      expect([for (final m in months) m.month], ['2026-02', '2026-01']);
      final [feb, jan] = months;
      expect((feb.income, feb.spending), (0, -999));
      expect(feb.categories, {
        AccountKeys.transferCategory: 10000,
        'Food': -999,
      });
      expect((jan.income, jan.spending), (302100, -6220));
      // By the stored value in code-unit order, none first: the emoji
      // before U+FF21, as UTF-16 orders them.
      expect(jan.categories.keys, [
        '',
        'Food',
        'Salary',
        AccountKeys.transferCategory,
        '🍎',
        'Ａ',
      ]);
      expect(jan.categories[''], -700);
      expect(jan.categories['Food'], -5520);
      expect(
        [
          for (final m in accounts.months(
            giro,
            from: Day(2026, 1, 7),
            until: Day(2026, 2, 1),
          ))
            (m.month, m.income, m.categories.length),
        ],
        [('2026-02', 0, 1), ('2026-01', 2100, 2)],
      );
    });

    test('add up per currency over several Accounts', () {
      final giro = account('Giro', 'EUR');
      final savings = account('Savings', 'EUR');
      final franc = account('Franken', 'CHF');
      final odd = account('Odd', 'EUR');
      store.append(odd, AccountKeys.currency, '');
      final plain = notes.capture('Plain').id;
      final day = Day(2026, 1, 1);
      accounts.add(giro, date: day, amount: 1000);
      accounts.add(savings, date: day, amount: 500);
      accounts.add(franc, date: day, amount: 800);
      accounts.add(odd, date: day, amount: 7);
      notes.trash(savings);
      expect(accounts.accounts(), [giro, franc, odd]..sort());
      expect(
        [
          for (final t in accounts.totals([
            giro,
            savings,
            franc,
            odd,
            giro,
            plain,
          ]))
            (t.currency, t.balance),
        ],
        [('', 7), ('CHF', 800), ('EUR', 1500)],
      );
    });

    test('of one month add up per currency with the most spent on '
        '(obf-1283)', () {
      final giro = account('Giro', 'EUR');
      final cash = account('Cash', 'EUR');
      final franc = account('Franken', 'CHF');
      final plain = notes.capture('Plain').id;
      void add(String id, Day date, int amount, [String? category]) =>
          accounts.add(id, date: date, amount: amount, category: category);
      add(giro, Day(2026, 3, 1), 300000, 'Salary');
      add(giro, Day(2026, 3, 2), -4520, 'Food');
      add(cash, Day(2026, 3, 3), -1000, 'Food');
      add(giro, Day(2026, 3, 4), -50000, AccountKeys.transferCategory);
      add(cash, Day(2026, 3, 4), 50000, AccountKeys.transferCategory);
      add(giro, Day(2026, 3, 5), -9000);
      add(giro, Day(2026, 3, 6), -800, 'Rent');
      add(cash, Day(2026, 3, 7), -800, 'Bus');
      add(cash, Day(2026, 3, 8), -300, 'Toys');
      add(giro, Day(2026, 3, 9), 2000, 'Gifts');
      add(giro, Day(2026, 3, 31), -100, 'Gifts');
      // Other months count not.
      add(giro, Day(2026, 2, 28), -99999, 'Old');
      add(giro, Day(2026, 4, 1), -99999, 'New');
      final trashed = accounts.add(cash, date: Day(2026, 3, 9), amount: -7);
      accounts.trashTransaction(trashed.id);
      add(franc, Day(2026, 2, 1), -100, 'Food');
      final totals = accounts.monthTotals([
        giro,
        cash,
        giro,
        franc,
        plain,
      ], Day(2026, 3, 15));
      expect(
        [
          for (final t in totals)
            [
              t.currency,
              t.income,
              t.spending,
              t.left,
              for (final (category, sum) in t.mostSpent) '$category $sum',
            ],
        ],
        [
          ['CHF', 0, 0, 0],
          [
            'EUR',
            302000,
            -16520,
            285480,
            'Food -5520',
            'Bus -800',
            'Rent -800',
          ],
        ],
      );
    });
  });

  test('goes into a Pack with its currency, its Transactions staying home '
      '(obf-1363)', () {
    final area = Places(store).addArea('Money').id;
    final giro = account('Giro\nAt the bank', 'EUR', place: area);
    accounts.add(
      giro,
      date: Day(2026, 1, 1),
      amount: -7777,
      payee: 'Secret payee',
    );
    final pack = store.packOf(area);
    expect(pack.notes.single.kind, NoteKind.account);
    expect(pack.notes.single.account?.currency, 'EUR');
    expect(pack.notes.single.text, 'Giro\nAt the bank');
    final file = jsonDecode(utf8.decode(store.writePack(pack, pack.allKeys())));
    final payload = (file as Map<String, Object?>)['pack']! as String;
    expect(payload, contains('"account":{"currency":"EUR"}'));
    for (final leak in [
      '7777',
      'Secret payee',
      AccountKeys.currency,
      AccountKeys.mine,
      TransactionKeys.prefix,
    ]) {
      expect(payload, isNot(contains(leak)), reason: leak);
    }
  });

  test('two texts of one Transaction are a Conflict, picked like a '
      'text\'s', () {
    final phone = own.device(clock);
    final desk = own.device(clock);
    addTearDown(phone.close);
    addTearDown(desk.close);
    final giro = Notes(phone).capture('Giro').id;
    AccountNotes(phone).make(giro, 'EUR');
    final paid = AccountNotes(phone)
        .add(giro, date: Day(2026, 3, 2), amount: -350, text: 'Bread');
    own.exchange(phone, desk);
    void edit(Store store, String text) => AccountNotes(store).editTransaction(
      paid.id,
      date: paid.date,
      amount: paid.amount,
      text: text,
    );
    edit(phone, 'Rye bread');
    edit(desk, 'Spelt bread');
    own.exchange(phone, desk);
    final conflict = desk.conflicts().single;
    expect(conflict.entity, paid.id);
    expect(conflict.unit, NoteKeys.text);
    expect(conflict.type, TransactionKeys.typeTransaction);
    expect(conflict.resolvable, isTrue);
    expect(desk.mayResolve(paid.id, conflict.type), isTrue);
    final picked = conflict.versions.last.text.text;
    desk.resolveConflict(conflict, conflict.versions.last);
    own.exchange(phone, desk);
    expect(phone.conflicts(), isEmpty);
    expect(AccountNotes(phone).transactionById(paid.id)?.text, picked);
    expect(AccountNotes(desk).transactionById(paid.id)?.text, picked);
  });

  group('in a Shared Area', () {
    late Store ben;
    late String area;

    setUp(() {
      ben = device(clock, 'Ben');
      area = store.share(Places(store).addArea('Household').id);
      exchange(ben, store, inviting: Invite(area, role: AreaRole.member));
    });

    test('a Transaction lies in its Account\'s Area and is sealed so', () {
      final giro = account('Giro', 'EUR', place: area);
      final t = accounts.add(giro, date: Day(2026, 1, 1), amount: 1);
      expect(store.scopeOf(t.id), area);
      store.ensureAreaKeys();
      expect(store.sealingKey(t.id)?.scope, area);
    });

    test('anyone adds; only its author or a Manager changes one', () {
      final giro = account('Giro', 'EUR', place: area);
      final own = accounts.add(giro, date: Day(2026, 1, 1), amount: -100);
      exchange(ben, store);
      final his = AccountNotes(ben);
      expect(his.mayAddTo(giro), isTrue);
      expect(his.mayChangeTransaction(own.id), isFalse);
      expect(() => his.trashTransaction(own.id), throwsStateError);
      final added = his.add(giro, date: Day(2026, 1, 2), amount: -50);
      expect(his.mayChangeTransaction(added.id), isTrue);
      // Nor does he pick a version of a Conflict on hers.
      const type = TransactionKeys.typeTransaction;
      expect(ben.mayResolve(own.id, type), isFalse);
      expect(ben.mayResolve(added.id, type), isTrue);
      // As a modified app would.
      final forged = ben.append(own.id, TransactionKeys.amount, '-1');
      exchange(ben, store);
      expect(store.allEntries().map((e) => e.id), contains(forged.id));
      expect(accounts.transactionById(own.id)?.amount, -100);
      expect(accounts.balance(giro), -150);
      // A Manager changes everyone's.
      expect(accounts.mayChangeTransaction(added.id), isTrue);
    });

    test('Transactions written before the Account was filed in go along', () {
      final giro = account('Giro', 'EUR');
      final t = accounts.add(giro, date: Day(2026, 1, 1), amount: 42);
      // Written in the Area since, so Ben's vector passes the entry.
      notes.capture('Milk', place: area);
      exchange(ben, store);
      expect(AccountNotes(ben).transactionById(t.id), isNull);
      notes.file(giro, area);
      exchange(ben, store);
      expect(AccountNotes(ben).balance(giro), 42);
    });
  });

  group('Ask', () {
    test('reads an Account and its Transactions with their sums', () {
      final giro = account('Giro\nThe current account', 'EUR');
      accounts.add(
        giro,
        date: Day(2026, 1, 3),
        amount: -4520,
        payee: 'Market',
        category: 'Food',
      );
      accounts.add(
        giro,
        date: Day(2026, 1, 5),
        amount: -50000,
        category: AccountKeys.transferCategory,
      );
      accounts.add(giro, date: Day(2026, 1, 1), amount: 300000);
      final note = readNote(store, giro);
      expect(note['kind'], 'account');
      expect(note['account'], {
        'balance': '2454.80',
        'bic': null,
        'card': null,
        'currency': 'EUR',
        'holder': null,
        'iban': null,
        'ibanValid': null,
        'mine': true,
        'transactions': 3,
      });
      final out = store.askTool('read_transactions', {
        'note': giro,
        'from': '2026-01-02',
      }, utc);
      expect(out.isError, isFalse, reason: out.text);
      final read = jsonDecode(out.text) as Map<String, Object?>;
      expect(read['found'], 2);
      expect(read['balance'], '2454.80');
      expect(read['months'], [
        {
          'categories': [
            {'category': 'Food', 'sum': '-45.20', 'transfer': false},
            {'category': null, 'sum': '-500.00', 'transfer': true},
          ],
          'income': '0.00',
          'month': '2026-01',
          'spending': '-45.20',
        },
      ]);
      final [transfer, food] = read['transactions'] as List<Object?>;
      expect((transfer as Map)['transfer'], isTrue);
      expect(transfer['category'], isNull);
      expect((food as Map)['amount'], '-45.20');
      expect(food['payee'], 'Market');
      expect(readNote(store, notes.capture('Plain').id)['account'], isNull);
    });

    test('never reads an Account Hidden from AI', () {
      final giro = account('Giro', 'EUR');
      final t = accounts.add(giro, date: Day(2026, 1, 1), amount: 1);
      store.setHiddenFromAi(giro, true);
      expect(store.forAi(() => store.currentFields(t.id)), isEmpty);
      expect(store.forAi(() => accounts.transactionById(t.id)), isNull);
      expect(
        store.askTool('read_transactions', {'note': giro}, utc).isError,
        isTrue,
      );
      expect(store.askTool('read_note', {'id': giro}, utc).isError, isTrue);
    });
  });
}
