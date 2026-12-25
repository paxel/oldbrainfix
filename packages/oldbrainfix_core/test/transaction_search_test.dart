import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// The wall clock of these tests: UTC.
DateTime _utc(DateTime t) => t;

/// What every comparison of the index with reading every Note searches
/// for (obf-1362): a payee, a text, a reference, a detail's value and its
/// name, short and folded queries, and one no Transaction holds.
const _queries = [
  'müller',
  'MULLER',
  'brötchen',
  'bread-7',
  'mandate-0815',
  '0815',
  'mandatsreferenz',
  'iban',
  'DE89',
  'kiosk',
  'zeitung',
  'e',
  'ex',
  'nothing at all',
];

/// A Transaction's payee, text, reference and the values of its bank
/// details finding its Account (obf-1362, ADR 0090), the search inside
/// an Account, and what the AI's searches read of them.
void main() {
  late Store store;
  late Notes notes;
  late AccountNotes accounts;
  late AccountStatements statements;
  late String giro;
  late String bakery;
  late AccountTransaction kiosk;

  setUp(() {
    var now = DateTime.utc(2026, 3, 1, 10);
    store = Store.inMemory(
      clock: () => now = now.add(const Duration(seconds: 1)),
    );
    notes = Notes(store);
    accounts = AccountNotes(store);
    statements = AccountStatements(store);
    giro = notes.capture('Giro').id;
    accounts.make(giro, 'EUR');
    bakery = statements
        .importRows(
          giro,
          StatementRows(
            kind: StatementKind.csv,
            rows: [
              StatementRow(
                date: Day(2026, 3, 2),
                amount: -4250,
                payee: 'Bäckerei Müller',
                text: 'Brötchen',
                reference: 'E2E-BREAD-7',
                details: const [
                  ('IBAN', 'DE89370400440532013000'),
                  ('Mandatsreferenz', 'MANDATE-0815'),
                ],
              ),
            ],
          ),
        )
        .added
        .single;
    kiosk = accounts.add(
      giro,
      date: Day(2026, 3, 3),
      amount: -200,
      payee: 'Kiosk',
      text: 'Zeitung',
    );
  });
  tearDown(() => store.close());

  List<String> found(Search search, String query) => [
    for (final n in search.notes(query)) n.id,
  ];

  /// Every query found with the index as without it, the bank details
  /// read or not.
  void same(String reason) {
    for (final details in [true, false]) {
      for (final query in _queries) {
        expect(
          found(Search(store, bankDetails: details), query),
          found(Search.scanning(store, bankDetails: details), query),
          reason: '$reason: "$query", details $details',
        );
      }
    }
  }

  group('Search', () {
    test('a payee, a text, a reference and a detail value find the '
        'Account, a detail name does not', () {
      for (final search in [Search(store), Search.scanning(store)]) {
        expect(found(search, 'MULLER'), [giro]);
        expect(found(search, 'brotchen'), [giro]);
        expect(found(search, 'bread-7'), [giro]);
        expect(found(search, 'mandate-0815'), [giro]);
        expect(found(search, 'DE8937'), [giro]);
        expect(found(search, 'mandatsreferenz'), isEmpty);
        expect(found(search, 'iban'), isEmpty);
      }
      same('imported');
    });

    test('a removed Transaction is not read, a restored one again', () {
      accounts.trashTransaction(kiosk.id);
      for (final search in [Search(store), Search.scanning(store)]) {
        expect(found(search, 'kiosk'), isEmpty);
        expect(found(search, 'müller'), [giro]);
      }
      same('removed');
      accounts.restoreTransaction(kiosk.id);
      expect(found(Search(store), 'kiosk'), [giro]);
      same('restored');
    });

    test('an Account not Mine is found too', () {
      final held = notes.capture('Anna savings').id;
      accounts.make(held, 'EUR');
      accounts.setMine(held, false);
      accounts.add(held, date: Day(2026, 3, 4), amount: 900, payee: 'Oma');
      for (final search in [Search(store), Search.scanning(store)]) {
        expect(found(search, 'oma'), [held]);
      }
      same('not Mine');
    });

    test('without the bank details, payee and text still find it, the '
        'reference not', () {
      for (final search in [
        Search(store, bankDetails: false),
        Search.scanning(store, bankDetails: false),
      ]) {
        expect(found(search, 'mandate-0815'), isEmpty);
        expect(found(search, 'DE8937'), isEmpty);
        expect(found(search, 'müller'), [giro]);
        expect(found(search, 'zeitung'), [giro]);
        expect(found(search, 'bread-7'), isEmpty);
      }
    });

    test('a Transaction added, edited and removed after the index was '
        'built is found as it is now', () {
      same('built');
      expect(found(Search(store), 'kranz'), isEmpty);
      final cafe = accounts.add(
        giro,
        date: Day(2026, 3, 5),
        amount: -250,
        payee: 'Café Kranz',
      );
      expect(found(Search(store), 'kranz'), [giro]);
      same('added');
      accounts.editTransaction(
        cafe.id,
        date: Day(2026, 3, 5),
        amount: -250,
        payee: 'Bistro',
        text: 'Lunch',
      );
      expect(found(Search(store), 'kranz'), isEmpty);
      expect(found(Search(store), 'lunch'), [giro]);
      same('edited');
      accounts.trashTransaction(cafe.id);
      expect(found(Search(store), 'bistro'), isEmpty);
      same('removed');
    });

    test('an index of the version before is built anew', () {
      same('built');
      // An index as version 6 left it: no row of a Transaction's payee,
      // reference or details, its text read as a Note's.
      store.database.execute(
        "DELETE FROM search_texts WHERE entity LIKE 'transaction:%'",
      );
      store.database.execute(
        "UPDATE search_state SET value = 6 WHERE key = 'version'",
      );
      expect(found(Search(store), 'mandate-0815'), [giro]);
      expect(
        store.database
            .select("SELECT value FROM search_state WHERE key = 'version'")
            .single['value'],
        7,
      );
      same('built anew');
    });

    test("a Transaction's text that reads as a formatted one is held as "
        'it is', () {
      accounts.add(
        giro,
        date: Day(2026, 3, 6),
        amount: -100,
        text: '{"format":"markdown","text":"**Tip**"}',
      );
      for (final search in [Search(store), Search.scanning(store)]) {
        expect(found(search, '"format"'), [giro]);
      }
    });
  });

  group('transactionsMatching', () {
    List<String> matching(
      String query, {
      Map<String, String> shown = const {},
      bool bankDetails = true,
    }) => [
      for (final t in accounts.transactionsMatching(
        giro,
        query,
        shown: shown,
        bankDetails: bankDetails,
      ))
        t.id,
    ];

    test('every word, each in any of the texts', () {
      expect(matching('müller 0815'), [bakery]);
      expect(matching('BROTCHEN  bread-7'), [bakery]);
      expect(matching('müller zeitung'), isEmpty);
      expect(matching('kiosk'), [kiosk.id]);
      expect(matching('mandatsreferenz'), isEmpty);
    });

    test('the bank details only while they are read', () {
      expect(matching('0815', bankDetails: false), isEmpty);
      expect(matching('bread-7', bankDetails: false), isEmpty);
      expect(matching('bread-7'), [bakery]);
    });

    test('the category by the name shown', () {
      final food = accounts.add(
        giro,
        date: Day(2026, 3, 1),
        amount: -999,
        category: AccountCategoryKeys.food,
      );
      final pets = accounts.add(
        giro,
        date: Day(2026, 3, 1),
        amount: -1500,
        category: 'Pets',
      );
      expect(matching('food'), [food.id]);
      expect(matching('pets'), [pets.id]);
      const german = {AccountCategoryKeys.food: 'Lebensmittel'};
      expect(matching('lebensmittel', shown: german), [food.id]);
      expect(matching('food', shown: german), isEmpty);
      AccountCategories(store).renameCategory(AccountCategoryKeys.food, 'Eat');
      expect(matching('eat'), [food.id]);
    });

    test('the amount with either decimal sign', () {
      expect(matching('42,50'), [bakery]);
      expect(matching('42.50'), [bakery]);
      expect(matching('-42.5'), [bakery]);
      expect(matching('2.00'), [kiosk.id]);
      expect(matching('42;50'), isEmpty);
    });

    test('a blank query gives them all in the order of the list, an '
        'accent alone none', () {
      final all = [for (final t in accounts.transactions(giro)) t.id];
      expect(all, [kiosk.id, bakery]);
      expect(matching(''), all);
      expect(matching(' \t '), all);
      expect(matching('\u0301'), isEmpty);
      expect(matching('e'), all);
    });
  });

  group('the AI', () {
    Map<String, Object?> tool(String name, Object? args) {
      final out = store.askTool(name, args, _utc);
      expect(out.isError, isFalse, reason: out.text);
      return jsonDecode(out.text) as Map<String, Object?>;
    }

    Object? findNotes(List<String> words) =>
        tool('find_notes', {'words': words})['found'];

    Object? transactionsFound(String search) =>
        tool('read_transactions', {'note': giro, 'search': search})['found'];

    test('find_notes reads the bank details only while it may', () {
      expect(findNotes(['mandate-0815']), 0);
      expect(findNotes(['müller']), 1);
      expect(findNotes(['bread-7']), 0);
      statements.setAiReadsDetails(true);
      expect(findNotes(['mandate-0815']), 1);
      expect(findNotes(['bread-7']), 1);
      statements.setAiReadsDetails(false);
      expect(findNotes(['mandate-0815']), 0);
    });

    test('read_transactions searches, the bank details only while it '
        'may', () {
      expect(transactionsFound(''), 2);
      expect(transactionsFound('müller'), 1);
      expect(transactionsFound('42.50'), 1);
      expect(transactionsFound('mandate-0815'), 0);
      statements.setAiReadsDetails(true);
      expect(transactionsFound('mandate-0815'), 1);
      final read = tool('read_transactions', {
        'note': giro,
        'search': 'zeitung',
      });
      expect(read['balance'], '-44.50');
      expect((read['months'] as List<Object?>).single, {
        'categories': [
          {'category': null, 'sum': '-2.00', 'transfer': false},
        ],
        'income': '0.00',
        'month': '2026-03',
        'spending': '-2.00',
      });
    });

    test('an Account Hidden from AI is found by nothing', () {
      statements.setAiReadsDetails(true);
      store.setHiddenFromAi(giro, true);
      expect(findNotes(['müller']), 0);
      expect(findNotes(['mandate-0815']), 0);
      final out = store.askTool('read_transactions', {
        'note': giro,
        'search': 'müller',
      }, _utc);
      expect(out.isError, isTrue);
      expect(found(Search(store), 'müller'), [giro]);
    });
  });
}
