import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// Grooming's older versions and Notes of one subject (obf-1210), as
/// `grooming/tests.rs` checks the Rust core.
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

  List<GroomingGroup> search({Set<String> locked = const {}}) =>
      Grooming(store).search(wallClock: wall, locked: locked) ??
      (throw StateError('stopped'));

  /// The groups of [search] that merge, as plain data: the kind, why,
  /// the one kept, then the ids of their Notes; any other group by its
  /// kind alone.
  List<List<String>> shown({Set<String> locked = const {}}) => [
    for (final group in search(locked: locked))
      switch (group) {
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
        Duplicates() => ['duplicates'],
        Junk() => ['junk'],
        ImportArea() => ['importArea'],
        SameName() => ['sameName'],
        SamePerson() => ['samePerson'],
        EmptyPlaces() => ['emptyPlaces'],
      },
  ];

  String capture(String text, {String? place, String? format}) =>
      notes.capture(text, place: place, format: format ?? TextFormats.plain).id;

  group('older versions', () {
    test('a Note with at least 80 % of the lines of another, of three or '
        'more, is an older version of it', () {
      final five = capture('Shed list\nRake\nHoe\nSpade\nGloves');
      final more = capture('Shed list\nRake\nHoe\nSpade\nTwine\nBucket');
      capture('Shed list\nRake\nHoe\nNails\nScrews\nWire');
      capture('Car\nOil');
      capture('Car\nOil\nTyres');
      expect(shown(), [
        ['olderVersions', 'lines', more, more, five],
      ]);
    });

    test('names that look like a copy', () {
      for (final (name, base) in [
        ('recipes (conflicted copy 2026-08-18)', 'recipes'),
        ("recipes (ada's conflicted copy 2026-08-18)", 'recipes'),
        ('notes.sync-conflict-20260818-123456-abcdefg', 'notes'),
        ('notes (1)', 'notes'),
        ('notes(12)', 'notes'),
        ('notes - copy', 'notes'),
        ('notes – kopie', 'notes'),
        ('notes copy 2', 'notes'),
        ('notes (copy)', 'notes'),
        ('copy of notes', 'notes'),
        ('kopie von notes', 'notes'),
        ('notes (1) (conflicted copy)', 'notes'),
        ('packing list 18-08-2026 (conflict 2)', 'packing list 18-08-2026'),
      ]) {
        expect(Grooming.uncopied(name), base, reason: name);
      }
      for (final name in [
        'conflict with landlord',
        'photocopy',
        'copyright 2026',
        'notes (0)',
        'notes (100)',
        'chapter 2',
        'copy',
        '(1)',
        '',
      ]) {
        expect(Grooming.uncopied(name), isNull, reason: name);
      }
    });

    test('a conflict copy and a dated one are versions of the Note of their '
        'name; a Note in a locked Area is kept first', () {
      final secrets = places.addArea('Secrets').id;
      final recipes = capture('Recipes\nPancakes: flour, milk, eggs');
      final copy = capture(
        'Recipes (conflicted copy 2026-08-18)\nPancakes: flour, milk',
      );
      final list = capture('Packing list\nSocks\nShirt', place: secrets);
      final dated = capture('Packing list 18-08-2026 (conflict 2)\nSocks');
      capture('Conflict with landlord\nRent');
      expect(shown(), [
        ['olderVersions', 'copyName', copy, copy, recipes],
        ['olderVersions', 'copyName', dated, dated, list],
      ]);
      expect(shown(locked: {secrets}), [
        ['olderVersions', 'copyName', copy, copy, recipes],
        ['olderVersions', 'copyName', list, list, dated],
      ]);
    });

    test('a copy joins no title more than five Notes have, and keeps the '
        'date at its end unless it is a conflict', () {
      for (var day = 1; day <= 6; day++) {
        capture('Journal\nDay $day');
      }
      capture('Journal (1)\nDay 7');
      capture('Tax\nForms');
      capture('Tax 2025 (1)\nReceipts');
      expect(shown(), isEmpty);
    });

    test('exact duplicates are found once, as duplicates', () {
      capture('Plan\nA\nB\nC');
      capture('Plan\nA\nB\nC');
      capture('Plan\nA\nB\nC\nD');
      expect(shown(), [
        ['duplicates'],
      ]);
    });
  });

  group('one subject', () {
    test('the same title or the same tags, not rare words (obf-1272); the '
        'diary rule; a Shared Area takes no part', () {
      final diary = places.addArea('Diary').id;
      final family = store.share(places.addArea('Family').id);
      final boiler = capture('Boiler service\nCalled Mr Grant');
      final again = capture('Boiler Service!\nPart ordered', place: diary);
      capture('Boiler service\nOld quote', place: family);
      capture('Journal\nRainy', place: diary);
      now = now.add(const Duration(days: 1));
      capture('Journal\nSunny', place: diary);
      final bank = capture('Call the bank #money #house');
      final insurance = capture('Insurance due #house #money\nMarch');
      capture(
        'Lighthouse budget\nBrandt carpentry quote, scaffolding rental, '
        'Kessler permit, Juniper lane',
      );
      capture(
        'Call Brandt about the scaffolding\nKessler permit due, Juniper lane '
        'access, lighthouse paint',
      );
      expect(shown(), [
        ['oneSubject', 'title', again, again, boiler],
        ['oneSubject', 'tags', insurance, insurance, bank],
      ]);
    });

    test('a group holds at most 10 Notes, joined by title before tags, '
        'and names the reason most of them share (obf-1272)', () {
      // Four titles of four Notes each; the i-th Note of every title has
      // the tags of row i. By title they are four groups of four, by tags
      // they chain all 16 together; at most 10 join, titles first.
      for (final title in ['Alpha', 'Bravo', 'Charlie', 'Delta']) {
        for (var i = 0; i < 4; i++) {
          capture('$title plan\nstep #row$i #shed');
        }
      }
      final groups = Grooming(store)
          .search(wallClock: (utc) => utc)!
          .whereType<OneSubject>()
          .toList();
      expect([for (final g in groups) g.notes.length], [8, 8]);
      expect(
        [for (final g in groups) g.why],
        [SubjectWhy.title, SubjectWhy.title],
      );
    });

    test('Logins are never one subject, whatever they share (obf-1216); a '
        'Checklist is never one with a Plain Note', () {
      final logins = Logins(store);
      String login(String name, String user, String address) {
        final id = capture(name);
        logins.make(id);
        logins.setUsername(id, user);
        logins.setPassword(id, 'pass $name');
        logins.setAddresses(id, [address]);
        return id;
      }

      login('Bank', 'ada', 'https://www.bank.example/login');
      login('Bank 2', 'Ada', 'bank.example');
      login('Bank', 'bob', 'bank.example');
      login('App', 'ada', 'androidapp://com.bank.app');
      login('App 2', 'ada', 'androidapp://COM.BANK.APP');
      final checklist = capture('Holiday\nPack');
      Checklists(store).make(checklist);
      capture('Holiday\nFlights booked');
      login('Bank 3', '', 'bank.example');
      login('Bank 4', '', 'bank.example');
      expect(shown(), isEmpty);
    });

    test('a Login holding a passkey is never offered to merge', () {
      final logins = Logins(store);
      String login(String name) {
        final id = capture(name);
        logins.make(id);
        logins.setUsername(id, 'ada');
        logins.setAddresses(id, ['bank.example']);
        return id;
      }

      final keyed = login('Bank');
      login('Bank 2');
      store.append(keyed, LoginKeys.passkey('cred-1'), '{}');
      expect(shown(), isEmpty);
    });
  });

  group('merge a group', () {
    test('merges into the one kept: Reminders follow, links point at it', () {
      final shorter = capture(
        'Garden plan\nTomatoes by the wall\nBeans along the fence\nHerbs',
      );
      final longer = capture(
        'Garden plan\nTomatoes by the wall\nBeans along the fence\nHerbs\n'
        'Water at seven',
      );
      final routine = Routines(store)
          .spawn(shorter, Schedule(start: Day(2026, 12, 1)));
      final link = AppLink(AppLinkKind.note, shorter).url;
      final pointing = capture(
        'See [the plan]($link)',
        format: TextFormats.markdown,
      );
      final group = search().single as OlderVersions;
      expect(group.keep, longer);
      expect(Grooming(store).mergeGroup(group), [shorter]);
      expect(notes.byId(shorter)?.mergedInto, longer);
      expect(Routines(store).note(routine)?.id, longer);
      expect(
        notes.byId(pointing)?.text,
        'See [the plan](${AppLink(AppLinkKind.note, longer).url})',
      );
      expect([for (final s in notes.sections(longer)) s.id], [shorter]);
      expect(search(), isEmpty);
    });

    test('a group grown stale merges less, never more', () {
      final family = store.share(places.addArea('Family').id);
      final one = capture('Plan\nA\nB\nC');
      final two = capture('Plan\nA\nB\nC\nD');
      final three = capture('Plan\nA\nB\nC\nD\nE');
      final four = capture('Plan\nA\nB\nC\nD\nE\nF');
      final group = search().first as OlderVersions;
      expect(group.keep, four);
      expect([for (final n in group.notes) n.id], [four, one, two, three]);
      notes.edit(one, 'Plan\nchanged');
      notes.file(two, family);
      expect(Grooming(store).mergeGroup(group), [three]);
      expect(notes.byId(one)?.isMerged, isFalse);
      expect(notes.byId(two)?.isMerged, isFalse);
      notes.trash(four);
      expect(Grooming(store).mergeGroup(group), isEmpty);
    });
  });

  test('words are runs of letters and digits, the same in both cores', () {
    expect(Grooming.words('a-b c×d éf 1.5 x🙂y'), [
      'a',
      'b',
      'c',
      'd',
      'éf',
      '1',
      '5',
      'x',
      'y',
    ]);
  });
}
