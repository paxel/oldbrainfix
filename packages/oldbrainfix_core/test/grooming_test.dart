import 'dart:convert';
import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;
import 'shared_areas_test.dart' show exchange, ticking;

/// Grooming (obf-1209), as `grooming/tests.rs` checks the Rust core.
void main() {
  late Store store;
  late Notes notes;
  late Places places;
  var now = DateTime.utc(2026, 11, 3, 8);

  setUp(() {
    now = DateTime.utc(2026, 11, 3, 8);
    store = Store.inMemory(
      clock: () => now = now.add(const Duration(seconds: 1)),
    );
    notes = Notes(store);
    places = Places(store);
  });
  tearDown(() => store.close());

  DateTime wall(DateTime utc) => utc;

  List<GroomingGroup> search({
    Set<String> closed = const {},
    Set<String> locked = const {},
  }) =>
      Grooming(store).search(wallClock: wall, closed: closed, locked: locked) ??
      (throw StateError('stopped'));

  /// The groups of [search] as plain data: the ids of their Notes, the
  /// one kept or the kind of junk first.
  List<List<String>> shown({
    Set<String> closed = const {},
    Set<String> locked = const {},
  }) => [
    for (final group in search(closed: closed, locked: locked))
      switch (group) {
        Duplicates(:final keep, :final notes) => [
          'duplicates',
          keep,
          for (final n in notes) n.id,
        ],
        Junk(:final kind, :final notes) => [
          kind.name,
          for (final n in notes) n.id,
        ],
        ImportArea(:final areaId, :final count) => [
          'importArea',
          areaId,
          '$count',
        ],
        OlderVersions(:final why, :final keep, :final notes) => [
          'olderVersions',
          why.name,
          keep,
          for (final n in notes) n.id,
        ],
        OneSubject(:final why, :final keep, :final notes) => [
          'oneSubject',
          why.name,
          keep,
          for (final n in notes) n.id,
        ],
        SameName(:final keep, :final other, :final mergeable) => [
          'sameName',
          keep,
          other,
          '$mergeable',
        ],
      },
  ];

  String capture(String text, {String? place, String? format}) =>
      notes.capture(text, place: place, format: format ?? TextFormats.plain).id;

  group('duplicates', () {
    test('the same text in different places is one group; the one in a '
        'locked Area is kept first, then the oldest', () {
      final keep = places.addArea('Keep').id;
      final secrets = places.addArea('Secrets').id;
      final old = capture('License ABC-123', place: keep);
      final locked = capture('License ABC-123\r\n', place: secrets);
      final loose = capture('  License ABC-123');
      capture('License ABC-124');
      expect(shown(), [
        ['duplicates', old, old, locked, loose],
      ]);
      expect(shown(locked: {secrets}), [
        ['duplicates', locked, locked, old, loose],
      ]);
    });

    test('the same text in another format, with a recording or with an Amend '
        'is no duplicate', () {
      capture('Shed');
      capture('Shed', format: TextFormats.markdown);
      notes.capture(
        'Gate',
        recordings: [
          Uint8List.fromList([1, 2, 3]),
        ],
      );
      capture('Gate');
      final amended = capture('Bike');
      capture('Bike');
      notes.amend(amended, 'Fixed');
      expect(shown(), isEmpty);
    });

    test('the same text in one place on different days is a diary', () {
      final diary = places.addArea('Diary').id;
      capture('Headache', place: diary);
      now = now.add(const Duration(days: 1));
      capture('Headache', place: diary);
      capture('Headache', place: places.addArea('Health').id);
      expect(shown(), isEmpty);
      final twice = capture('Slept well', place: diary);
      final again = capture('Slept well', place: diary);
      expect(shown(), [
        ['duplicates', twice, twice, again],
      ]);
    });

    test('lists are duplicates only when their Lines match too', () {
      final checklists = Checklists(store);
      String list(List<String> lines, {List<int> checked = const []}) {
        final id = capture('Packing');
        checklists.make(id);
        for (final (i, line) in lines.indexed) {
          final made = checklists.add(id, line);
          if (checked.contains(i)) checklists.check(made);
        }
        return id;
      }

      final a = list(['Socks', 'Shirt']);
      final b = list(['Socks', 'Shirt']);
      list(['Socks', 'Towel']);
      list(['Socks', 'Shirt'], checked: [0]);
      final shopping = ShoppingLists(store);
      String shop(List<String> lines) {
        final id = capture('Groceries');
        shopping.make(id);
        for (final line in lines) {
          shopping.add(id, line, wall);
        }
        return id;
      }

      final c = shop(['Milk']);
      final d = shop(['Milk']);
      shop(['Eggs']);
      expect(shown(), [
        ['duplicates', a, a, b],
        ['duplicates', c, c, d],
      ]);
    });

    test('Logins are duplicates only with every field the same, the '
        'password too', () {
      final logins = Logins(store);
      String login(String name, String user, String pass, String address) {
        final id = capture(name);
        logins.make(id);
        logins.setUsername(id, user);
        logins.setPassword(id, pass);
        logins.setAddresses(id, [address]);
        return id;
      }

      final mail = login('Mail', 'ada', 'secret', 'mail.example');
      final again = login('Mail', 'ada', 'secret', 'mail.example');
      login('Mail', 'ada', 'other', 'mail.example');
      login('Mail', 'ada', 'secret', 'shop.example');
      expect(shown(), [
        ['duplicates', mail, mail, again],
      ]);
    });

    test('a Shared Area and a closed Area take no part', () {
      final household = store.share(places.addArea('Household').id);
      capture('Milk', place: household);
      capture('Milk', place: household);
      final locked = places.addArea('Locked').id;
      capture('Code 1234', place: locked);
      final open = capture('Code 1234');
      expect(shown(closed: {locked}), isEmpty);
      expect(shown(), hasLength(1));
      expect(shown().single.last, open);
    });
  });

  group('junk', () {
    test('empty Notes, empty Checklists and Checklists with every Line '
        'checked; not with a Reminder, a Line struck or an Amend', () {
      final checklists = Checklists(store);
      final shopping = ShoppingLists(store);
      final empty = capture('');
      final blank = capture(' \n ');
      final list = capture('');
      checklists.make(list);
      final done = capture('Trip');
      checklists.make(done);
      checklists.check(checklists.add(done, 'Socks'));
      final open = capture('Trip 2');
      checklists.make(open);
      checklists.add(open, 'Socks');
      final struck = capture('Groceries');
      shopping.make(struck);
      shopping.check(shopping.add(struck, 'Milk', wall), wall);
      final reminded = capture('');
      Routines(store).spawn(reminded, Schedule(start: Day(2026, 11, 20)));
      final amended = capture('');
      notes.amend(amended, 'Later words');
      expect(shown(), [
        ['empty', empty, blank, list],
        ['allChecked', done],
      ]);
    });

    test('Do it moves them to the Trash, but one that holds something now', () {
      final empty = capture('');
      final typed = capture('');
      final group = search().single as Junk;
      notes.edit(typed, 'Words after all');
      expect(Grooming(store).trashJunk(group, wallClock: wall), [empty]);
      expect(notes.byId(empty)?.isTrashed, isTrue);
      expect(notes.byId(typed)?.isTrashed, isFalse);
    });
  });

  group('keep a duplicate', () {
    test('moves the Reminders and points the links at the one kept', () {
      final keep = places.addArea('Keep').id;
      final secrets = places.addArea('Secrets').id;
      final old = capture('License ABC-123', place: keep);
      final kept = capture('License ABC-123', place: secrets);
      final routine = Routines(store)
          .spawn(old, Schedule(start: Day(2026, 12, 1)))
          .id;
      String link(String id) => AppLink(AppLinkKind.note, id).url;
      final upper = link(old).replaceFirst('oldbrainfix', 'OldBrainFix');
      final pointing = capture(
        'See [it](${link(old)}) and <$upper>',
        format: TextFormats.markdown,
      );
      final amended = capture('Notes', format: TextFormats.markdown);
      notes.amend(amended, '[Old](${link(old)})', format: TextFormats.markdown);
      final group = search(locked: {secrets}).single as Duplicates;
      expect(group.keep, kept);
      expect(notes.byId(kept)?.spawned, isFalse);
      expect(Grooming(store).keepDuplicate(group, wallClock: wall), [old]);
      expect(notes.byId(old)?.isTrashed, isTrue);
      expect(Routines(store).byId(routine)?.noteId, kept);
      expect(notes.byId(kept)?.spawned, isTrue);
      expect(
        notes.byId(pointing)?.text,
        'See [it](${link(kept)}) and <${link(kept)}>',
      );
      expect(notes.sections(amended).single.text, '[Old](${link(kept)})');
      expect([
        for (final n in Backlinks(store).to(kept)) n.id,
      ], containsAll([pointing, amended]));
      expect(Backlinks(store).to(old), isEmpty);
    });

    test('a group grown stale does less, never more', () {
      final first = capture('Gate code 4711');
      final second = capture('Gate code 4711');
      final third = capture('Gate code 4711');
      final group = search().single as Duplicates;
      expect(group.keep, first);
      notes.edit(third, 'Gate code 4712');
      expect(Grooming(store).keepDuplicate(group, wallClock: wall), [second]);
      expect(notes.byId(third)?.isTrashed, isFalse);
      notes.trash(first);
      final again = Duplicates(keep: first, notes: group.notes);
      expect(Grooming(store).keepDuplicate(again, wallClock: wall), isEmpty);
    });
  });

  test('relinked points only links to the Notes named, as written', () {
    final from = {'note:1'};
    expect(
      Grooming.relinked(
        '[a](oldbrainfix://note/note:1) [b](oldbrainfix://note/note:12) '
            '[c](OLDBRAINFIX://note/note%3A1) [d](oldbrainfix://area/note:1) '
            'oldbrainfix://note/note:1.',
        from,
        'note:9',
      ),
      '[a](oldbrainfix://note/note:9) [b](oldbrainfix://note/note:12) '
      '[c](oldbrainfix://note/note:9) [d](oldbrainfix://area/note:1) '
      'oldbrainfix://note/note:1.',
    );
  });

  group('import Areas', () {
    test('each Area an Import made is a group while Notes are left in it', () {
      final summary = Imports(store).folder('From Notes', [
        ImportFile('a.txt', DateTime.utc(2025, 1, 1), utf8.encode('Alpha')),
        ImportFile('b.txt', DateTime.utc(2025, 1, 2), utf8.encode('Beta')),
      ]);
      final area = summary.areaId ?? (throw StateError('no Area'));
      final made = now;
      places.addArea('Home');
      expect(shown(), [
        ['importArea', area, '2'],
      ]);
      final group = search().single as ImportArea;
      expect(group.name, 'From Notes');
      expect(group.since.isAfter(made), isFalse);
      expect(shown(closed: {area}), isEmpty);
      for (final note in notes.inside(area)) {
        notes.unfile(note.id);
      }
      expect(shown(), isEmpty);
    });

    test("the mark of an Import another person's Device wrote counts for "
        'nothing', () {
      final clock = ticking();
      final ann = device(clock, 'Ann');
      final ben = device(clock, 'Ben');
      final annPlaces = Places(ann);
      final household = ann.share(annPlaces.addArea('Household').id);
      exchange(ben, ann, inviting: Invite(household, role: AreaRole.member));
      final inbox = annPlaces.addArea('Inbox').id;
      Notes(ann).capture('Left here', place: inbox);
      final forged = [ben.append('note:forged', ImportKeys.importArea, inbox)];
      ann.applyEntries(forged, verifiedDevice: ben.deviceId);
      expect(
        ann.allEntries().map((e) => e.id),
        containsAll(forged.map((e) => e.id)),
      );
      expect(Grooming(ann).search(wallClock: wall), isEmpty);
      ann.append('note:own', ImportKeys.importArea, inbox);
      expect(Grooming(ann).search(wallClock: wall), hasLength(1));
    });
  });

  test('a stop ends the search with nothing', () {
    capture('Twice');
    capture('Twice');
    expect(Grooming(store).search(wallClock: wall, stop: () => true), isNull);
  });
}
