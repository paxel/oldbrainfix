import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/areas_screen.dart';
import 'package:oldbrainfix/src/dashboard_screen.dart';
import 'package:oldbrainfix/src/folder_platform.dart';
import 'package:oldbrainfix/src/grooming_screen.dart';
import 'package:oldbrainfix/src/import_run.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/photo_views.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_lock.dart';
import 'fake_photos.dart';

/// A runner whose job waits for [gate], so a test sees the page while
/// the search runs; then it runs on the store it is handed, asking the
/// stop's file as the app's runners do.
class _GatedRunner implements JobRunner {
  final gate = Completer<void>();
  final stops = <JobStop>[];

  @override
  Future<T> run<T>(
    Store store,
    LongWork<T> work,
    JobProgress progress,
    JobStop stop,
  ) async {
    stops.add(stop);
    await gate.future;
    return work(
      store,
      const NoFolders(),
      progress,
      () => File(stop.path).existsSync(),
    );
  }
}

/// Grooming on the phone (obf-1209): the place under Favourites on the
/// Areas list searches when opened, shows its groups with Do it and
/// Later, older versions and one subject merged by Do it (obf-1210),
/// asks for the fingerprint or PIN before searching the locked Areas,
/// and stops its search when left.
void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  late Store store;
  late Notes notes;
  late Places places;
  late FakeBiometrics biometrics;
  var now = DateTime.utc(2026, 12, 3, 9);

  setUp(() {
    now = DateTime.utc(2026, 12, 3, 9);
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true
      // Every section ticked, but in the tests of the ticks (obf-1271).
      ..groomingSections = {...GroomingSection.values};
    notes = Notes(store);
    places = Places(store);
    biometrics = FakeBiometrics();
  });
  tearDown(() => store.close());

  Finder key(String value) => find.byKey(ValueKey(value));

  /// The id of a Note of [text] captured a minute after the one before,
  /// so the first is the oldest, the one a group of duplicates keeps.
  String capture(String text, {String? place}) {
    now = now.add(const Duration(minutes: 1));
    return notes.capture(text, place: place).id;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// The app on the Dashboard, whose button opens Grooming (obf-1276,
  /// obf-1278).
  Future<void> openDashboard(WidgetTester tester, {JobRunner? runner}) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        lock: biometrics,
        jobRunner: runner,
        startOnDashboard: true,
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The place Grooming opened from the Dashboard, its search done.
  Future<void> openGrooming(WidgetTester tester) async {
    await openDashboard(tester);
    await tap(tester, key('dashboard-grooming'));
    expect(find.byType(GroomingScreen), findsOneWidget);
  }

  /// Opens the place while [runner] holds the search: the page shows.
  Future<void> openHeld(WidgetTester tester, _GatedRunner runner) async {
    await openDashboard(tester, runner: runner);
    await tester.tap(key('dashboard-grooming'));
    // The spinner never settles: the route's way in, then its first
    // frame, after which the search starts.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
  }

  /// "Doctor", locked behind the PIN, with "Pills" in it, and "Pills"
  /// Unsorted as well.
  ({String locked, String open}) lockedPills() {
    store.setPin('2468', iterations: 10);
    store.biometricsOn = true;
    final doctor = places.addArea('Doctor');
    final locked = capture('Pills', place: doctor.id);
    final open = capture('Pills');
    store.setAreaLocked(doctor.id, true);
    return (locked: locked, open: open);
  }

  testWidgets('opening shows "Searching…" until the search is in, then the '
      'groups; no count stands beside the place', (tester) async {
    final runner = _GatedRunner();
    final home = places.addArea('Home').id;
    final kept = capture('License ABC-123', place: home);
    final other = capture('License ABC-123');
    await openDashboard(tester, runner: runner);
    expect(
      find.descendant(
        of: key('dashboard-grooming'),
        matching: find.text(en.groomingTitle),
      ),
      findsOneWidget,
    );
    expect(
      tester.widget<DashboardButton>(key('dashboard-grooming')).count,
      isNull,
      reason: 'its name alone',
    );

    await tester.tap(key('dashboard-grooming'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text(en.groomingSearching), findsOneWidget);
    expect(key('grooming-duplicates-$kept'), findsNothing);

    runner.gate.complete();
    await tester.pumpAndSettle();
    expect(find.text(en.groomingSearching), findsNothing);
    expect(key('grooming-duplicates-$kept'), findsOneWidget);
    expect(find.text(en.groomingDuplicates(2)), findsOneWidget);
    expect(key('grooming-note-$kept'), findsOneWidget);
    expect(key('grooming-note-$other'), findsOneWidget);
    // The Note kept comes first.
    expect(
      tester.getTopLeft(key('grooming-note-$kept')).dy,
      lessThan(tester.getTopLeft(key('grooming-note-$other')).dy),
    );
  });

  testWidgets('only Same content is ticked at first; a tick searches '
      'again and is kept on this Device (obf-1271)', (tester) async {
    store.groomingSections = {GroomingSection.duplicates};
    final kept = capture('License ABC-123');
    capture('License ABC-123');
    capture('');
    await openGrooming(tester);
    expect(key('grooming-duplicates-$kept'), findsOneWidget);
    expect(find.text(en.groomingEmpty(1)), findsNothing);
    FilterChip chip(GroomingSection section) =>
        tester.widget(key('grooming-section-${section.name}'));
    expect(chip(GroomingSection.duplicates).selected, isTrue);
    expect(chip(GroomingSection.junk).selected, isFalse);

    await tap(tester, key('grooming-section-junk'));
    expect(find.text(en.groomingEmpty(1)), findsOneWidget);
    expect(store.groomingSections, {
      GroomingSection.duplicates,
      GroomingSection.junk,
    });

    await tap(tester, key('grooming-section-duplicates'));
    expect(key('grooming-duplicates-$kept'), findsNothing);
    expect(find.text(en.groomingEmpty(1)), findsOneWidget);
    expect(store.groomingSections, {GroomingSection.junk});
  });

  testWidgets('after Do it or Later the page goes to the top of the next '
      'group, the undo strip showing at once (obf-1273)', (tester) async {
    final kept = [
      for (var i = 0; i < 16; i++) capture('Passport number $i\nIn the drawer'),
    ];
    for (var i = 0; i < 16; i++) {
      capture('Passport number $i\nIn the drawer');
    }
    await openGrooming(tester);
    final list = find.byType(ListView);
    Future<void> showGroup(int i) async {
      await tester.scrollUntilVisible(
        key('grooming-do-duplicates-${kept[i]}'),
        200,
        scrollable: find
            .descendant(of: list, matching: find.byType(Scrollable))
            .first,
      );
      await tester.pumpAndSettle();
    }

    double topOf(int i) =>
        tester.getTopLeft(key('grooming-duplicates-${kept[i]}')).dy;

    await showGroup(4);
    await tap(tester, key('grooming-later-duplicates-${kept[4]}'));
    expect(topOf(5), closeTo(tester.getTopLeft(list).dy, 1));

    await showGroup(8);
    await tester.tap(key('grooming-do-duplicates-${kept[8]}'));
    // No slow slide: one frame shows the strip and the next group on top.
    await tester.pump();
    await tester.pump();
    expect(find.text(en.undoNoteTrashed), findsOneWidget);
    expect(topOf(9), closeTo(tester.getTopLeft(list).dy, 1));
  });

  testWidgets('Do it on duplicates keeps one and moves the other to the '
      'trash, offered back at the top', (tester) async {
    final home = places.addArea('Home').id;
    final kept = capture('License ABC-123', place: home);
    final other = capture('License ABC-123');
    await openGrooming(tester);

    await tap(tester, key('grooming-do-duplicates-$kept'));
    expect(notes.byId(kept)?.isTrashed, isFalse);
    expect(notes.byId(other)?.isTrashed, isTrue);
    expect(key('grooming-duplicates-$kept'), findsNothing);
    expect(find.text(en.groomingNothing), findsOneWidget);

    await tap(tester, find.text(en.undoNoteTrashed));
    expect(notes.byId(other)?.isTrashed, isFalse);
  });

  testWidgets('Later hides a group for this visit and changes nothing; it '
      'shows again when the place is opened again', (tester) async {
    final kept = capture('Gate code 4711');
    final other = capture('Gate code 4711', place: places.addArea('Home').id);
    await openGrooming(tester);

    await tap(tester, key('grooming-later-duplicates-$kept'));
    expect(key('grooming-duplicates-$kept'), findsNothing);
    expect(notes.byId(kept)?.isTrashed, isFalse);
    expect(notes.byId(other)?.isTrashed, isFalse);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, key('dashboard-grooming'));
    expect(key('grooming-duplicates-$kept'), findsOneWidget);
  });

  testWidgets('a tap on a card opens its Note', (tester) async {
    final kept = capture('Gate code 4711');
    capture('Gate code 4711', place: places.addArea('Home').id);
    await openGrooming(tester);

    await tap(tester, key('grooming-note-$kept'));
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  });

  testWidgets('Do it on empty Notes moves them to the trash; the top offers '
      'them back', (tester) async {
    final empty = capture('');
    final blank = capture(' \n ');
    final kept = capture('Words');
    await openGrooming(tester);
    expect(find.text(en.groomingEmpty(2)), findsOneWidget);

    await tap(tester, key('grooming-do-junk-empty'));
    expect(notes.byId(empty)?.isTrashed, isTrue);
    expect(notes.byId(blank)?.isTrashed, isTrue);
    expect(notes.byId(kept)?.isTrashed, isFalse);
    expect(find.text(en.groomingNothing), findsOneWidget);

    await tap(tester, find.text(en.undoNoteTrashed));
    expect(notes.byId(empty)?.isTrashed, isFalse);
    expect(notes.byId(blank)?.isTrashed, isFalse);
  });

  testWidgets('a Note that holds nothing reads Empty Note in its group, as '
      'on the desktop; a photo Note shows its photo (obf-1395)', (
    tester,
  ) async {
    final empty = capture('');
    // Two alike, captured on one day: a group of duplicates.
    String photoNote() {
      now = now.add(const Duration(minutes: 1));
      return notes.capture('', photos: [onePixelPng]).id;
    }

    final photos = [photoNote(), photoNote()];
    await openGrooming(tester);
    expect(find.text(en.groomingEmpty(1)), findsOneWidget);
    Finder inCard(String id, Finder finder) =>
        find.descendant(of: key('grooming-note-$id'), matching: finder);
    expect(en.groomingEmptyNote, 'Empty Note');
    expect(inCard(empty, find.text('Empty Note')), findsOneWidget);
    expect(inCard(empty, find.text(en.kindPlain)), findsNothing);
    for (final id in photos) {
      expect(key('grooming-note-$id'), findsOneWidget);
      expect(inCard(id, key('note-blank-name')), findsNothing);
      expect(inCard(id, find.byType(NotePhoto)), findsOneWidget);
    }
  });

  testWidgets('in German a Note that holds nothing reads Leere Notiz in its '
      'group (obf-1395)', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('de')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final empty = capture('');
    await openGrooming(tester);
    final de = lookupAppLocalizations(const Locale('de'));
    expect(de.groomingEmptyNote, 'Leere Notiz');
    expect(
      find.descendant(
        of: key('grooming-note-$empty'),
        matching: find.text('Leere Notiz'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('an import Area still holding Notes is a group whose Do it '
      'opens the Area and moves nothing', (tester) async {
    final summary = Imports(store).folder('From Notes', [
      ImportFile('a.txt', DateTime.utc(2025, 1, 1), utf8.encode('Alpha')),
      ImportFile('b.txt', DateTime.utc(2025, 1, 2), utf8.encode('Beta')),
    ]);
    final area = summary.areaId ?? (throw StateError('no Area'));
    await openGrooming(tester);
    expect(find.textContaining('From Notes: 2 Notes since'), findsOneWidget);

    await tap(tester, key('grooming-do-import-$area'));
    expect(find.byType(AreaScreen), findsOneWidget);
    expect(notes.inside(area), hasLength(2));
  });

  testWidgets('with a locked Area closed, the fingerprint given searches it '
      'too and keeps its Note first', (tester) async {
    final pills = lockedPills();
    await openGrooming(tester);
    expect(biometrics.asked, [en.groomingUnlock]);
    expect(key('grooming-duplicates-${pills.locked}'), findsOneWidget);
    expect(key('grooming-note-${pills.open}'), findsOneWidget);
  });

  testWidgets('with a locked Area closed, the unlock refused searches the '
      'open Areas only', (tester) async {
    final pills = lockedPills();
    biometrics.answer = false;
    await openDashboard(tester);
    await tap(tester, key('dashboard-grooming'));
    // Biometrics refused, the PIN given up as well.
    expect(key('pinField'), findsOneWidget);
    await tap(tester, find.text(en.cancel));

    expect(find.byType(GroomingScreen), findsOneWidget);
    expect(key('grooming-note-${pills.locked}'), findsNothing);
    expect(key('grooming-note-${pills.open}'), findsNothing);
    expect(find.text(en.groomingNothing), findsOneWidget);
  });

  testWidgets('leaving while it searches stops the search without an error', (
    tester,
  ) async {
    final runner = _GatedRunner();
    capture('Gate code 4711');
    capture('Gate code 4711', place: places.addArea('Home').id);
    await openHeld(tester, runner);
    expect(find.text(en.groomingSearching), findsOneWidget);

    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    final stop = runner.stops.single;
    expect(stop.raised, isTrue);

    runner.gate.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(GroomingScreen), findsNothing);
    expect(File(stop.path).existsSync(), isFalse, reason: 'cleared');
  });

  /// "Hobby", empty, with its Topic "Knitting"; "Home" holding a Note
  /// in its Topic "Kitchen", with "Attic" empty.
  ({String hobby, String knitting, String home, String kitchen, String attic})
  emptyPlaces() {
    final hobby = places.addArea('Hobby').id;
    final knitting = places.addTopic(hobby, 'Knitting').id;
    final home = places.addArea('Home').id;
    final kitchen = places.addTopic(home, 'Kitchen').id;
    final attic = places.addTopic(home, 'Attic').id;
    capture('Descale the kettle', place: kitchen);
    return (
      hobby: hobby,
      knitting: knitting,
      home: home,
      kitchen: kitchen,
      attic: attic,
    );
  }

  bool? ticked(WidgetTester tester, String id) =>
      tester.widget<Checkbox>(key('grooming-tick-$id')).value;

  testWidgets('empty Areas and Topics show as ticked rows; Do it asks once '
      'and deletes them, an Area with its Topics, and the group goes; Cancel '
      'deletes nothing (obf-1250)', (tester) async {
    final (:hobby, :knitting, :home, :kitchen, :attic) = emptyPlaces();
    await openGrooming(tester);

    expect(key('grooming-empty-places'), findsOneWidget);
    expect(find.text(en.groomingEmptyPlaces(2)), findsOneWidget);
    expect(find.text(en.groomingEmptyPlacesProposal), findsOneWidget);
    expect(key('grooming-place-$hobby'), findsOneWidget);
    expect(key('grooming-place-$attic'), findsOneWidget);
    // An empty Area's Topics go with it, unlisted.
    expect(key('grooming-place-$knitting'), findsNothing);
    expect(key('grooming-place-$home'), findsNothing);
    expect(key('grooming-place-$kitchen'), findsNothing);
    expect(
      find.descendant(
        of: key('grooming-place-$hobby'),
        matching: find.text(en.topicsGoToo),
      ),
      findsOneWidget,
    );
    // A Topic shows its Area under its name.
    expect(
      find.descendant(
        of: key('grooming-place-$attic'),
        matching: find.text('Home'),
      ),
      findsOneWidget,
    );
    expect(ticked(tester, hobby), isTrue);
    expect(ticked(tester, attic), isTrue);

    // Deleting for good asks once; Cancel keeps everything.
    await tap(tester, key('grooming-do-empty-places'));
    expect(find.text(en.groomingEmptyDeleteQuestion(2)), findsOneWidget);
    expect(find.text(en.groomingEmptyDeleteBody), findsOneWidget);
    await tap(tester, key('grooming-empty-cancel'));
    expect(places.areaById(hobby), isNotNull);
    expect(places.topicById(knitting), isNotNull);
    expect(places.topicById(attic), isNotNull);
    expect(key('grooming-empty-places'), findsOneWidget);
    expect(ticked(tester, hobby), isTrue);

    await tap(tester, key('grooming-do-empty-places'));
    await tap(tester, key('grooming-empty-delete'));
    expect(places.areaById(hobby), isNull);
    expect(places.topicById(knitting), isNull);
    expect(places.topicById(attic), isNull);
    expect(places.areaById(home), isNotNull);
    expect(places.topicById(kitchen), isNotNull);
    expect(key('grooming-empty-places'), findsNothing);
    expect(find.text(en.groomingNothing), findsOneWidget);
  });

  testWidgets('an unticked empty place survives Do it; with none ticked Do '
      'it is greyed', (tester) async {
    final (:hobby, :knitting, home: _, kitchen: _, :attic) = emptyPlaces();
    await openGrooming(tester);

    await tap(tester, key('grooming-tick-$attic'));
    expect(ticked(tester, attic), isFalse);
    await tap(tester, key('grooming-tick-$hobby'));
    expect(
      tester.widget<ButtonStyleButton>(key('grooming-do-empty-places')).enabled,
      isFalse,
    );
    await tap(tester, key('grooming-tick-$hobby'));

    await tap(tester, key('grooming-do-empty-places'));
    expect(find.text(en.groomingEmptyDeleteQuestion(1)), findsOneWidget);
    await tap(tester, key('grooming-empty-delete'));
    expect(places.areaById(hobby), isNull);
    expect(places.topicById(knitting), isNull);
    expect(places.topicById(attic), isNotNull);
    expect(key('grooming-empty-places'), findsNothing);
  });

  testWidgets('Later hides the empty places and deletes nothing; a tap on '
      'a row opens the place', (tester) async {
    final (:hobby, knitting: _, home: _, kitchen: _, :attic) = emptyPlaces();
    await openGrooming(tester);

    await tap(tester, key('grooming-place-$attic'));
    expect(find.byType(TopicScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(key('grooming-place-$attic'), findsOneWidget);

    await tap(tester, key('grooming-later-empty-places'));
    expect(key('grooming-empty-places'), findsNothing);
    expect(places.areaById(hobby), isNotNull);
    expect(places.topicById(attic), isNotNull);
  });

  testWidgets('Persons that are one show as a group; Do it joins the second '
      'into the first, two at a time, and back on Join keeps the group '
      '(obf-1282)', (tester) async {
    final persons = PersonNotes(store);
    String person(String company, {String? email}) {
      final id = capture('Ben Weber');
      persons
        ..make(id)
        ..setPhones(id, [const PersonPhone(number: '0171 5550199')])
        ..setEmails(id, [if (email != null) PersonEmail(address: email)])
        ..setText(id, PersonKeys.company, company);
      return id;
    }

    final kept = person('Acme');
    final second = person('Beta');
    final third = person('Acme', email: 'ben@example.org');
    await openGrooming(tester);
    expect(key('grooming-person-$kept'), findsOneWidget);
    expect(find.text(en.groomingSamePerson(3)), findsOneWidget);
    for (final id in [kept, second, third]) {
      expect(key('grooming-note-$id'), findsOneWidget);
    }

    // Back from the Join page joins nothing.
    await tap(tester, key('grooming-do-person-$kept'));
    expect(find.text(en.peopleJoinKeeps('Ben Weber', 'Ben Weber')), findsOne);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(notes.byId(second)?.isTrashed, isFalse);
    expect(find.text(en.groomingSamePerson(3)), findsOneWidget);

    await tap(tester, key('grooming-do-person-$kept'));
    await tap(tester, key('join-${PersonKeys.company}-right'));
    await tap(tester, key('join-do'));
    expect(find.byType(GroomingScreen), findsOneWidget);
    expect(notes.byId(second)?.isTrashed, isTrue);
    expect(persons.byNote(kept)?.company, 'Beta');
    expect(find.text(en.groomingSamePerson(2)), findsOneWidget);
    expect(key('grooming-note-$second'), findsNothing);

    // The last two differ in nothing now but the company: Join asks again.
    await tap(tester, key('grooming-do-person-$kept'));
    await tap(tester, key('join-do'));
    expect(notes.byId(third)?.isTrashed, isTrue);
    expect(persons.byNote(kept)?.emails, [
      const PersonEmail(address: 'ben@example.org'),
    ]);
    expect(key('grooming-person-$kept'), findsNothing);
    expect(find.text(en.groomingNothing), findsOneWidget);
  });

  testWidgets('nothing found says so', (tester) async {
    capture('Only once');
    await openGrooming(tester);
    expect(find.text(en.groomingNothing), findsOneWidget);
    expect(key('grooming-searching'), findsNothing);
  });

  testWidgets('a shorter copy is an older version; Do it merges it into the '
      'newer one as a Section, says so at the top and undoes it', (
    tester,
  ) async {
    final shorter = capture(
      'Garden plan\nTomatoes by the wall\nBeans along the fence\nHerbs',
    );
    final longer = capture(
      'Garden plan\nTomatoes by the wall\nBeans along the fence\nHerbs\n'
      'Water at seven',
    );
    await openGrooming(tester);
    expect(key('grooming-versions-$longer'), findsOneWidget);
    expect(find.text(en.groomingVersions(2)), findsOneWidget);
    expect(find.text(en.groomingVersionsProposal('lines', 1)), findsOneWidget);
    // The Note kept comes first.
    expect(
      tester.getTopLeft(key('grooming-note-$longer')).dy,
      lessThan(tester.getTopLeft(key('grooming-note-$shorter')).dy),
    );

    await tap(tester, key('grooming-do-versions-$longer'));
    expect(notes.byId(shorter)?.mergedInto, longer);
    expect(notes.byId(longer)?.isMerged, isFalse);
    expect([for (final s in notes.sections(longer)) s.id], [shorter]);
    expect(key('grooming-versions-$longer'), findsNothing);
    expect(find.text(en.groomingNothing), findsOneWidget);
    expect(find.text(en.groomingMerged(1, 'Garden plan')), findsOneWidget);

    // Undo makes the merged Note its own again.
    await tap(tester, find.text(en.groomingMerged(1, 'Garden plan')));
    expect(notes.byId(shorter)?.isMerged, isFalse);
  });

  testWidgets('a "(conflicted copy)" Note is offered as a version of the '
      'Note of its name', (tester) async {
    final recipes = capture('Recipes\nPancakes: flour, milk, eggs');
    final copy = capture(
      'Recipes (conflicted copy 2026-08-18)\nPancakes: flour, milk',
    );
    await openGrooming(tester);
    expect(key('grooming-versions-$copy'), findsOneWidget);
    expect(key('grooming-note-$recipes'), findsOneWidget);
    expect(
      find.text(en.groomingVersionsProposal('copyName', 1)),
      findsOneWidget,
    );
  });

  testWidgets('two Logins of one username for one site are never offered to '
      'merge (obf-1216)', (tester) async {
    final logins = Logins(store);
    String login(String name, String address) {
      final id = capture(name);
      logins.make(id);
      logins.setUsername(id, 'ada');
      logins.setPassword(id, 'pass $name');
      logins.setAddresses(id, [address]);
      return id;
    }

    login('Bank', 'https://www.bank.example/login');
    final bank = login('Bank 2', 'bank.example');
    await openGrooming(tester);
    expect(key('grooming-subject-$bank'), findsNothing);
    expect(find.text(en.groomingSubject(2)), findsNothing);
  });

  testWidgets('Later hides older versions and merges nothing', (tester) async {
    final shorter = capture('Shed list\nRake\nHoe\nSpade');
    final longer = capture('Shed list\nRake\nHoe\nSpade\nTwine');
    await openGrooming(tester);

    await tap(tester, key('grooming-later-versions-$longer'));
    expect(key('grooming-versions-$longer'), findsNothing);
    expect(notes.byId(shorter)?.isMerged, isFalse);
    expect(notes.sections(longer), isEmpty);
  });

  /// The Area [name] written as it arrives from elsewhere, past the check
  /// of a taken name (obf-1221), a minute after what came before. Its id.
  String arrivedArea(String name) {
    now = now.add(const Duration(minutes: 1));
    return store.batch(() {
      final id = 'area:${Store.newId()}';
      store.append(id, PlaceKeys.type, PlaceKeys.typeArea);
      store.append(id, PlaceKeys.name, name);
      return id;
    });
  }

  /// "Garden" with a Topic and a Note, then "GARDEN" arrived with two
  /// Notes: the first written is kept.
  ({String garden, String arrived}) twoGardens() {
    final garden = places.addArea('Garden').id;
    places.addTopic(garden, 'Beds');
    capture('Roses', place: garden);
    final arrived = arrivedArea('GARDEN');
    capture('Seeds', place: arrived);
    capture('Spade', place: arrived);
    return (garden: garden, arrived: arrived);
  }

  testWidgets('two empty Areas of one name deleted by Do it take their '
      'group of one name with them', (tester) async {
    final shed = places.addArea('Shed').id;
    final arrived = arrivedArea('SHED');
    await openGrooming(tester);
    expect(key('grooming-same-$shed-$arrived'), findsOneWidget);

    await tap(tester, key('grooming-do-empty-places'));
    await tap(tester, key('grooming-empty-delete'));
    expect(places.areaById(shed), isNull);
    expect(places.areaById(arrived), isNull);
    expect(key('grooming-same-$shed-$arrived'), findsNothing);
    expect(find.text(en.groomingNothing), findsOneWidget);
  });

  testWidgets('two Areas of one name show what each holds; Do it merges the '
      'second into the first, which keeps its name', (tester) async {
    final (:garden, :arrived) = twoGardens();
    await openGrooming(tester);
    final id = 'same-$garden-$arrived';
    expect(key('grooming-$id'), findsOneWidget);
    expect(find.text(en.groomingSameAreas('Garden')), findsOneWidget);
    expect(find.text(en.groomingSameAreasProposal), findsOneWidget);
    expect(
      find.text(en.groomingSameFirst('area', en.groomingSameAreaHolds(1, 1))),
      findsOneWidget,
    );
    expect(
      find.text(en.groomingSameSecond('area', en.groomingSameAreaHolds(2, 0))),
      findsOneWidget,
    );
    expect(key('grooming-turn-$id'), findsOneWidget);
    expect(key('grooming-rename-$id'), findsOneWidget);

    await tap(tester, key('grooming-do-$id'));
    expect(places.areaById(arrived), isNull);
    expect(places.areaById(garden)?.name, 'Garden');
    expect(notes.inside(garden), hasLength(3));
    expect(key('grooming-$id'), findsNothing);
    // Only the empty Topic Beds is left to tidy (obf-1250).
    expect(key('grooming-empty-places'), findsOneWidget);
    expect(find.text(en.groomingEmptyPlaces(1)), findsOneWidget);
  });

  testWidgets('the app\'s own Area is kept and never turned round', (
    tester,
  ) async {
    final help = store.batch(() {
      const id = 'area:help-someone';
      store.append(id, PlaceKeys.type, PlaceKeys.typeArea);
      store.append(id, PlaceKeys.name, 'Garden');
      return id;
    });
    final arrived = arrivedArea('GARDEN');
    capture('Seeds', place: arrived);
    await openGrooming(tester);
    final id = 'same-$help-$arrived';
    expect(key('grooming-$id'), findsOneWidget);
    expect(key('grooming-do-$id'), findsOneWidget);
    expect(key('grooming-turn-$id'), findsNothing);
  });

  testWidgets('turned round, Do it merges the first into the second', (
    tester,
  ) async {
    final (:garden, :arrived) = twoGardens();
    await openGrooming(tester);
    final id = 'same-$garden-$arrived';

    await tap(tester, key('grooming-turn-$id'));
    expect(find.text(en.groomingSameAreas('GARDEN')), findsOneWidget);
    expect(
      find.text(en.groomingSameFirst('area', en.groomingSameAreaHolds(2, 0))),
      findsOneWidget,
    );

    await tap(tester, key('grooming-do-$id'));
    expect(places.areaById(garden), isNull);
    expect(places.areaById(arrived)?.name, 'GARDEN');
    expect(notes.inside(arrived), hasLength(3));
    expect(places.topics(arrived).map((topic) => topic.name), ['Beds']);
    // Only the empty Topic Beds is left to tidy (obf-1250).
    expect(key('grooming-empty-places'), findsOneWidget);
    expect(find.text(en.groomingEmptyPlaces(1)), findsOneWidget);
  });

  testWidgets('two Topics of one name in an Area merge by Do it', (
    tester,
  ) async {
    final garden = places.addArea('Garden').id;
    final beds = places.addTopic(garden, 'Beds').id;
    now = now.add(const Duration(minutes: 1));
    final arrived = store.batch(() {
      final id = 'topic:${Store.newId()}';
      store.append(id, PlaceKeys.type, PlaceKeys.typeTopic);
      store.append(id, PlaceKeys.area, garden);
      store.append(id, PlaceKeys.name, 'BEDS');
      return id;
    });
    final tulips = capture('Tulips', place: arrived);
    await openGrooming(tester);
    final id = 'same-$beds-$arrived';
    expect(find.text(en.groomingSameTopics('Beds', 'Garden')), findsOneWidget);
    expect(
      find.text(en.groomingSameSecond('topic', en.groomingSameTopicHolds(1))),
      findsOneWidget,
    );

    await tap(tester, key('grooming-do-$id'));
    expect(places.topicById(arrived), isNull);
    expect(notes.byId(tulips)?.place, beds);
  });

  testWidgets('two Areas that may not be merged, one locked, only offer to '
      'rename the second; renamed, the group goes', (tester) async {
    final (:garden, :arrived) = twoGardens();
    store.setPin('2468', iterations: 10);
    store.biometricsOn = true;
    store.setAreaLocked(arrived, true);
    await openGrooming(tester);
    final id = 'same-$garden-$arrived';
    expect(key('grooming-$id'), findsOneWidget);
    expect(find.text(en.groomingSameApart), findsOneWidget);
    expect(key('grooming-do-$id'), findsNothing);
    expect(key('grooming-turn-$id'), findsNothing);
    expect(key('grooming-later-$id'), findsOneWidget);

    await tap(tester, key('grooming-rename-$id'));
    await tester.enterText(find.byType(TextField), 'Allotment');
    await tester.pump();
    await tap(tester, find.widgetWithText(TextButton, en.rename));
    expect(places.areaById(arrived)?.name, 'Allotment');
    expect(places.areaById(garden)?.name, 'Garden');
    expect(key('grooming-$id'), findsNothing);
    // Only the empty Topic Beds is left to tidy (obf-1250).
    expect(key('grooming-empty-places'), findsOneWidget);
    expect(find.text(en.groomingEmptyPlaces(1)), findsOneWidget);
  });

  testWidgets('renamed only in case, two Areas still have one name and the '
      'group stays', (tester) async {
    final (:garden, :arrived) = twoGardens();
    await openGrooming(tester);
    final id = 'same-$garden-$arrived';

    await tap(tester, key('grooming-rename-$id'));
    await tester.enterText(find.byType(TextField), 'Garden');
    await tester.pump();
    await tap(tester, find.widgetWithText(TextButton, en.rename));
    expect(places.areaById(arrived)?.name, 'Garden');
    expect(key('grooming-$id'), findsOneWidget);
  });

  testWidgets('with the unlock refused, a closed Area of one name shows but '
      'not what it holds', (tester) async {
    final (:garden, :arrived) = twoGardens();
    store.setPin('2468', iterations: 10);
    store.biometricsOn = true;
    store.setAreaLocked(arrived, true);
    biometrics.answer = false;
    await openDashboard(tester);
    await tap(tester, key('dashboard-grooming'));
    await tap(tester, find.text(en.cancel));

    final id = 'same-$garden-$arrived';
    expect(key('grooming-$id'), findsOneWidget);
    expect(find.text(en.groomingSameApart), findsOneWidget);
    expect(
      find.text(en.groomingSameSecond('area', en.areaLocked)),
      findsOneWidget,
    );
    expect(
      find.text(en.groomingSameSecond('area', en.groomingSameAreaHolds(2, 0))),
      findsNothing,
    );
  });

  test('the search job crosses into an isolate of its own and back, a Note '
      'of a locked Area kept first', () async {
    final dir = Directory.systemTemp.createTempSync('grooming_test_');
    final path = '${dir.path}/oldbrainfix.db';
    final app = Store.open(path)..setPin('1234', iterations: 10);
    addTearDown(() {
      app.close();
      dir.deleteSync(recursive: true);
    });
    final doctor = Places(app).addArea('Doctor').id;
    Notes(app).capture('Pills');
    final locked = Notes(app).capture('Pills', place: doctor).id;
    app.setAreaLocked(doctor, true);
    final stop = JobStop();
    addTearDown(stop.clear);

    final groups = await IsolateJobRunner(
      path: path,
      folders: const NoFolders(),
    ).run(app, groomingSearchJob(const {}, app.lockedAreas), (_, _) {}, stop);
    expect(groups, hasLength(1));
    final group = groups?.single;
    expect(group, isA<Duplicates>());
    expect((group as Duplicates?)?.keep, locked);
    expect(group?.notes, hasLength(2));
  });

  test('the search job stops when its stop says so', () {
    capture('Twice');
    capture('Twice', place: places.addArea('Home').id);
    final job = groomingSearchJob(const {}, const {});
    expect(
      job(store, const NoFolders(), (_, _) {}, () => true),
      completion(isNull),
    );
    expect(
      job(store, const NoFolders(), (_, _) {}, () => false),
      completion(hasLength(1)),
    );
  });
}
