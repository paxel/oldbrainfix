import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'conflicts_test.dart' as own show device, exchange;
import 'people_test.dart' show device;
import 'shared_areas_test.dart' show exchange;

/// A clock that moves one second per read from where it is set.
class _Clock {
  DateTime now;

  _Clock(this.now);

  DateTime call() => now = now.add(const Duration(seconds: 1));

  /// The next read is [at].
  void set(DateTime at) => now = at.subtract(const Duration(seconds: 1));
}

/// The wall clock an hour ahead of UTC, as in Central Europe's winter.
DateTime _wall(DateTime utc) => utc.add(const Duration(hours: 1));

void main() {
  late _Clock clock;
  late Store ann;

  setUp(() {
    // A Thursday.
    clock = _Clock(DateTime.utc(2026, 3, 5, 10));
    ann = device(clock.call, 'Ann');
  });

  /// A Shopping List made from a new Note with [text]; returns the Note.
  /// With [weekly] each of its Lines comes back a week after its check.
  String shopping(
    Store store,
    String text, {
    String? place,
    bool weekly = false,
  }) {
    final id = Notes(store).capture(text, place: place).id;
    final lists = ShoppingLists(store);
    lists.make(id);
    if (weekly) {
      for (final line in lists.byNote(id, _wall)!.lines) {
        lists.setReappear(line.id, Reappear.after(1, ReappearUnit.week));
      }
    }
    return id;
  }

  /// The Lines of the Shopping List of [note] as they show: `~text` for
  /// a struck one.
  List<String> shown(Store store, String note) => [
    for (final l
        in ShoppingLists(store).byNote(note, _wall)?.lines ??
            const <ShoppingLine>[])
      '${l.struck ? '~' : ''}${l.text}',
  ];

  ShoppingLine lineOf(Store store, String note, String text) =>
      ShoppingLists(store)
          .byNote(note, _wall)!
          .lines
          .firstWhere((l) => l.text == text);

  String idOf(Store store, String note, String text) =>
      lineOf(store, note, text).id;

  group('making one', () {
    test('the first line stays, the others become Lines in their order, '
        'indented or not, each Once, a marked one checked and so gone '
        '(obf-1356)', () {
      final note = Notes(ann)
          .capture('Groceries\r\nMilk\n  Eggs\n\tTea\n\n✓ Bread\r   \nApples');
      final lists = ShoppingLists(ann);
      expect(lists.mayMake(note.id), isTrue);
      lists.make(note.id);
      expect(Notes(ann).byId(note.id)!.text, 'Groceries');
      expect(Notes(ann).byId(note.id)!.isUnsorted, isFalse);
      expect(shown(ann, note.id), ['Milk', 'Eggs', 'Tea', 'Apples']);
      final list = lists.byNote(note.id, _wall)!;
      expect(list.count, 4);
      expect(list.openCount, 4);
      expect(list.struckCount, 0);
      expect([for (final l in list.gone) l.text], ['Bread']);
      expect([...list.lines, ...list.gone].map((l) => l.reappear).toSet(), {
        Reappear.once,
      });
      for (final l in [...list.lines, ...list.gone]) {
        expect(ann.current(l.id, ShoppingKeys.reappear), 'once');
        expect(ann.current(l.id, ChecklistKeys.indent), isNull);
      }
      expect(lists.isShoppingList(note.id), isTrue);
      expect(Checklists(ann).byNote(note.id), isNull);
      expect(lists.mayMake(note.id), isFalse, reason: 'one already');
      expect(() => lists.make(note.id), throwsStateError);
    });

    test('from a formatted text, the marks of items and quotes go', () {
      final note = Notes(ann)
          .capture(
            '**Groceries**\n- Milk\n  * Eggs\n+ ✓ Bread\n12. Tea\n> Apples',
            format: TextFormats.markdown,
          )
          .id;
      ShoppingLists(ann).make(note);
      expect(Notes(ann).byId(note)!.text, '**Groceries**');
      // Bread, marked, is checked and so gone (obf-1356).
      expect(shown(ann, note), ['Milk', 'Eggs', 'Tea', 'Apples']);
      // A plain text keeps them as written.
      expect(shown(ann, shopping(ann, 'Shop\n- Milk')), ['- Milk']);
    });

    group('from typed text (#309)', () {
      String typed(String text, {String format = TextFormats.plain}) {
        final id = Notes(ann).capture(text, format: format).id;
        ShoppingLists(ann).makeFromText(id);
        return id;
      }

      String name(String note) => Notes(ann).byId(note)!.text;

      test('every line becomes a Line, and the list has no Name', () {
        final note = typed('Milk\n  Eggs\n\n✓ Bread\nTea');
        // Bread, marked, is checked and so gone (obf-1356).
        expect(shown(ann, note), ['Milk', 'Eggs', 'Tea']);
        expect(name(note), '');
        expect(Notes(ann).byId(note)!.isUnsorted, isFalse);
        expect(ShoppingLists(ann).isShoppingList(note), isTrue);
      });

      test('a Markdown heading is the Name without its marks, a line '
          'ending in ":" as it is', () {
        final weekly = typed('## Weekly\n- Milk', format: TextFormats.markdown);
        expect(name(weekly), 'Weekly');
        expect(shown(ann, weekly), ['Milk']);
        final shop = typed('Shopping:\nMilk\nEggs');
        expect(name(shop), 'Shopping:');
        expect(shown(ann, shop), ['Milk', 'Eggs']);
      });

      test('a blank first line leaves the Name empty', () {
        final note = typed('  \nMilk');
        expect(name(note), '');
        expect(shown(ann, note), ['Milk']);
      });

      test('the name typed for a new list stays its Name', () {
        final note = shopping(ann, 'Groceries');
        expect(name(note), 'Groceries');
        expect(shown(ann, note), isEmpty);
      });
    });

    test('a Note is at most one of a Tally, a Checklist and a Shopping '
        'List', () {
      final lists = ShoppingLists(ann);
      final gym = Notes(ann).capture('Gym\nPush-ups').id;
      Tallies(ann).addField(gym, name: 'Push-ups');
      expect(lists.mayMake(gym), isFalse);
      expect(() => lists.make(gym), throwsStateError);
      final packing = Notes(ann).capture('Packing\nSocks').id;
      Checklists(ann).make(packing);
      expect(lists.mayMake(packing), isFalse);
      expect(lists.byNote(packing, _wall), isNull);
      final shop = shopping(ann, 'Shop\nMilk');
      expect(Checklists(ann).mayMake(shop), isFalse);
      expect(() => Checklists(ann).make(shop), throwsStateError);
      expect(Checklists(ann).byNote(shop), isNull);
      expect(() => Checklists(ann).add(shop, 'Tea'), throwsArgumentError);
      expect(() => Tallies(ann).addField(shop, name: 'Milk'), throwsStateError);
      // Made one on two Devices apart: the Tally wins.
      final both = shopping(ann, 'Both\nMilk');
      ann.append(both, TallyKeys.field('f1', TallyKeys.name), 'Milk');
      ann.append(both, TallyKeys.field('f1', TallyKeys.unit), 'l');
      expect(Tallies(ann).isTally(both), isTrue);
      expect(lists.byNote(both, _wall), isNull);
      expect(lists.isShoppingList(both), isFalse);
    });

    test('kinds and reappear times no app writes are read without fail', () {
      final note = Notes(ann).capture('Odd\nOne').id;
      for (final kind in ['shopping', 'shopping:', 'shopping:a:b']) {
        ann.append(note, ChecklistKeys.kind, kind);
        expect(ShoppingLists(ann).byNote(note, _wall), isNull, reason: kind);
      }
      ann.append(note, ChecklistKeys.kind, null);
      ShoppingLists(ann).make(note);
      final one = idOf(ann, note, 'One');
      for (final code in ['0', '5', 'x', '', '1W', null]) {
        ann.append(one, ShoppingKeys.reappear, code);
        expect(
          lineOf(ann, note, 'One').reappear,
          Reappear.after(1, ReappearUnit.week),
          reason: code,
        );
      }
      expect(Reappear.read('once'), Reappear.once);
      expect(Reappear.read('4w'), Reappear.after(4, ReappearUnit.week));
    });
  });

  group('checking', () {
    test('a checked Line goes to the end struck with its day back, and is '
        'open at the top from the start of that day, nothing written', () {
      final note = shopping(ann, 'Shop\nMilk\nEggs\nTea', weekly: true);
      final lists = ShoppingLists(ann);
      lists.check(idOf(ann, note, 'Milk'), _wall);
      expect(shown(ann, note), ['Eggs', 'Tea', '~Milk']);
      final milk = lineOf(ann, note, 'Milk');
      expect(milk.struck, isTrue);
      expect(milk.backOn, Day(2026, 3, 12), reason: 'Thursday a week on');
      expect(milk.checkedAt, isNotNull);
      final before = ann.allEntries().length;
      // 23:59:59 on the wall on Wednesday the 11th.
      clock.set(DateTime.utc(2026, 3, 11, 22, 59, 59));
      expect(shown(ann, note), ['Eggs', 'Tea', '~Milk']);
      // Midnight on the wall: Thursday the 12th begins.
      clock.set(DateTime.utc(2026, 3, 11, 23));
      expect(shown(ann, note), ['Milk', 'Eggs', 'Tea']);
      expect(lineOf(ann, note, 'Milk').backOn, isNull);
      expect(ann.allEntries().length, before, reason: 'reading writes none');
    });

    test('the day back follows the wall clock, not UTC', () {
      final note = shopping(ann, 'Shop\nMilk', weekly: true);
      // 22:30 UTC on Wednesday is 00:30 on Thursday two hours ahead.
      DateTime twoAhead(DateTime utc) => utc.add(const Duration(hours: 2));
      clock.set(DateTime.utc(2026, 3, 4, 22, 30));
      final lists = ShoppingLists(ann);
      lists.check(idOf(ann, note, 'Milk'), twoAhead);
      final milk = lists.byNote(note, twoAhead)!.lines.single;
      expect(milk.backOn, Day(2026, 3, 12));
      // An hour ahead, it was Wednesday still.
      expect(lists.byNote(note, _wall)!.lines.single.backOn, Day(2026, 3, 11));
      clock.set(DateTime.utc(2026, 3, 11, 21, 59, 59));
      expect(lists.byNote(note, twoAhead)!.lines.single.struck, isTrue);
      clock.set(DateTime.utc(2026, 3, 11, 22));
      expect(lists.byNote(note, twoAhead)!.lines.single.struck, isFalse);
    });

    test('each reappear time, and Once is gone', () {
      final note = shopping(
        ann,
        'Shop\nOnce\nOne\nTwo\nThree\nFour',
        weekly: true,
      );
      final lists = ShoppingLists(ann);
      lists.setReappear(idOf(ann, note, 'Once'), Reappear.once);
      lists.setReappear(
        idOf(ann, note, 'Two'),
        Reappear.after(2, ReappearUnit.week),
      );
      lists.setReappear(
        idOf(ann, note, 'Three'),
        Reappear.after(3, ReappearUnit.week),
      );
      lists.setReappear(
        idOf(ann, note, 'Four'),
        Reappear.after(4, ReappearUnit.week),
      );
      for (final text in ['Once', 'One', 'Two', 'Three', 'Four']) {
        lists.check(idOf(ann, note, text), _wall);
      }
      expect(shown(ann, note), ['~One', '~Two', '~Three', '~Four']);
      expect(
        [for (final l in lists.byNote(note, _wall)!.lines) l.backOn],
        [Day(2026, 3, 12), Day(2026, 3, 19), Day(2026, 3, 26), Day(2026, 4, 2)],
      );
      final once = ann
          .entitiesOfType(ChecklistKeys.typeLine)
          .firstWhere(
            (id) =>
                StoredText.read(ann.current(id, ChecklistKeys.text)).text ==
                'Once',
          );
      expect(ann.current(once, ChecklistKeys.trashed), isNull);
      expect(() => lists.check(once, _wall), throwsArgumentError);
      clock.set(DateTime.utc(2026, 3, 25, 23));
      expect(shown(ann, note), ['One', 'Two', 'Three', '~Four']);
    });

    test('the open Lines keep their order, the struck one checked last at '
        'the end; unchecking brings one back now, in its place', () {
      final note = shopping(ann, 'Shop\nMilk\nEggs\nTea\nRice', weekly: true);
      final lists = ShoppingLists(ann);
      lists.check(idOf(ann, note, 'Eggs'), _wall);
      lists.check(idOf(ann, note, 'Milk'), _wall);
      lists.check(idOf(ann, note, 'Rice'), _wall);
      expect(shown(ann, note), ['Tea', '~Eggs', '~Milk', '~Rice']);
      lists.uncheck(idOf(ann, note, 'Rice'), _wall);
      expect(shown(ann, note), ['Tea', 'Rice', '~Eggs', '~Milk']);
      // Checking again, or unchecking an open one, writes nothing.
      final before = ann.allEntries().length;
      lists.check(idOf(ann, note, 'Eggs'), _wall);
      lists.uncheck(idOf(ann, note, 'Tea'), _wall);
      expect(ann.allEntries().length, before);
      // Eggs and Milk come back on the same day, each in its place.
      clock.set(DateTime.utc(2026, 3, 11, 23));
      expect(shown(ann, note), ['Milk', 'Eggs', 'Tea', 'Rice']);
    });

    test('a Line without a valid key, which no app writes, shows after the '
        'others, the one added last first', () {
      final note = shopping(ann, 'Shop\nMilk\nEggs');
      final making = ShoppingLists(ann).byNote(note, _wall)!.making;
      // As a modified app would.
      for (final (text, order) in [('Old', null), ('Odd', 'é'), ('New', '')]) {
        final id = 'line:${Store.newId()}';
        ann.append(id, ChecklistKeys.type, ChecklistKeys.typeLine);
        ann.append(id, ChecklistKeys.note, note);
        ann.append(id, ChecklistKeys.made, making);
        ann.append(id, ChecklistKeys.text, StoredText.plain(text).encode());
        if (order != null) ann.append(id, ChecklistKeys.order, order);
      }
      ShoppingLists(ann).add(note, 'Tea', _wall);
      expect(shown(ann, note), ['Milk', 'Eggs', 'Tea', 'New', 'Odd', 'Old']);
    });

    test('two Devices show the same order after a Line came back', () {
      final phone = own.device(clock.call);
      final desk = own.device(clock.call);
      addTearDown(phone.close);
      addTearDown(desk.close);
      final note = shopping(phone, 'Shop\nMilk\nEggs\nTea', weekly: true);
      ShoppingLists(phone).check(idOf(phone, note, 'Tea'), _wall);
      own.exchange(phone, desk);
      ShoppingLists(desk).check(idOf(desk, note, 'Milk'), _wall);
      ShoppingLists(desk).add(note, 'Bread', _wall);
      own.exchange(phone, desk);
      clock.set(DateTime.utc(2026, 3, 11, 23, 30));
      expect(shown(phone, note), ['Milk', 'Eggs', 'Tea', 'Bread']);
      expect(shown(desk, note), shown(phone, note));
    });
  });

  group('on the Agenda', () {
    test('a Line came back on the day its check runs out, not when brought '
        'back by hand or by its name', () {
      final note = shopping(ann, 'Shop\nMilk\nEggs\nTea\nRice', weekly: true);
      final lists = ShoppingLists(ann);
      for (final text in ['Milk', 'Eggs', 'Tea']) {
        lists.check(idOf(ann, note, text), _wall);
      }
      lists.uncheck(idOf(ann, note, 'Eggs'), _wall);
      lists.add(note, 'tea', _wall);
      expect(lineOf(ann, note, 'Milk').cameBackOn, isNull, reason: 'struck');
      // Midnight on the wall: Thursday the 12th begins.
      clock.set(DateTime.utc(2026, 3, 11, 23));
      final list = lists.byNote(note, _wall)!;
      expect(list.line(idOf(ann, note, 'Milk'))!.cameBackOn, Day(2026, 3, 12));
      for (final text in ['Eggs', 'Tea', 'Rice']) {
        expect(lineOf(ann, note, text).cameBackOn, isNull, reason: text);
      }
      expect(
        [for (final l in list.cameBack(Day(2026, 3, 12))) l.text],
        ['Milk'],
      );
      // The day after it is still open, but no longer back today.
      clock.set(DateTime.utc(2026, 3, 12, 23));
      expect(lineOf(ann, note, 'Milk').cameBackOn, Day(2026, 3, 12));
      expect(lists.byNote(note, _wall)!.cameBack(Day(2026, 3, 13)), isEmpty);
    });
  });

  group('adding', () {
    test('a new name comes in at the end as Once (obf-1356)', () {
      final note = shopping(ann, 'Shop\nMilk');
      final lists = ShoppingLists(ann);
      final tea = lists.add(note, '  Tea\n', _wall);
      expect(shown(ann, note), ['Milk', 'Tea']);
      expect(lineOf(ann, note, 'Tea').id, tea);
      expect(lineOf(ann, note, 'Tea').reappear, Reappear.once);
      expect(ann.current(tea, ShoppingKeys.reappear), 'once');
      expect(() => lists.add(note, '  ', _wall), throwsArgumentError);
    });

    test('a new name comes in where it is told among the open Lines, before '
        'the struck ones after the Line above as they come back', () {
      final note = shopping(
        ann,
        'Shop\nMilk\nEggs\nHam\nJam\nTea',
        weekly: true,
      );
      final lists = ShoppingLists(ann);
      for (final text in ['Eggs', 'Ham', 'Jam']) {
        lists.check(idOf(ann, note, text), _wall);
      }
      lists.add(note, 'Bread', _wall, at: 1);
      lists.add(note, 'Rice', _wall, at: 0);
      lists.add(note, 'Salt', _wall, at: 9);
      expect(shown(ann, note), [
        'Rice',
        'Milk',
        'Bread',
        'Tea',
        'Salt',
        '~Eggs',
        '~Ham',
        '~Jam',
      ]);
      // A name it has stays where it is.
      lists.add(note, 'tea', _wall, at: 0);
      expect(() => lists.add(note, 'Soap', _wall, at: -1), throwsRangeError);
      clock.set(DateTime.utc(2026, 3, 11, 23));
      expect(shown(ann, note), [
        'Rice',
        'Milk',
        'Bread',
        'Eggs',
        'Ham',
        'Jam',
        'Tea',
        'Salt',
      ]);
    });

    test('a name it has adds nothing: a struck or gone one comes back in '
        'its place, an open one stays', () {
      final note = shopping(ann, 'Shop\nMilk\nEggs\nÄpfel\nTea', weekly: true);
      final lists = ShoppingLists(ann);
      final milk = idOf(ann, note, 'Milk');
      final tea = idOf(ann, note, 'Tea');
      lists.setReappear(tea, Reappear.once);
      lists.check(milk, _wall);
      lists.check(tea, _wall);
      expect(shown(ann, note), ['Eggs', 'Äpfel', '~Milk']);
      var before = ann.allEntries().length;
      expect(lists.add(note, ' eggs ', _wall), idOf(ann, note, 'Eggs'));
      expect(lists.add(note, 'äPFEL', _wall), idOf(ann, note, 'Äpfel'));
      expect(ann.allEntries().length, before, reason: 'open ones stay');
      expect(lists.add(note, 'MILK', _wall), milk);
      expect(shown(ann, note), ['Milk', 'Eggs', 'Äpfel']);
      expect(lists.add(note, 'tea', _wall), tea);
      expect(shown(ann, note), ['Milk', 'Eggs', 'Äpfel', 'Tea']);
      expect(lineOf(ann, note, 'Tea').reappear, Reappear.once);
      before = ann.allEntries().length;
      expect(lists.add(note, 'Milk', _wall), milk);
      expect(ann.allEntries().length, before);
      expect(ann.entitiesOfType(ChecklistKeys.typeLine), hasLength(4));
    });

    test('the lines of a text come in at once, in their order at the end, '
        'a name it has coming back instead', () {
      final note = shopping(ann, 'Shop\nMilk\nTea');
      final lists = ShoppingLists(ann);
      final milk = idOf(ann, note, 'Milk');
      final tea = idOf(ann, note, 'Tea');
      lists.check(milk, _wall);
      final ids = lists.addLines(note, 'Eggs\r\n  milk \n\n Tea\rbread', _wall);
      expect(shown(ann, note), [
        'Milk',
        'Tea',
        'Eggs',
        'bread',
      ], reason: 'an open one stays');
      expect(ids, [
        idOf(ann, note, 'Eggs'),
        milk,
        tea,
        idOf(ann, note, 'bread'),
      ]);
      expect(ann.entitiesOfType(ChecklistKeys.typeLine), hasLength(4));
      expect(lists.addLines(note, ' \n ', _wall), isEmpty);
      expect(
        () => lists.addLines(Notes(ann).capture('plain').id, 'Milk', _wall),
        throwsArgumentError,
      );
    });

    test('the lists to add to are those not in the trash, oldest first', () {
      final groceries = shopping(ann, 'Groceries');
      Notes(ann).capture('plain');
      final gone = shopping(ann, 'Gone');
      final hardware = shopping(ann, 'Hardware');
      Checklists(ann).make(Notes(ann).capture('Packing\nSocks').id);
      Notes(ann).trash(gone);
      expect(ShoppingLists(ann).addable().map((n) => n.id), [
        groceries,
        hardware,
      ]);
    });

    test('a deleted Line is not brought back by its name', () {
      final note = shopping(ann, 'Shop\nMilk');
      final lists = ShoppingLists(ann);
      final milk = idOf(ann, note, 'Milk');
      lists.delete(milk);
      expect(lists.add(note, 'milk', _wall), isNot(milk));
      expect(shown(ann, note), ['milk']);
    });
  });

  group('moving (#283)', () {
    test('an open Line moves before another or after the open ones, a '
        'struck one keeping its place among them for when it comes back', () {
      final note = shopping(
        ann,
        'Shop\nMilk\nBread\nHam\nJam\nEggs\nTea\nSoap',
        weekly: true,
      );
      final lists = ShoppingLists(ann);
      String id(String text) => idOf(ann, note, text);
      for (final text in ['Bread', 'Ham', 'Jam']) {
        lists.check(id(text), _wall);
      }
      lists.move(id('Soap'), _wall, before: id('Eggs'));
      lists.move(id('Tea'), _wall, before: id('Milk'));
      expect(shown(ann, note), [
        'Tea',
        'Milk',
        'Soap',
        'Eggs',
        '~Bread',
        '~Ham',
        '~Jam',
      ]);
      lists.move(id('Milk'), _wall);
      expect(shown(ann, note), [
        'Tea',
        'Soap',
        'Eggs',
        'Milk',
        '~Bread',
        '~Ham',
        '~Jam',
      ]);
      // The struck ones lay between Milk and Eggs, so Soap went before
      // them.
      clock.set(DateTime.utc(2026, 3, 11, 23));
      expect(shown(ann, note), [
        'Tea',
        'Soap',
        'Bread',
        'Ham',
        'Jam',
        'Eggs',
        'Milk',
      ]);
    });

    test('a struck Line does not move nor goes another before one, and '
        'where a Line is already nothing is written', () {
      final note = shopping(ann, 'Shop\nMilk\nEggs\nTea\nJam', weekly: true);
      final lists = ShoppingLists(ann);
      final milk = idOf(ann, note, 'Milk');
      final eggs = idOf(ann, note, 'Eggs');
      final jam = idOf(ann, note, 'Jam');
      final tea = idOf(ann, note, 'Tea');
      lists.check(tea, _wall);
      expect(() => lists.move(tea, _wall), throwsArgumentError);
      expect(() => lists.move(milk, _wall, before: tea), throwsArgumentError);
      expect(
        () => lists.move(milk, _wall, before: 'line:none'),
        throwsArgumentError,
      );
      final before = ann.allEntries().length;
      lists.move(milk, _wall, before: milk);
      lists.move(milk, _wall, before: eggs);
      lists.move(jam, _wall);
      expect(ann.allEntries().length, before);
      lists.move(jam, _wall, before: milk);
      expect(shown(ann, note), ['Jam', 'Milk', 'Eggs', '~Tea']);
      lists.delete(milk);
      expect(() => lists.move(milk, _wall), throwsArgumentError);
    });
  });

  group('reappear times (#195)', () {
    Reappear after(int count, ReappearUnit unit) => Reappear.after(count, unit);

    test('a Line set to none, once checked, stays struck with no day back '
        'until a time is set, which counts from its check', () {
      final note = shopping(ann, 'Shop\nMilk\nEggs');
      final lists = ShoppingLists(ann);
      final milk = idOf(ann, note, 'Milk');
      // A new Line is Once (obf-1356).
      expect(lineOf(ann, note, 'Milk').reappear, Reappear.once);
      lists.setReappear(milk, Reappear.unset);
      expect(ann.current(milk, ShoppingKeys.reappear), 'none');
      lists.check(milk, _wall);
      expect(lineOf(ann, note, 'Milk').struck, isTrue);
      expect(lineOf(ann, note, 'Milk').backOn, isNull);
      // A year on, still struck.
      clock.set(DateTime.utc(2027, 3, 5, 10));
      expect(shown(ann, note), ['Eggs', '~Milk']);
      // Ten days after the check, a week makes it back since the 12th.
      clock.set(DateTime.utc(2026, 3, 15, 10));
      lists.setReappear(milk, after(1, ReappearUnit.week));
      expect(shown(ann, note), ['Milk', 'Eggs']);
      expect(lineOf(ann, note, 'Milk').cameBackOn, Day(2026, 3, 12));
      // A month instead: struck again until the 5th of April.
      lists.setReappear(milk, after(1, ReappearUnit.month));
      expect(shown(ann, note), ['Eggs', '~Milk']);
      expect(lineOf(ann, note, 'Milk').backOn, Day(2026, 4, 5));
      lists.setReappear(milk, Reappear.unset);
      expect(ann.current(milk, ShoppingKeys.reappear), 'none');
      expect(lineOf(ann, note, 'Milk').backOn, isNull);
    });

    test('days and weeks count on, months and years go by the calendar, to '
        'the last day of a shorter month', () {
      // Saturday the 31st of January on the wall.
      clock.set(DateTime.utc(2026, 1, 31, 10));
      final note = shopping(ann, 'Shop\nA\nB\nC\nD\nE\nF');
      final lists = ShoppingLists(ann);
      final times = {
        'A': after(1, ReappearUnit.day),
        'B': after(6, ReappearUnit.week),
        'C': after(1, ReappearUnit.month),
        'D': after(13, ReappearUnit.month),
        'E': after(1, ReappearUnit.year),
        'F': after(99, ReappearUnit.day),
      };
      for (final MapEntry(key: text, value: time) in times.entries) {
        lists.setReappear(idOf(ann, note, text), time);
        lists.check(idOf(ann, note, text), _wall);
      }
      expect(
        {for (final t in times.keys) t: lineOf(ann, note, t).backOn},
        {
          'A': Day(2026, 2, 1),
          'B': Day(2026, 3, 14),
          'C': Day(2026, 2, 28),
          'D': Day(2027, 2, 28),
          'E': Day(2027, 1, 31),
          'F': Day(2026, 5, 10),
        },
      );
      // At the start of the 28th of February on the wall, C is back.
      clock.set(DateTime.utc(2026, 2, 27, 23));
      expect(lineOf(ann, note, 'C').struck, isFalse);
      expect(lineOf(ann, note, 'C').cameBackOn, Day(2026, 2, 28));
      expect(lineOf(ann, note, 'B').struck, isTrue);
      // A leap day a year on is the 28th, four years on the 29th.
      final leap = Day(2028, 2, 29);
      expect(after(1, ReappearUnit.year).backFrom(leap), Day(2029, 2, 28));
      expect(after(4, ReappearUnit.year).backFrom(leap), Day(2032, 2, 29));
      expect(after(1, ReappearUnit.month).backFrom(leap), Day(2028, 3, 29));
      expect(
        after(11, ReappearUnit.month).backFrom(Day(2026, 3, 31)),
        Day(2027, 2, 28),
      );
      expect(Reappear.unset.backFrom(leap), isNull);
      expect(Reappear.once.backFrom(leap), isNull);
    });

    test('the week values of before are kept and read as weeks, and reading '
        'writes nothing', () {
      final note = shopping(ann, 'Shop\nMilk\nEggs\nTea');
      final lists = ShoppingLists(ann);
      // As a version before #195 wrote them.
      for (final (text, code) in [('Milk', '1w'), ('Eggs', '4w')]) {
        ann.append(idOf(ann, note, text), ShoppingKeys.reappear, code);
      }
      ann.append(idOf(ann, note, 'Tea'), ShoppingKeys.reappear, null);
      for (final text in ['Milk', 'Eggs', 'Tea']) {
        lists.check(idOf(ann, note, text), _wall);
      }
      final before = ann.allEntries().length;
      expect(lineOf(ann, note, 'Milk').reappear, after(1, ReappearUnit.week));
      expect(lineOf(ann, note, 'Eggs').reappear, after(4, ReappearUnit.week));
      expect(lineOf(ann, note, 'Tea').reappear, Reappear.fallback);
      expect(lineOf(ann, note, 'Milk').backOn, Day(2026, 3, 12));
      expect(lineOf(ann, note, 'Eggs').backOn, Day(2026, 4, 2));
      expect(lineOf(ann, note, 'Tea').backOn, Day(2026, 3, 12));
      expect(ann.allEntries().length, before);
      expect(ann.current(idOf(ann, note, 'Eggs'), ShoppingKeys.reappear), '4w');
    });

    test('codes as stored, and those no app writes read as a week', () {
      final codes = {
        'none': Reappear.unset,
        'once': Reappear.once,
        '1d': after(1, ReappearUnit.day),
        '20w': after(20, ReappearUnit.week),
        '3m': after(3, ReappearUnit.month),
        '99y': after(99, ReappearUnit.year),
      };
      for (final MapEntry(key: code, value: time) in codes.entries) {
        expect(Reappear.read(code), time, reason: code);
        expect(time.code, code);
      }
      for (final code in [
        null,
        '',
        '0w',
        '01w',
        '100d',
        '1W',
        ' 1w',
        '1w ',
        'w1',
        '1 w',
        '5',
        '1x',
        '٣w',
        'None',
      ]) {
        expect(Reappear.read(code), Reappear.fallback, reason: code);
      }
      expect(Reappear.fallback, after(1, ReappearUnit.week));
      expect(() => after(0, ReappearUnit.day), throwsRangeError);
      expect(() => after(100, ReappearUnit.day), throwsRangeError);
      expect(Reappear.unset.isUnset, isTrue);
      expect(Reappear.once.isUnset, isFalse);
      expect(Reappear.once.isOnce, isTrue);
    });
  });

  group('struck in the order they come back (#328)', () {
    Reappear after(int count, ReappearUnit unit) => Reappear.after(count, unit);

    test('the soonest back first, the same day by the check, those without '
        'a time last, the open ones before them as placed', () {
      final note = shopping(ann, 'Shop\nA\nB\nC\nD\nE\nF\nG');
      final lists = ShoppingLists(ann);
      final times = {
        'A': after(3, ReappearUnit.week),
        'B': after(1, ReappearUnit.week),
        'C': Reappear.unset,
        'D': after(7, ReappearUnit.day),
        'E': after(2, ReappearUnit.day),
        'F': Reappear.unset,
      };
      for (final MapEntry(key: text, value: time) in times.entries) {
        lists.setReappear(idOf(ann, note, text), time);
      }
      // F checked before C; each a second after the one before.
      for (final text in ['A', 'B', 'F', 'C', 'D', 'E']) {
        lists.check(idOf(ann, note, text), _wall);
      }
      expect(shown(ann, note), ['G', '~E', '~B', '~D', '~A', '~F', '~C']);
      // A day on, E checked again later stays the soonest.
      clock.set(DateTime.utc(2026, 3, 6, 10));
      expect(shown(ann, note), ['G', '~E', '~B', '~D', '~A', '~F', '~C']);
      // E back, checked again: two days on, still before B.
      clock.set(DateTime.utc(2026, 3, 7, 10));
      expect(shown(ann, note).first, 'E');
      lists.check(idOf(ann, note, 'E'), _wall);
      expect(shown(ann, note), ['G', '~E', '~B', '~D', '~A', '~F', '~C']);
      // B, D and E back; B checked last comes back before A.
      clock.set(DateTime.utc(2026, 3, 12, 10));
      lists.check(idOf(ann, note, 'B'), _wall);
      expect(shown(ann, note), ['D', 'E', 'G', '~B', '~A', '~F', '~C']);
    });

    test('each struck Line says how far off its day back is: tomorrow and '
        'days, then weeks, months and years', () {
      final note = shopping(ann, 'Shop\nA\nB\nC\nD\nE\nF\nG');
      final lists = ShoppingLists(ann);
      final times = {
        'A': after(1, ReappearUnit.day),
        'B': after(1, ReappearUnit.week),
        'C': after(3, ReappearUnit.week),
        'D': after(3, ReappearUnit.month),
        'E': after(1, ReappearUnit.year),
        'F': Reappear.unset,
      };
      for (final MapEntry(key: text, value: time) in times.entries) {
        lists.setReappear(idOf(ann, note, text), time);
        lists.check(idOf(ann, note, text), _wall);
      }
      expect(
        {
          for (final t in ['A', 'B', 'C', 'D', 'E', 'F', 'G'])
            t: lineOf(ann, note, t).backIn,
        },
        {
          'A': const BackIn(1, ReappearUnit.day),
          'B': const BackIn(7, ReappearUnit.day),
          'C': const BackIn(3, ReappearUnit.week),
          'D': const BackIn(3, ReappearUnit.month),
          'E': const BackIn(1, ReappearUnit.year),
          'F': null,
          'G': null,
        },
      );
      // By the wall clock: late on the 5th in UTC is the 6th an hour on.
      clock.set(DateTime.utc(2026, 3, 5, 23, 30));
      expect(lineOf(ann, note, 'A').struck, isFalse);
      expect(lineOf(ann, note, 'A').backIn, isNull);
      expect(lineOf(ann, note, 'B').backIn, const BackIn(6, ReappearUnit.day));
    });

    test('how far off a number of days is', () {
      final cases = {
        1: const BackIn(1, ReappearUnit.day),
        2: const BackIn(2, ReappearUnit.day),
        13: const BackIn(13, ReappearUnit.day),
        14: const BackIn(2, ReappearUnit.week),
        17: const BackIn(2, ReappearUnit.week),
        18: const BackIn(3, ReappearUnit.week),
        59: const BackIn(8, ReappearUnit.week),
        60: const BackIn(2, ReappearUnit.month),
        92: const BackIn(3, ReappearUnit.month),
        364: const BackIn(12, ReappearUnit.month),
        365: const BackIn(1, ReappearUnit.year),
        547: const BackIn(1, ReappearUnit.year),
        548: const BackIn(2, ReappearUnit.year),
        36159: const BackIn(99, ReappearUnit.year),
      };
      for (final MapEntry(key: days, value: back) in cases.entries) {
        expect(BackIn.days(days), back, reason: '$days days');
      }
      expect(const BackIn(3, ReappearUnit.week).toString(), '3w');
    });
  });

  group('editing', () {
    test('Lines are renamed, deleted and restored, and their reappear time '
        'set', () {
      final note = shopping(ann, 'Shop\nMilk\nEggs');
      final lists = ShoppingLists(ann);
      final milk = idOf(ann, note, 'Milk');
      lists.rename(milk, 'Oat milk');
      expect(shown(ann, note), ['Oat milk', 'Eggs']);
      final before = ann.allEntries().length;
      lists.rename(milk, ' Oat milk ');
      lists.setReappear(milk, Reappear.once);
      expect(ann.allEntries().length, before);
      lists.setReappear(milk, Reappear.after(3, ReappearUnit.week));
      expect(
        lineOf(ann, note, 'Oat milk').reappear,
        Reappear.after(3, ReappearUnit.week),
      );
      lists.delete(milk);
      expect(shown(ann, note), ['Eggs']);
      expect(() => lists.rename(milk, 'x'), throwsArgumentError);
      lists.restore(milk);
      expect(shown(ann, note), ['Oat milk', 'Eggs']);
      expect(() => lists.restore(milk), throwsArgumentError);
    });

    test('the deleted Lines are listed for "Removed Lines", the last '
        'deleted first, as long as a restore brings them back', () {
      final note = shopping(ann, 'Shop\nMilk\nEggs\nTea');
      final lists = ShoppingLists(ann);
      expect(lists.deletedLines(note), isEmpty);
      final milk = idOf(ann, note, 'Milk');
      final tea = idOf(ann, note, 'Tea');
      lists.delete(milk);
      lists.delete(tea);
      expect(lists.deletedLines(note).map((l) => (l.id, l.text)), [
        (tea, 'Tea'),
        (milk, 'Milk'),
      ]);
      lists.restore(milk);
      expect(lists.deletedLines(note).map((l) => l.text), ['Tea']);
      expect(Checklists(ann).deletedLines(note), isEmpty);
      lists.toPlain(note, _wall);
      lists.make(note);
      expect(lists.deletedLines(note), isEmpty);
    });

    test('back to a plain Note, struck ones marked, and made again afresh', () {
      final note = shopping(ann, 'Shop\nMilk\nEggs\nTea', weekly: true);
      final lists = ShoppingLists(ann);
      lists.setReappear(idOf(ann, note, 'Tea'), Reappear.once);
      lists.check(idOf(ann, note, 'Tea'), _wall);
      lists.check(idOf(ann, note, 'Milk'), _wall);
      lists.toPlain(note, _wall);
      expect(lists.isShoppingList(note), isFalse);
      expect(Notes(ann).byId(note)!.text, 'Shop\nEggs\n✓ Milk');
      lists.make(note);
      // The marked Milk is checked anew as Once, and so gone (obf-1356).
      expect(shown(ann, note), ['Eggs']);
      final milk = lists.byNote(note, _wall)!.gone.single;
      expect(milk.text, 'Milk');
      expect(milk.reappear, Reappear.once);
    });

    test('search finds a Note by its Lines, not by those gone', () {
      final note = shopping(ann, 'Shop\nOat milk\nEggs', weekly: true);
      expect(Search(ann).notes('MILK').map((n) => n.id), [note]);
      final lists = ShoppingLists(ann);
      lists.check(idOf(ann, note, 'Oat milk'), _wall);
      expect(Search(ann).notes('milk').map((n) => n.id), [note]);
      lists.setReappear(idOf(ann, note, 'Eggs'), Reappear.once);
      lists.check(idOf(ann, note, 'Eggs'), _wall);
      expect(Search(ann).notes('eggs'), isEmpty);
    });
  });

  group('the reappear time of the Lines selected (obf-1359)', () {
    test('each Line that shows gets it in one go; those that have it, '
        'are deleted or are none, stay', () {
      final note = shopping(ann, 'Shop\nMilk\nEggs\nTea\nRice');
      final lists = ShoppingLists(ann);
      final milk = idOf(ann, note, 'Milk');
      final eggs = idOf(ann, note, 'Eggs');
      final tea = idOf(ann, note, 'Tea');
      final rice = idOf(ann, note, 'Rice');
      final month = Reappear.after(1, ReappearUnit.month);
      lists.setReappear(eggs, month);
      lists.delete(tea);
      final before = ann.allEntries().length;
      final written = lists.setReappearOf([
        milk,
        eggs,
        tea,
        'line:none',
        milk,
      ], month);
      expect(written, [milk]);
      expect(ann.allEntries().length, before + 1);
      expect(lineOf(ann, note, 'Milk').reappear, month);
      expect(lineOf(ann, note, 'Eggs').reappear, month);
      expect(lineOf(ann, note, 'Rice').reappear, Reappear.once);
      expect(lists.setReappearOf([milk, rice], Reappear.unset), [milk, rice]);
      expect(lineOf(ann, note, 'Milk').reappear, Reappear.unset);
      expect(lineOf(ann, note, 'Rice').reappear, Reappear.unset);
      expect(lists.setReappearOf(const [], month), isEmpty);
    });
  });

  group('the reappear time for new Lines (obf-1358)', () {
    test('Once at first; set, it goes to the Lines added after, those '
        'there keeping theirs, and the same again writes nothing', () {
      final note = shopping(ann, 'Shop\nMilk');
      final lists = ShoppingLists(ann);
      expect(lists.newReappear(note), Reappear.once);
      expect(ann.current(note, ShoppingKeys.newReappear), isNull);
      expect(lists.maySetNewReappear(note), isTrue);
      final twoWeeks = Reappear.after(2, ReappearUnit.week);
      lists.setNewReappear(note, twoWeeks);
      expect(ann.current(note, ShoppingKeys.newReappear), '2w');
      expect(lists.newReappear(note), twoWeeks);
      final before = ann.allEntries().length;
      lists.setNewReappear(note, twoWeeks);
      expect(ann.allEntries().length, before);
      expect(lineOf(ann, note, 'Milk').reappear, Reappear.once);
      lists.add(note, 'Tea', _wall);
      lists.addLines(note, 'Eggs\nRice', _wall);
      for (final text in ['Tea', 'Eggs', 'Rice']) {
        expect(lineOf(ann, note, text).reappear, twoWeeks, reason: text);
      }
      lists.setNewReappear(note, Reappear.unset);
      lists.add(note, 'Salt', _wall);
      expect(lineOf(ann, note, 'Salt').reappear, Reappear.unset);
      expect(lineOf(ann, note, 'Tea').reappear, twoWeeks);
      lists.setNewReappear(note, Reappear.once);
      expect(ann.current(note, ShoppingKeys.newReappear), 'once');
      lists.add(note, 'Soap', _wall);
      expect(lineOf(ann, note, 'Soap').reappear, Reappear.once);
    });

    test('a code no app writes reads as a week, and only a Shopping List '
        'has one', () {
      final note = shopping(ann, 'Shop');
      final lists = ShoppingLists(ann);
      // As a modified app would.
      ann.append(note, ShoppingKeys.newReappear, '2x');
      expect(lists.newReappear(note), Reappear.fallback);
      lists.add(note, 'Milk', _wall);
      expect(lineOf(ann, note, 'Milk').reappear, Reappear.fallback);
      final plain = Notes(ann).capture('Plain').id;
      expect(lists.maySetNewReappear(plain), isFalse);
      expect(
        () => lists.setNewReappear(plain, Reappear.once),
        throwsArgumentError,
      );
      Notes(ann).trash(note);
      expect(lists.maySetNewReappear(note), isFalse);
      expect(
        () => lists.setNewReappear(note, Reappear.unset),
        throwsStateError,
      );
    });
  });

  group('in a Shared Area', () {
    late Store ben;
    late String area;

    setUp(() {
      ben = device(clock.call, 'Ben');
      area = ann.share(Places(ann).addArea('Household').id);
      exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
    });

    test('every Member checks, brings back and adds Lines; the rest stays '
        'with the author and the Managers', () {
      final note = shopping(ann, 'Shop\nMilk\nEggs', place: area, weekly: true);
      exchange(ben, ann);
      final lists = ShoppingLists(ben);
      final milk = idOf(ben, note, 'Milk');
      final eggs = idOf(ben, note, 'Eggs');
      expect(lists.mayCheck(note), isTrue);
      lists.check(milk, _wall);
      lists.check(eggs, _wall);
      lists.add(note, 'milk', _wall);
      final bread = lists.add(note, 'Bread', _wall);
      exchange(ben, ann);
      expect(shown(ann, note), ['Milk', 'Bread', '~Eggs']);
      expect(lists.mayEdit(bread), isTrue);
      expect(lists.mayEdit(milk), isFalse);
      expect(() => lists.rename(milk, 'Beer'), throwsStateError);
      expect(() => lists.delete(milk), throwsStateError);
      expect(() => lists.setReappear(milk, Reappear.once), throwsStateError);
      expect(() => lists.toPlain(note, _wall), throwsStateError);
      // As a modified app would.
      final forged = [
        ben.append(milk, ShoppingKeys.reappear, Reappear.once.code),
        ben.append(eggs, ChecklistKeys.trashed, '2026-03-05T11:00:00.000Z'),
      ];
      exchange(ben, ann);
      final held = ann.allEntries().map((e) => e.id).toSet();
      expect(held.containsAll([for (final e in forged) e.id]), isTrue);
      expect(
        lineOf(ann, note, 'Milk').reappear,
        Reappear.after(1, ReappearUnit.week),
      );
      expect(shown(ann, note), ['Milk', 'Bread', '~Eggs']);
      ann.setRole(
        area,
        ann.grantsOf(area)!.personOf(ben.deviceId)!,
        AreaRole.manager,
      );
      exchange(ben, ann);
      lists.setReappear(milk, Reappear.after(2, ReappearUnit.week));
      exchange(ben, ann);
      expect(
        lineOf(ann, note, 'Milk').reappear,
        Reappear.after(2, ReappearUnit.week),
      );
    });

    test('a Member\'s selection sets the time of their own Lines alone '
        '(obf-1359)', () {
      final note = shopping(ann, 'Shop\nMilk', place: area);
      exchange(ben, ann);
      final lists = ShoppingLists(ben);
      final milk = idOf(ben, note, 'Milk');
      final bread = lists.add(note, 'Bread', _wall);
      final weekly = Reappear.after(1, ReappearUnit.week);
      expect(lists.setReappearOf([milk, bread], weekly), [bread]);
      exchange(ben, ann);
      expect(lineOf(ann, note, 'Milk').reappear, Reappear.once);
      expect(lineOf(ann, note, 'Bread').reappear, weekly);
    });

    test('the reappear time for new Lines is set by who may change the '
        'Note, and a Member\'s new Lines get it too (obf-1358)', () {
      final note = shopping(ann, 'Shop\nMilk', place: area);
      final monthly = Reappear.after(1, ReappearUnit.month);
      ShoppingLists(ann).setNewReappear(note, monthly);
      exchange(ben, ann);
      final lists = ShoppingLists(ben);
      expect(lists.newReappear(note), monthly);
      expect(lists.maySetNewReappear(note), isFalse);
      expect(() => lists.setNewReappear(note, Reappear.once), throwsStateError);
      lists.add(note, 'Bread', _wall);
      // As a modified app would.
      final forged = ben.append(note, ShoppingKeys.newReappear, 'once');
      exchange(ben, ann);
      expect(ann.allEntries().map((e) => e.id), contains(forged.id));
      expect(lineOf(ann, note, 'Bread').reappear, monthly);
      expect(ShoppingLists(ann).newReappear(note), monthly);
    });

    test('a Member moves their own Lines, not another person\'s (#283)', () {
      final note = shopping(ann, 'Shop\nMilk\nEggs\nTea', place: area);
      exchange(ben, ann);
      final lists = ShoppingLists(ben);
      final milk = idOf(ben, note, 'Milk');
      final bread = lists.add(note, 'Bread', _wall);
      expect(() => lists.move(milk, _wall), throwsStateError);
      lists.move(bread, _wall, before: milk);
      // As a modified app would.
      final forged = ben.append(milk, ChecklistKeys.order, 'zz');
      exchange(ben, ann);
      expect(ann.allEntries().map((e) => e.id), contains(forged.id));
      expect(shown(ann, note), ['Bread', 'Milk', 'Eggs', 'Tea']);
      ShoppingLists(ann).move(bread, _wall);
      expect(shown(ann, note), ['Milk', 'Eggs', 'Tea', 'Bread']);
    });
  });

  group('apart on two Devices', () {
    late Store phone;
    late Store desk;

    setUp(() {
      phone = own.device(clock.call);
      desk = own.device(clock.call);
      addTearDown(phone.close);
      addTearDown(desk.close);
    });

    test('two renames of one Line are a Conflict; a check against a '
        'bringing back: the later one wins', () {
      final note = shopping(phone, 'Shop\nMilk\nEggs');
      own.exchange(phone, desk);
      final milk = idOf(phone, note, 'Milk');
      final eggs = idOf(phone, note, 'Eggs');
      ShoppingLists(phone).rename(milk, 'Oat milk');
      ShoppingLists(desk).rename(milk, 'Soy milk');
      ShoppingLists(desk).check(eggs, _wall);
      ShoppingLists(phone).check(eggs, _wall);
      ShoppingLists(phone).uncheck(eggs, _wall);
      own.exchange(phone, desk);
      final conflict = desk.conflicts().single;
      expect(conflict.entity, milk);
      expect(conflict.type, ChecklistKeys.typeLine);
      expect(desk.mayResolve(milk, conflict.type), isTrue);
      expect(shown(desk, note).last, 'Eggs', reason: 'back in its place');
      expect(shown(phone, note), shown(desk, note));
    });
  });

  group('switching the list (#188)', () {
    /// How many entries the log holds for [field] of [note].
    int writes(Store store, String note, String field) =>
        store.history(note).where((e) => e.field == field).length;

    test('a Checklist becomes a Shopping List of its Lines in their order, '
        'checked ones gone as Once (obf-1356), flat, the text not touched', () {
      final note = Notes(ann).capture('Trip\nPassport\n Socks\nTickets').id;
      Checklists(ann).make(note);
      final lists = Checklists(ann);
      lists.check(lists.byNote(note)!.lines[2].id);
      final texts = writes(ann, note, NoteKeys.text);
      expect(ShoppingLists(ann).maySwitch(note), isTrue);
      ShoppingLists(ann).switchList(note, _wall);
      expect(Checklists(ann).byNote(note), isNull);
      expect(shown(ann, note), ['Passport', 'Socks']);
      expect(lineOf(ann, note, 'Socks').reappear, Reappear.once);
      final gone = ShoppingLists(ann).byNote(note, _wall)!.gone.single;
      expect(gone.text, 'Tickets');
      expect(writes(ann, note, NoteKeys.text), texts, reason: 'no text');
      expect(Notes(ann).byId(note)!.text, 'Trip');
    });

    test('a Shopping List becomes a Checklist of the Lines that show, '
        'struck ones checked, gone ones left behind', () {
      final note = shopping(ann, 'Shop\nMilk\nBread\nEggs', weekly: true);
      final shops = ShoppingLists(ann);
      shops.setReappear(idOf(ann, note, 'Bread'), Reappear.once);
      shops.check(idOf(ann, note, 'Bread'), _wall);
      shops.check(idOf(ann, note, 'Milk'), _wall);
      shops.switchList(note, _wall);
      expect(shops.isShoppingList(note), isFalse);
      final list = Checklists(ann).byNote(note)!;
      expect(
        [for (final l in list.lines) '${l.checked ? '~' : ''}${l.text}'],
        ['Eggs', '~Milk'],
      );
      expect(list.lines.any((l) => l.inGroup), isFalse);
    });

    test('back and forth starts a new making each time, the old Lines '
        'staying in the log', () {
      final note = shopping(ann, 'Shop\nMilk');
      final first = ShoppingLists(ann).making(note)!;
      ShoppingLists(ann).switchList(note, _wall);
      ShoppingLists(ann).switchList(note, _wall);
      expect(ShoppingLists(ann).making(note), isNot(first));
      expect(shown(ann, note), ['Milk']);
      expect(ann.entitiesWithPrefix(ChecklistKeys.linePrefix), hasLength(3));
    });

    test('neither a plain Note nor a Tally switches', () {
      final plain = Notes(ann).capture('Shop\nMilk').id;
      expect(ShoppingLists(ann).maySwitch(plain), isFalse);
      expect(
        () => ShoppingLists(ann).switchList(plain, _wall),
        throwsStateError,
      );
      final tally = Notes(ann).capture('Gym').id;
      Tallies(ann).addField(tally, name: 'Reps', unit: 'reps');
      expect(ShoppingLists(ann).maySwitch(tally), isFalse);
    });
  });

  test('a Routine spawned from a Shopping List is Done only when checked '
      'off', () {
    final note = shopping(ann, 'Shop\nMilk');
    final routine = Routines(ann)
        .spawn(note, Schedule(start: Day(2026, 3, 5)))
        .id;
    final day = Occurrence(Day(2026, 3, 5));
    final milk = idOf(ann, note, 'Milk');
    ShoppingLists(ann).check(milk, _wall);
    // As a modified app would.
    ann.append(
      routine,
      ChecklistKeys.checkFor(day, milk),
      '2026-03-05T10:30:00.000Z',
    );
    expect(Routines(ann).byId(routine)!.doneAt(day), isNull);
    expect(
      Checklists(ann).forOccurrence((routineId: routine, occurrence: day)),
      isNull,
    );
    Routines(ann).markDone(routine, day);
    expect(Routines(ann).byId(routine)!.doneAt(day), isNotNull);
  });

  test('a Shopping List made of a received Checklist stays one when the '
      'sender\'s changes', () {
    final ben = device(clock.call, 'Ben');
    final note = Notes(ann).capture('Shop\nMilk').id;
    Checklists(ann).make(note);
    final got = acceptSentItem(
      ben,
      openSentItem(ben, sendNote(ann, note)).item,
    )!;
    Checklists(ben).toPlain(got);
    ShoppingLists(ben).make(got);
    Checklists(ann).add(note, 'Tea');
    final opened = openSentItem(ben, sendNote(ann, note));
    expect(opened.changes!.makesChecklist, isFalse);
    expect(opened.changes!.linesAdded, isEmpty);
    acceptSentItem(ben, opened.item);
    expect(shown(ben, got), ['Milk']);
    expect(Checklists(ben).byNote(got), isNull);
  });

  group('sent to a person', () {
    late Store ben;

    setUp(() => ben = device(clock.call, 'Ben'));

    /// What [ben] opens of what Ann sends of [note].
    OpenedSentItem send(String note) => openSentItem(ben, sendNote(ann, note));

    test('carries the Lines that show with their reappear times, in format '
        '2, and they all arrive open in a Shopping List in Unsorted', () {
      final note = shopping(ann, 'Shop\nMilk\nBread\nEggs');
      ShoppingLists(ann).setReappear(
        idOf(ann, note, 'Eggs'),
        Reappear.after(2, ReappearUnit.week),
      );
      ShoppingLists(ann).setReappear(idOf(ann, note, 'Milk'), Reappear.unset);
      ShoppingLists(ann).check(idOf(ann, note, 'Bread'), _wall);
      ShoppingLists(ann).check(idOf(ann, note, 'Milk'), _wall);
      final file = sendNote(ann, note);
      expect(
        (jsonDecode(utf8.decode(file)) as Map<String, Object?>)['format'],
        sentItemListFormat,
      );
      final opened = openSentItem(ben, file);
      expect(opened.item.shopping, isTrue);
      expect(
        [for (final l in opened.item.lines!) '${l.text} ${l.reappear!.code}'],
        ['Eggs 2w', 'Milk none'],
      );
      final got = acceptSentItem(ben, opened.item)!;
      expect(shown(ben, got), ['Eggs', 'Milk']);
      expect(
        lineOf(ben, got, 'Eggs').reappear,
        Reappear.after(2, ReappearUnit.week),
      );
      expect(lineOf(ben, got, 'Milk').reappear, Reappear.unset);
      expect(Checklists(ben).byNote(got), isNull);
      expect(Notes(ben).byId(got)!.isUnsorted, isTrue);
    });

    test('an update adds, renames and takes away the sender\'s Lines and '
        'keeps the receiver\'s own and their checks', () {
      final note = shopping(ann, 'Shop\nMilk\nEggs', weekly: true);
      final got = acceptSentItem(ben, send(note).item)!;
      ShoppingLists(ben).check(idOf(ben, got, 'Eggs'), _wall);
      ShoppingLists(ben).add(got, 'Coffee', _wall);
      ShoppingLists(ann).rename(idOf(ann, note, 'Eggs'), 'Free-range eggs');
      ShoppingLists(ann).delete(idOf(ann, note, 'Milk'));
      ShoppingLists(ann).add(note, 'Tea', _wall);
      final opened = send(note);
      final changes = opened.changes!;
      expect(changes.makesShoppingList, isFalse);
      expect([for (final l in changes.linesAdded) l.text], ['Tea']);
      expect(
        [for (final r in changes.linesRenamed) '${r.before}>${r.after}'],
        ['Eggs>Free-range eggs'],
      );
      expect([for (final l in changes.linesRemoved) l.text], ['Milk']);
      acceptSentItem(ben, opened.item);
      expect(shown(ben, got), ['Coffee', 'Tea', '~Free-range eggs']);
    });

    test('a Line gone here is not added again', () {
      final note = shopping(ann, 'Shop\nMilk');
      final got = acceptSentItem(ben, send(note).item)!;
      final milk = idOf(ben, got, 'Milk');
      ShoppingLists(ben).setReappear(milk, Reappear.once);
      ShoppingLists(ben).check(milk, _wall);
      final opened = send(note);
      expect(opened.changes!.linesAdded, isEmpty);
      expect(opened.changes!.isEmpty, isTrue);
      acceptSentItem(ben, opened.item);
      expect(shown(ben, got), isEmpty);
    });

    test('a Note follows the sender into a Shopping List and out of it', () {
      final note = Notes(ann).capture('Shop\nMilk').id;
      final got = acceptSentItem(ben, send(note).item)!;
      ShoppingLists(ann).make(note);
      final made = send(note);
      expect(made.changes!.makesShoppingList, isTrue);
      expect(made.changes!.makesChecklist, isFalse);
      acceptSentItem(ben, made.item);
      expect(shown(ben, got), ['Milk']);
      ShoppingLists(ann).toPlain(note, _wall);
      final plain = send(note);
      expect(plain.changes!.makesPlain, isTrue);
      acceptSentItem(ben, plain.item);
      expect(ShoppingLists(ben).isShoppingList(got), isFalse);
    });

    test('a Checklist here stays one when the sender\'s is a Shopping '
        'List', () {
      final note = Notes(ann).capture('Shop\nMilk').id;
      final got = acceptSentItem(ben, send(note).item)!;
      Checklists(ben).make(got);
      ShoppingLists(ann).make(note);
      final opened = send(note);
      expect(opened.changes!.makesShoppingList, isFalse);
      expect(opened.changes!.linesAdded, isEmpty);
      acceptSentItem(ben, opened.item);
      expect(ShoppingLists(ben).isShoppingList(got), isFalse);
      expect(Checklists(ben).byNote(got)!.lines.single.text, 'Milk');
    });

    test('a file naming another list is no Sent Item', () {
      final note = shopping(ann, 'Shop\nMilk');
      final item = sentItemOf(ann, note);
      final payload = item.encode().replaceFirst(
        '"list":"shopping"',
        '"list":"pantry"',
      );
      expect(SentItem.parse(payload), isNull);
      expect(SentItem.parse(item.encode())!.shopping, isTrue);
    });
  });
}
