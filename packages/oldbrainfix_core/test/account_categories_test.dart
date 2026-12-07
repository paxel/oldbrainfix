import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;
import 'shared_areas_test.dart' show exchange, ticking;

void main() {
  late DateTime Function() clock;
  late Store ann;
  late AccountCategories categories;

  setUp(() {
    clock = ticking();
    ann = device(clock, 'Ann');
    categories = AccountCategories(ann);
  });

  const german = {
    AccountKeys.transferCategory: 'Umbuchung',
    AccountCategoryKeys.food: 'Lebensmittel',
  };

  List<String> values() => [for (final c in categories.categories()) c.value];

  String? stored() =>
      ann.current(PersonSettingKeys.entity, AccountCategoryKeys.categories);

  int written() => ann.allEntries().length;

  group('the list', () {
    test('is the starter set until changed, and writes nothing', () {
      expect(values(), AccountCategoryKeys.starters);
      expect(categories.categories().every((c) => c.name == null), isTrue);
      expect(stored(), isNull);
      expect(categories.nameOf(AccountCategoryKeys.food), 'Food');
      expect(
        categories.nameOf(AccountCategoryKeys.food, shown: german),
        'Lebensmittel',
      );
      // A built-in value the app holds no word for shows in English.
      expect(
        categories.nameOf(AccountCategoryKeys.rent, shown: german),
        'Rent',
      );
      expect(categories.nameOf(AccountKeys.transferCategory), 'Transfer');
      // A value of nobody's list shows as it is.
      expect(categories.nameOf('Pets', shown: german), 'Pets');
      expect(categories.nameOf('oldbrainfix.unknown'), 'oldbrainfix.unknown');
    });

    test('reads what no app writes as the starter set or skips it', () {
      for (final value in ['', 'x', '{"value":"a"}', '7', 'null', '"[]"']) {
        expect(AccountCategories.listOf(value), [
          for (final v in AccountCategoryKeys.starters) AccountCategory(v),
        ], reason: value);
      }
      expect(AccountCategories.listOf('[]'), isEmpty);
      expect(
        AccountCategories.listOf(
          '[1,"Pets",null,[],{},{"value":""},{"value":"  "},{"value":7},'
          '{"value":"a\\nb"},{"value":"a\\rb"},'
          '{"value":"oldbrainfix.transfer"},{"value":"Pets","name":"Animals"},'
          '{"value":"Pets","name":"Twice"},{"name":"No value"},'
          '{"value":"Car","name":""},{"value":"Bike","name":7},'
          '{"value":"Boat","name":"x\\ny"},{"value":" Sea ","name":" Ship "}]',
        ),
        const [
          AccountCategory('Pets', name: 'Animals'),
          AccountCategory('Car'),
          AccountCategory('Bike'),
          AccountCategory('Boat'),
          AccountCategory(' Sea ', name: ' Ship '),
        ],
      );
    });

    test('emptied stays empty', () {
      for (final value in AccountCategoryKeys.starters) {
        categories.removeCategory(value);
      }
      expect(values(), isEmpty);
      expect(stored(), '[]');
    });
  });

  group('Add', () {
    test('appends the name as typed, written compactly', () {
      categories.addCategory(' Pets ');
      expect(values(), [...AccountCategoryKeys.starters, 'Pets']);
      expect(
        stored(),
        '[{"value":"oldbrainfix.income"},{"value":"oldbrainfix.rent"},'
        '{"value":"oldbrainfix.food"},{"value":"oldbrainfix.transport"},'
        '{"value":"oldbrainfix.health"},{"value":"oldbrainfix.insurance"},'
        '{"value":"oldbrainfix.leisure"},{"value":"oldbrainfix.shopping"},'
        '{"value":"Pets"}]',
      );
    });

    test('is refused for a name taken, empty, of two lines or built in', () {
      categories.addCategory('Pets');
      final before = written();
      for (final name in [
        '',
        '   ',
        'Two\nlines',
        'Two\rlines',
        'oldbrainfix.cats',
        'PETS',
        ' food ',
        'TRANSFER ',
        'transfer',
      ]) {
        expect(categories.mayAdd(name), isFalse, reason: name);
        expect(
          () => categories.addCategory(name),
          throwsArgumentError,
          reason: name,
        );
      }
      expect(written(), before);
      // Against the names the app shows: in German "Transfer" is free,
      // "Lebensmittel" taken.
      expect(categories.mayAdd('Transfer', shown: german), isTrue);
      expect(categories.mayAdd('lebensmittel', shown: german), isFalse);
      expect(categories.mayAdd('Umbuchung', shown: german), isFalse);
      expect(categories.mayAdd('Food', shown: german), isTrue);
    });

    test('is refused for a value the list holds under another name', () {
      categories
        ..addCategory('Pets')
        ..renameCategory('Pets', 'Animals');
      expect(categories.mayAdd('Pets'), isFalse);
      expect(categories.mayAdd('pets'), isTrue);
    });
  });

  group('Rename', () {
    test('names a value; Transactions keep it, and show the new name', () {
      final account = Notes(ann).capture('Giro').id;
      final accounts = AccountNotes(ann)..make(account, 'EUR');
      final bread = accounts.add(
        account,
        date: Day(2026, 1, 1),
        amount: -350,
        category: AccountCategoryKeys.food,
      );
      categories.renameCategory(AccountCategoryKeys.food, ' Groceries ');
      expect(
        categories.categories()[2],
        const AccountCategory(AccountCategoryKeys.food, name: 'Groceries'),
      );
      expect(
        stored(),
        contains('{"name":"Groceries","value":"oldbrainfix.food"}'),
      );
      expect(
        accounts.transactionById(bread.id)?.category,
        AccountCategoryKeys.food,
      );
      expect(categories.nameOf(AccountCategoryKeys.food), 'Groceries');
      expect(
        categories.nameOf(AccountCategoryKeys.food, shown: german),
        'Groceries',
      );
    });

    test('to the name shown writes nothing; back takes the name off', () {
      categories.renameCategory(AccountCategoryKeys.food, 'Groceries');
      final before = written();
      categories.renameCategory(AccountCategoryKeys.food, ' Groceries');
      expect(written(), before);
      categories.renameCategory(AccountCategoryKeys.food, 'Food');
      expect(categories.categories()[2].name, isNull);
      expect(stored(), contains('{"value":"oldbrainfix.food"}'));
      // The starter set's name in the app's language is no name either.
      categories.renameCategory(
        AccountCategoryKeys.food,
        'Lebensmittel',
        shown: german,
      );
      expect(categories.categories()[2].name, isNull);
      // Renaming a built-in value to its own word, unrenamed, writes
      // nothing at all.
      final once = written();
      categories.renameCategory(AccountCategoryKeys.rent, 'Rent');
      expect(written(), once);
      categories
        ..addCategory('Pets')
        ..renameCategory('Pets', 'Animals')
        ..renameCategory('Pets', 'Pets');
      expect(categories.categories().last, const AccountCategory('Pets'));
      // Another case of its own name is a new name.
      categories.renameCategory('Pets', 'pets');
      expect(categories.nameOf('Pets'), 'pets');
    });

    test('is refused against the other names, and for "Transfer"', () {
      final before = written();
      for (final name in ['rent', 'Transfer', '', 'a\nb', 'oldbrainfix.x']) {
        expect(
          categories.mayRename(AccountCategoryKeys.food, name),
          isFalse,
          reason: name,
        );
        expect(
          () => categories.renameCategory(AccountCategoryKeys.food, name),
          throwsArgumentError,
          reason: name,
        );
      }
      expect(
        () => categories.renameCategory(AccountKeys.transferCategory, 'Moved'),
        throwsArgumentError,
      );
      expect(
        () => categories.renameCategory('Pets', 'Animals'),
        throwsArgumentError,
      );
      expect(written(), before);
    });
  });

  group('Remove', () {
    test('takes the value out with its payee rules, in one batch', () {
      categories
        ..rememberCategory(payee: 'Bakery', category: 'Food')
        ..rememberCategory(payee: 'Market', category: 'food')
        ..rememberCategory(payee: 'Bus', category: 'Transport');
      final before = written();
      categories.removeCategory(AccountCategoryKeys.food);
      expect(written(), before + 3);
      expect(values(), isNot(contains(AccountCategoryKeys.food)));
      expect(categories.payeeRules(), const [
        PayeeRule('bus', AccountCategoryKeys.transport),
      ]);
      expect(categories.categoryForPayee('Bakery'), isNull);
      // Its Transactions show it by the app's word still.
      expect(categories.nameOf(AccountCategoryKeys.food), 'Food');
      // Nothing for a value the list does not hold.
      categories.removeCategory(AccountCategoryKeys.food);
      categories.removeCategory(AccountKeys.transferCategory);
      expect(written(), before + 3);
    });

    test('a removed category shows by its value as first typed', () {
      categories
        ..addCategory('Pets')
        ..renameCategory('Pets', 'Animals')
        ..removeCategory('Pets');
      expect(categories.nameOf('Pets'), 'Pets');
    });
  });

  group('what a Transaction\'s form types', () {
    test('turns into a value', () {
      categories
        ..addCategory('Pets')
        ..renameCategory('Pets', 'Animals')
        ..renameCategory(AccountCategoryKeys.rent, 'Housing');
      expect(categories.categoryValue('  '), isNull);
      expect(
        categories.categoryValue(' transfer '),
        AccountKeys.transferCategory,
      );
      expect(
        categories.categoryValue('oldbrainfix.transfer'),
        AccountKeys.transferCategory,
      );
      expect(
        categories.categoryValue('umbuchung', shown: german),
        AccountKeys.transferCategory,
      );
      expect(categories.categoryValue('Transfer', shown: german), 'Transfer');
      expect(categories.categoryValue('FOOD'), AccountCategoryKeys.food);
      expect(
        categories.categoryValue('lebensmittel', shown: german),
        AccountCategoryKeys.food,
      );
      expect(categories.categoryValue('animals'), 'Pets');
      expect(categories.categoryValue('Housing'), AccountCategoryKeys.rent);
      expect(categories.categoryValue('Rent'), 'Rent');
      expect(categories.categoryValue(' Pets '), 'Pets');
      expect(categories.categoryValue(' Garden '), 'Garden');
    });

    test('on Save adds a new category and learns the payee\'s rule', () {
      categories.rememberCategory(payee: 'REWE ', category: ' Garden ');
      expect(values().last, 'Garden');
      expect(categories.payeeRules(), const [PayeeRule('rewe', 'Garden')]);
      expect(categories.categoryForPayee('Rewe'), 'Garden');
      expect(categories.categoryForPayee(' rewe'), 'Garden');
      final before = written();
      categories.rememberCategory(payee: 'Rewe', category: 'garden');
      expect(written(), before);
      categories.rememberCategory(payee: 'rewe', category: 'Food');
      expect(categories.categoryForPayee('REWE'), AccountCategoryKeys.food);
      expect(written(), before + 1);
      // Without a category, the rule stays; without a payee, none.
      categories
        ..rememberCategory(payee: 'Rewe', category: ' ')
        ..rememberCategory(payee: 'Rewe')
        ..rememberCategory(category: 'Garden');
      expect(written(), before + 1);
      expect(categories.categoryForPayee('Rewe'), AccountCategoryKeys.food);
      // "Transfer" is learnt too, and never added to the list.
      categories.rememberCategory(payee: 'Savings', category: 'Transfer');
      expect(
        categories.categoryForPayee('savings'),
        AccountKeys.transferCategory,
      );
      expect(values(), isNot(contains(AccountKeys.transferCategory)));
      // What Add refuses is not added, and the rule is learnt still.
      categories.rememberCategory(payee: 'Odd', category: 'oldbrainfix.x');
      expect(values(), isNot(contains('oldbrainfix.x')));
      expect(categories.categoryForPayee('odd'), 'oldbrainfix.x');
      expect(
        () => categories.rememberCategory(payee: 'a\nb', category: 'Food'),
        throwsArgumentError,
      );
    });

    test('a rule is removed; the same again writes nothing', () {
      categories.rememberCategory(payee: 'Bakery', category: 'Food');
      categories.removePayeeRule(' BAKERY');
      expect(categories.payeeRules(), isEmpty);
      final before = written();
      categories.removePayeeRule('Bakery');
      expect(written(), before);
      expect(() => categories.removePayeeRule('  '), throwsArgumentError);
    });

    test(
      'rules read in code-unit order, keys as written, empty ones left out',
      () {
        for (final payee in ['zoo', 'Äpfel', 'apple', '😀 cafe', 'b']) {
          categories.setPayeeRule(payee, 'Food');
        }
        for (final (key, value) in [
          ('Upper', 'Food'),
          (' padded', 'Food'),
          ('', 'Food'),
          ('empty', ''),
          ('blank', '  '),
          ('lines', 'a\nb'),
          ('gone', null),
        ]) {
          ann.append(
            PersonSettingKeys.entity,
            AccountCategoryKeys.payeeRule(key),
            value,
          );
        }
        expect(
          [for (final r in categories.payeeRules()) r.payee],
          [' padded', 'Upper', 'apple', 'b', 'zoo', 'äpfel', '😀 cafe'],
        );
        expect(categories.categoryForPayee('lines'), isNull);
        expect(categories.categoryForPayee('blank'), isNull);
      },
    );
  });

  group('between Devices', () {
    test("they travel between one's own Devices", () {
      final desk = device(clock, 'Ann at the desk');
      exchange(desk, ann);
      categories
        ..addCategory('Pets')
        ..rememberCategory(payee: 'Vet', category: 'Pets');
      exchange(desk, ann);
      final there = AccountCategories(desk);
      expect(there.categories(), categories.categories());
      expect(there.categoryForPayee('VET'), 'Pets');
      // Payees learnt apart are both kept; the list, the later one.
      there
        ..rememberCategory(payee: 'Bus', category: 'Transport')
        ..renameCategory('Pets', 'Animals');
      categories.rememberCategory(payee: 'Bakery', category: 'Food');
      exchange(desk, ann);
      expect(
        [for (final r in categories.payeeRules()) r.payee],
        ['bakery', 'bus', 'vet'],
      );
      expect(categories.nameOf('Pets'), 'Animals');
    });

    test("what another person's Device wrote counts for nothing", () {
      final ben = device(clock, 'Ben');
      final area = ann.share(Places(ann).addArea('Household').id);
      exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
      categories.rememberCategory(payee: 'Bakery', category: 'Food');
      exchange(ben, ann);
      expect(ben.loggedHistory(PersonSettingKeys.entity), isEmpty);
      // As a modified app would, later than Ann's: Ben slips a list and
      // rules into Ann's log.
      final forged = [
        ben.append(
          PersonSettingKeys.entity,
          AccountCategoryKeys.categories,
          '[{"value":"Bens"}]',
        ),
        ben.append(
          PersonSettingKeys.entity,
          AccountCategoryKeys.payeeRule('bakery'),
          'Bens',
        ),
        ben.append(
          PersonSettingKeys.entity,
          AccountCategoryKeys.payeeRule('shop'),
          'Bens',
        ),
      ];
      ann.applyEntries(forged, verifiedDevice: ben.deviceId);
      expect(
        ann.allEntries().map((e) => e.id),
        containsAll(forged.map((e) => e.id)),
      );
      expect(values(), AccountCategoryKeys.starters);
      expect(categories.categoryForPayee('Bakery'), AccountCategoryKeys.food);
      expect(categories.categoryForPayee('Shop'), isNull);
      expect(categories.payeeRules(), const [
        PayeeRule('bakery', AccountCategoryKeys.food),
      ]);
    });
  });
}
