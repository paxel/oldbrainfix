import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'remove_media_test.dart' show syncAll;
import 'shared_areas_test.dart' show exchange, ticking;

/// The wall clock an hour ahead of UTC.
DateTime _wall(DateTime utc) => utc.add(const Duration(hours: 1));

void main() {
  late DateTime Function() clock;
  late Store ann;
  late Notes notes;

  setUp(() {
    clock = ticking();
    ann = Store.inMemory(clock: clock)..applyProfileDefaults(name: 'Ann');
    notes = Notes(ann);
  });
  tearDown(() => ann.close());

  String checklist(String text, {String? place}) {
    final id = notes.capture(text, place: place).id;
    Checklists(ann).make(id);
    return id;
  }

  String shopping(String text, {String? place}) {
    final id = notes.capture(text, place: place).id;
    ShoppingLists(ann).make(id);
    return id;
  }

  String login(String text) {
    final id = notes.capture(text).id;
    Logins(ann).make(id);
    return id;
  }

  String tally(String name) {
    final id = notes.capture(name).id;
    Tallies(ann).addField(id, name: 'Reps');
    return id;
  }

  List<String> lines(String noteId) => [
    for (final l in Checklists(ann).byNote(noteId)?.lines ?? const <Line>[])
      '${l.inGroup ? '  ' : ''}${l.text}',
  ];

  List<String> shopped(String noteId) {
    final list = ShoppingLists(ann).byNote(noteId, _wall);
    return [
      for (final l in list?.lines ?? const <ShoppingLine>[])
        '${l.text}${l.struck ? ' (struck)' : ''}',
    ];
  }

  group('merging by Kind (obf-1236)', () {
    test('only the Kinds that fit merge, and the refused write nothing', () {
      final plain = notes.capture('Plain').id;
      final code = notes.capture('fn main() {}', format: TextFormats.code).id;
      final list = checklist('Packing\nSocks');
      final other = checklist('Trip\nTent');
      final shop = shopping('Groceries\nMilk');
      final shop2 = shopping('Market\nEggs');
      final bank = login('Bank\nuser: Ann\nhttps://www.bank.example/login');
      final same = login('Bank again\nuser:  ann \nhttps://bank.EXAMPLE/');
      final stranger = login('Bank\nuser: ben\nhttps://bank.example');
      final elsewhere = login('Shop\nuser: ann\nhttps://shop.example');
      final reps = tally('Push-ups');
      final sit = tally('Sit-ups');
      final session = notes.capture('Sport').id;
      Sessions(ann)
          .make(session, pool: [reps], count: 1, rule: SessionRule.rolling);
      for (final (from, into, may) in [
        (code, plain, true),
        (plain, code, true),
        (list, other, true),
        (shop, shop2, true),
        (bank, same, true),
        (same, bank, true),
        // A Checklist and a Shopping List into each other (obf-1351).
        (list, shop, true),
        (shop, list, true),
        // A Plain Note gives a list its lines (obf-1350); not back.
        (plain, list, true),
        (code, shop, true),
        (list, plain, false),
        (shop, plain, false),
        (bank, stranger, false),
        (bank, elsewhere, false),
        (bank, plain, false),
        (plain, bank, false),
        (reps, sit, false),
        (plain, reps, false),
        (reps, plain, false),
        (session, plain, false),
        (plain, session, false),
      ]) {
        expect(notes.mayMergeInto(from, into), may, reason: '$from $into');
        if (may) continue;
        final mark = ann.currentSeq();
        expect(() => notes.merge(from, into), throwsArgumentError);
        expect(() => notes.mergeAll([from], into), throwsArgumentError);
        expect(ann.entriesAfter(mark), isEmpty);
      }
      expect(
        [
          plain,
          list,
          shop,
          bank,
          reps,
          session,
          'note:none',
        ].map(notes.kindMerges),
        [true, true, true, true, false, false, false],
      );
      // Merged before, in a version that merged any Kinds: still a
      // Section, and undone.
      ann.append(reps, NoteKeys.merged, plain);
      expect(notes.sections(plain).map((s) => s.id), [reps]);
      notes.undoMerge(reps);
      expect(notes.byId(reps)?.isMerged, isFalse);
    });

    test('a username or an address alone is no account', () {
      final none = login('Bank\nhttps://bank.example');
      final also = login('Bank\nhttps://bank.example');
      final app = login('Bank\nuser: ann\nandroidapp://com.bank');
      final appToo = login('Bank\nuser: ann\nandroidapp://com.bank');
      expect(notes.mayMergeInto(none, also), isFalse);
      expect(notes.mayMergeInto(app, appToo), isFalse);
    });

    test('a Login merged into its account keeps its password to itself', () {
      final bank = login('Bank\nuser: ann\nhttps://bank.example');
      final same = login('Bank again\nuser: ann\nhttps://bank.example');
      Logins(ann)
        ..setPassword(bank, 'kept')
        ..setPassword(same, 'hunter2');
      notes.merge(same, bank);
      expect(Logins(ann).byNote(bank)?.password, 'kept');
      final section = notes.sections(bank).single;
      expect(section.id, same);
      expect(section.text, isNot(contains('hunter2')));
      notes.undoMerge(same);
      expect(Logins(ann).byNote(same)?.password, 'hunter2');
      expect(Logins(ann).byNote(bank)?.password, 'kept');
    });

    test('a Checklist gives its Lines, groups and checks along', () {
      final into = checklist('Packing\nSocks\nShirts\n  Blue');
      final from = checklist('More\nTent\n  Pegs\n✓ Lamp');
      final moved = Checklists(ann).byNote(from)!.lines;
      final mark = ann.currentSeq();
      notes.merge(from, into);
      final making = parseListKind(ann.current(into, ChecklistKeys.kind));
      expect(ann.entriesAfter(mark).map((e) => (e.entity, e.field, e.value)), [
        (from, NoteKeys.merged, into),
        for (final (i, l) in moved.indexed) ...[
          (l.id, ChecklistKeys.note, into),
          (l.id, ChecklistKeys.made, making?.making),
          (l.id, ChecklistKeys.order, ['Y', 'Z', 'a'][i]),
          (l.id, ChecklistKeys.from, from),
        ],
      ]);
      expect(lines(into), [
        'Socks',
        'Shirts',
        '  Blue',
        'Tent',
        '  Pegs',
        'Lamp',
      ]);
      expect(
        Checklists(ann).byNote(into)!.line(moved.last.id)?.checked,
        isTrue,
      );
      expect(notes.byId(from)?.mergedInto, into);
      expect(notes.sections(into).map((s) => s.id), [from]);

      Checklists(ann).add(from, 'Added later');
      notes.undoMerge(from);
      expect(lines(into), ['Socks', 'Shirts', '  Blue']);
      // The Lines back are in their places again, before the one added
      // to the empty source after the Merge.
      expect(lines(from), ['Tent', '  Pegs', 'Lamp', 'Added later']);
      for (final l in moved) {
        expect(ann.current(l.id, ChecklistKeys.from), isNull);
      }
    });

    test('a Shopping List gives the names the target has not', () {
      final lists = ShoppingLists(ann);
      final into = shopping('Groceries\nMilk\nBread\nCheese');
      final from = shopping('Market\nmilk \nEggs\nBREAD\ncheese');
      final target = lists.byNote(into, _wall)!;
      final source = lists.byNote(from, _wall)!;
      // A time set, as a new Line is Once (obf-1356).
      for (final line in [
        target.lines.first,
        target.lines[2],
        source.lines[3],
      ]) {
        lists.setReappear(line.id, Reappear.after(1, ReappearUnit.week));
        lists.check(line.id, _wall);
      }
      notes.merge(from, into);
      // The open milk brings Milk back; the struck cheese leaves Cheese
      // struck.
      expect(shopped(into), ['Milk', 'Bread', 'Eggs', 'Cheese (struck)']);
      expect(lists.byNote(into, _wall)!.lines[2].id, source.lines[1].id);
      notes.undoMerge(from);
      expect(shopped(into), ['Milk', 'Bread', 'Cheese (struck)']);
      // The Line moved back is in its place again, before BREAD.
      expect(shopped(from), ['milk', 'Eggs', 'BREAD', 'cheese (struck)']);
    });

    test('several lists merge in one batch, and back', () {
      final into = checklist('Packing\nSocks');
      final a = checklist('A\nOne\nTwo');
      final b = checklist('B\nThree');
      notes.mergeAll([a, b], into);
      expect(lines(into), ['Socks', 'One', 'Two', 'Three']);
      notes.undoMergeAll([a, b]);
      expect(
        [lines(into), lines(a), lines(b)],
        [
          ['Socks'],
          ['One', 'Two'],
          ['Three'],
        ],
      );
    });

    test('a list merged in before goes back with its own Undo', () {
      final c = checklist('C\nSea');
      final b = checklist('B\nBee');
      final a = checklist('A\nAy');
      notes.merge(a, b);
      notes.merge(b, c);
      expect(lines(c), ['Sea', 'Bee', 'Ay']);
      notes.undoMerge(b);
      expect(
        [lines(c), lines(b)],
        [
          ['Sea'],
          ['Bee', 'Ay'],
        ],
      );
      notes.undoMerge(a);
      expect(
        [lines(b), lines(a)],
        [
          ['Bee'],
          ['Ay'],
        ],
      );
    });

    test('a group\'s first Line moved stays at the top', () {
      final into = checklist('Packing\nSocks');
      final from = checklist('More\nTent');
      final [tent] = Checklists(ann).byNote(from)!.lines;
      // As another Device may leave it: the first Line under nothing.
      ann.append(tent.id, ChecklistKeys.indent, 'true');
      notes.merge(from, into);
      expect(lines(into), ['Socks', 'Tent']);
    });
  });

  group('a Plain Note into a list (obf-1350)', () {
    test('each line of its text becomes a Line; Undo takes them out and '
        'gives the text back', () {
      final into = checklist('Packing\nSocks');
      final plain = notes.capture('Camping\n\n  Tent \n\nLamp').id;
      final before = ann.current(plain, NoteKeys.text);
      notes.merge(plain, into);
      expect(lines(into), ['Socks', 'Camping', 'Tent', 'Lamp']);
      expect(notes.byId(plain)?.mergedInto, into);
      // Its Section does not repeat them.
      final section = notes.sections(into).single;
      expect(section.id, plain);
      expect(section.text, isEmpty);
      final made = Checklists(ann).byNote(into)!.lines.skip(1);
      expect(made.map((l) => ann.current(l.id, ChecklistKeys.from)).toSet(), {
        plain,
      });

      Checklists(ann).check(made.first.id);
      notes.undoMerge(plain);
      expect(lines(into), ['Socks']);
      expect(ann.current(plain, NoteKeys.text), before);
      expect(notes.byId(plain)?.text, 'Camping\n\n  Tent \n\nLamp');
      expect(notes.sections(into), isEmpty);
    });

    test('a formatted text gives its lines as they read', () {
      final into = checklist('Packing\nSocks');
      final plain = notes
          .capture('# Trip\n\n**Tent**', format: TextFormats.markdown)
          .id;
      notes.merge(plain, into);
      expect(lines(into), ['Socks', 'Trip', 'Tent']);
    });

    test('into a Shopping List a name it has is not added twice, a struck '
        'one comes back', () {
      final lists = ShoppingLists(ann);
      final into = shopping('Groceries\nMilk\nBread');
      final bread = lists.byNote(into, _wall)!.lines[1];
      lists.setReappear(bread.id, Reappear.after(1, ReappearUnit.week));
      lists.check(bread.id, _wall);
      lists.setNewReappear(into, Reappear.after(2, ReappearUnit.day));
      final plain = notes.capture('Market\nmilk\nbread\nEggs').id;
      notes.merge(plain, into);
      expect(shopped(into), ['Milk', 'Bread', 'Market', 'Eggs']);
      final eggs = lists.byNote(into, _wall)!.lines.last;
      expect(eggs.reappear, Reappear.after(2, ReappearUnit.day));
      notes.undoMerge(plain);
      expect(shopped(into), ['Milk', 'Bread']);
      expect(notes.byId(plain)?.text, 'Market\nmilk\nbread\nEggs');
    });

    test('several Notes and a list merge in one batch, and back', () {
      final into = checklist('Packing\nSocks');
      final list = checklist('A\nOne');
      final plain = notes.capture('Two\nThree').id;
      notes.mergeAll([list, plain], into);
      expect(lines(into), ['Socks', 'One', 'Two', 'Three']);
      notes.undoMergeAll([list, plain]);
      expect(
        [lines(into), lines(list)],
        [
          ['Socks'],
          ['One'],
        ],
      );
      expect(notes.byId(plain)?.text, 'Two\nThree');
    });

    test('text typed into its Section after the Merge stays at Undo', () {
      final into = checklist('Packing\nSocks');
      final plain = notes.capture('Tent').id;
      notes.merge(plain, into);
      notes.editSection(plain, 'Lamp too');
      notes.undoMerge(plain);
      expect(lines(into), ['Socks']);
      expect(notes.byId(plain)?.text, 'Lamp too');
    });

    test('Merge as a Section (#311) leaves the text and makes no Line', () {
      final into = shopping('Groceries\nMilk');
      final voice = notes.capture('Eggs').id;
      notes.mergeAsSection(voice, into);
      expect(shopped(into), ['Milk']);
      expect(notes.sections(into).single.text, 'Eggs');
    });
  });

  group('a Checklist and a Shopping List into each other (obf-1351)', () {
    test('a Checklist gives a Shopping List flat Lines with its time for '
        'new Lines; a ticked one with Once stays; Undo gives them back as '
        'they were', () {
      final lists = ShoppingLists(ann);
      final into = shopping('Groceries\nMilk');
      final from = checklist('Party\nSnacks\n  Chips\n  Nuts\nCups\nmilk');
      final cups = Checklists(ann).byNote(from)!.lines[3];
      Checklists(ann).check(cups.id);
      notes.merge(from, into);
      // Once is what new Lines get: the ticked Cups stays behind; milk
      // is a name the list has.
      expect(shopped(into), ['Milk', 'Snacks', 'Chips', 'Nuts']);
      for (final line in lists.byNote(into, _wall)!.lines) {
        expect(line.reappear, Reappear.once, reason: line.text);
        expect(ann.current(line.id, ChecklistKeys.indent), isNull);
      }
      notes.undoMerge(from);
      expect(shopped(into), ['Milk']);
      expect(lines(from), ['Snacks', '  Chips', '  Nuts', 'Cups', 'milk']);
      final chips = Checklists(ann).byNote(from)!.lines[1];
      expect(ann.current(chips.id, ShoppingKeys.reappear), isNull);
      expect(Checklists(ann).byNote(from)!.lines[3].checked, isTrue);
    });

    test('a ticked Line comes struck where the list gives new Lines a '
        'time', () {
      final lists = ShoppingLists(ann);
      final into = shopping('Groceries\nMilk');
      lists.setNewReappear(into, Reappear.after(1, ReappearUnit.week));
      final from = checklist('Party\nCups');
      Checklists(ann).check(Checklists(ann).byNote(from)!.lines.first.id);
      notes.merge(from, into);
      expect(shopped(into), ['Milk', 'Cups (struck)']);
      final cups = lists.byNote(into, _wall)!.lines.last;
      expect(cups.reappear, Reappear.after(1, ReappearUnit.week));
    });

    test('a Shopping List gives a Checklist its Lines without their '
        'times; a gone one stays; Undo gives the times back', () {
      final lists = ShoppingLists(ann);
      final into = checklist('Packing\nSocks');
      final from = shopping('Groceries\nMilk\nBread\nEggs');
      final shop = lists.byNote(from, _wall)!.lines;
      final (milk, bread, eggs) = (shop[0], shop[1], shop[2]);
      lists.setReappear(bread.id, Reappear.after(1, ReappearUnit.week));
      lists.check(bread.id, _wall);
      // Once: gone when checked.
      lists.check(eggs.id, _wall);
      notes.merge(from, into);
      expect(lines(into), ['Socks', 'Milk', 'Bread']);
      expect(Checklists(ann).byNote(into)!.lines.last.checked, isTrue);
      expect(ann.current(milk.id, ShoppingKeys.reappear), isNull);
      expect(ann.current(bread.id, ShoppingKeys.reappear), isNull);
      notes.undoMerge(from);
      expect(lines(into), ['Socks']);
      expect(
        ann.current(bread.id, ShoppingKeys.reappear),
        Reappear.after(1, ReappearUnit.week).code,
      );
      expect(ann.current(milk.id, ShoppingKeys.reappear), Reappear.once.code);
      expect(ann.current(eggs.id, ChecklistKeys.note), from);
    });
  });

  group('Lines and Shared Areas (obf-1236)', () {
    late Store ben;
    late String area;

    setUp(() {
      ben = Store.inMemory(clock: clock)..applyProfileDefaults(name: 'Ben');
      area = ann.share(Places(ann).addArea('Office').id);
      exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
    });
    tearDown(() => ben.close());

    test('a list does not take Lines across the edge of a Shared Area', () {
      final home = Places(ann).addArea('Home').id;
      final shared = checklist('Office\nToner', place: area);
      final sharedToo = checklist('Desk\nPens', place: area);
      final own = checklist('Home\nBulbs', place: home);
      final loose = checklist('Loose\nTape');
      final ownToo = shopping('Shop\nMilk', place: home);
      final looseToo = shopping('Loose\nEggs');
      for (final (from, into, may) in [
        (shared, own, false),
        (own, shared, false),
        (loose, shared, false),
        (shared, sharedToo, true),
        (own, loose, true),
        (looseToo, ownToo, true),
      ]) {
        expect(notes.mayMergeInto(from, into), may, reason: '$from $into');
      }
      expect(() => notes.merge(shared, own), throwsArgumentError);
      expect(lines(own), ['Bulbs']);
      notes.merge(shared, sharedToo);
      syncAll(ann, ben);
      expect(Checklists(ben).byNote(sharedToo)?.lines.map((l) => l.text), [
        'Pens',
        'Toner',
      ]);
    });
  });

  group('each Section\'s own format (obf-1236)', () {
    test('a Section is put in its own format and language', () {
      final note = notes.capture('Notes');
      final amend = notes.amend(note.id, 'let x = 1;');
      final other = notes.capture('fn main() {}');
      notes.merge(other.id, note.id);
      notes.setFormat(amend.id, TextFormats.code);
      notes.setCodeLanguage(amend.id, 'source.rust');
      notes.setFormat(other.id, TextFormats.markdown);
      final sections = {for (final s in notes.sections(note.id)) s.id: s};
      expect(sections[amend.id]?.textFormat, TextFormats.code);
      expect(sections[amend.id]?.codeLanguage, 'source.rust');
      expect(sections[other.id]?.textFormat, TextFormats.markdown);
      expect(sections[other.id]?.codeLanguage, isNull);
      expect(notes.byId(note.id)?.textFormat, TextFormats.plain);
      expect(notes.byId(note.id)?.codeLanguage, isNull);
      expect(notes.sectionsOf([note.id])[note.id]?.map((s) => s.codeLanguage), [
        sections.values.first.codeLanguage,
        sections.values.last.codeLanguage,
      ]);
      // Formatted never goes back to plain; the same writes nothing.
      final mark = ann.currentSeq();
      notes.setFormat(other.id, TextFormats.plain);
      notes.setCodeLanguage(amend.id, 'source.rust');
      expect(ann.entriesAfter(mark), isEmpty);
      notes.setCodeLanguage(amend.id, '');
      expect(notes.section(amend.id)?.codeLanguage, isNull);
    });

    test('another person\'s Section is not theirs to format', () {
      final ben = Store.inMemory(clock: clock)
        ..applyProfileDefaults(name: 'Ben');
      addTearDown(ben.close);
      final area = ann.share(Places(ann).addArea('Office').id);
      exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
      final note = notes.capture('Toner', place: area);
      final amend = notes.amend(note.id, 'Order two');
      syncAll(ann, ben);
      final bens = Notes(ben);
      expect(bens.mayEditSection(amend.id), isFalse);
      expect(
        () => bens.setFormat(amend.id, TextFormats.code),
        throwsStateError,
      );
      expect(
        () => bens.setCodeLanguage(amend.id, 'source.rust'),
        throwsStateError,
      );
    });
  });

  group('Split to own Note (obf-1236)', () {
    test('the marked lines become a Note where the Note lies', () {
      final home = Places(ann).addArea('Home').id;
      final note = notes.capture(
        'Shopping\nMilk\nEggs\n\nCall Mum\n\nBread',
        place: home,
      );
      final start = note.text.indexOf('Call');
      final made = notes.splitToOwnNote(note.id, start, start + 8);
      expect(made.text, 'Call Mum');
      expect(made.place, home);
      expect(made.textFormat, TextFormats.plain);
      expect(notes.byId(note.id)?.text, 'Shopping\nMilk\nEggs\n\nBread');
      expect(ann.current(made.id, NoteKeys.nudge), isNull);
    });

    test('a whole line goes without a gap, a part of one in place', () {
      final note = notes.capture('One\nTwo\nThree');
      final two = note.text.indexOf('Two');
      expect(notes.splitToOwnNote(note.id, two, two + 4).text, 'Two');
      expect(notes.byId(note.id)?.text, 'One\nThree');
      final words = notes.capture('Buy milk and bread');
      final at = words.text.indexOf(' and');
      notes.splitToOwnNote(words.id, at, at + 4);
      expect(notes.byId(words.id)?.text, 'Buy milk bread');
    });

    test('a formatted part takes its boxes as they show, with new ids', () {
      final note = notes.capture(
        'Tasks\n\n- ☐ Paint\n- ☐ Fix 🧠 door\n\nDone',
        format: TextFormats.markdown,
      );
      final boxes = notes.byId(note.id)!.boxes;
      Boxes(ann).tick(note.id, boxes.last.id, BoxState.done);
      final text = notes.byId(note.id)!.text;
      final start = text.indexOf('- ');
      final made = notes.splitToOwnNote(
        note.id,
        start,
        text.indexOf('\n\nDone'),
      );
      expect(made.textFormat, TextFormats.markdown);
      expect(made.shownText, '- ☐ Paint\n- ✅ Fix 🧠 door');
      expect(made.boxes.map((b) => b.id), isNot(contains(boxes.first.id)));
      expect(made.boxes, hasLength(2));
      expect(notes.byId(note.id)?.text, 'Tasks\n\nDone');
    });

    test('a Section\'s part goes where its Note lies, in its format', () {
      final home = Places(ann).addArea('Home').id;
      final note = notes.capture('Project', place: home);
      final amend = notes.amend(note.id, 'fn a() {}\n\nfn b() {}');
      notes.setFormat(amend.id, TextFormats.code);
      notes.setCodeLanguage(amend.id, 'source.rust');
      final text = notes.section(amend.id)!.text;
      final made = notes.splitToOwnNote(
        amend.id,
        text.indexOf('fn b'),
        text.length,
      );
      expect(made.text, 'fn b() {}');
      expect(made.textFormat, TextFormats.code);
      expect(made.codeLanguage, 'source.rust');
      expect(made.place, home);
      expect(notes.section(amend.id)?.text, 'fn a() {}');
      final merged = notes.capture('Merged in\nTail');
      notes.merge(merged.id, note.id);
      final split = notes.splitToOwnNote(merged.id, 0, 9);
      expect(split.text, 'Merged in');
      expect(split.place, home);
      expect(notes.section(merged.id)?.text, 'Tail');
    });

    test('a Note Hidden from AI hands its mark on', () {
      final note = notes.capture('Secret\nPin 1234');
      ann.setHiddenFromAi(note.id, true);
      final made = notes.splitToOwnNote(note.id, 7, note.text.length);
      expect(ann.isMarkedHiddenFromAi(made.id), isTrue);
      final open = notes.capture('Open\nWords');
      final amend = notes.amend(open.id, 'Kept\nAside');
      ann.setHiddenFromAi(open.id, true);
      final fromSection = notes.splitToOwnNote(amend.id, 5, 10);
      expect(ann.isMarkedHiddenFromAi(fromSection.id), isTrue);
      final plain = notes.capture('Plain\nWords');
      expect(
        ann.isMarkedHiddenFromAi(notes.splitToOwnNote(plain.id, 6, 11).id),
        isFalse,
      );
    });

    test('an image placed in the part stays in the text', () {
      final note = notes.capture('Garden', format: TextFormats.markdown);
      final hash = notes.addPhoto(note.id, _png);
      final image = '![Rose](photo:$hash)';
      notes.edit(note.id, 'Garden\n\nRoses\n$image\nWater them\n\nEnd');
      final text = notes.byId(note.id)!.text;
      final made = notes.splitToOwnNote(
        note.id,
        text.indexOf('Roses'),
        text.indexOf('\n\nEnd'),
      );
      expect(made.text, 'Roses\nWater them');
      expect(made.photos, isEmpty);
      expect(notes.byId(note.id)?.text, 'Garden\n\n$image\n\nEnd');
    });

    test('what may not be split is refused and writes nothing', () {
      final note = notes.capture('Just this');
      final list = checklist('Packing\nSocks');
      final emoji = notes.capture('Brain 🧠 here');
      final trashed = notes.capture('Gone\nWords');
      notes.trash(trashed.id);
      final mark = ann.currentSeq();
      final pair = emoji.text.indexOf('🧠') + 1;
      for (final (id, start, end) in [
        (note.id, 0, note.text.length),
        (note.id, 2, 2),
        (note.id, 4, 5),
        (note.id, -1, 3),
        (note.id, 0, 99),
        (list, 0, 3),
        (emoji.id, pair, pair + 3),
        (trashed.id, 0, 4),
        ('note:none', 0, 1),
      ]) {
        expect(
          () => notes.splitToOwnNote(id, start, end),
          throwsA(isA<Error>()),
          reason: '$id $start $end',
        );
      }
      expect(ann.entriesAfter(mark), isEmpty);
    });
  });
}

/// The start of a PNG.
final _png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 9]);
