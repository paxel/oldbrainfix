import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/areas_screen.dart';
import 'package:oldbrainfix/src/folder_platform.dart';
import 'package:oldbrainfix/src/grooming_screen.dart';
import 'package:oldbrainfix/src/import_run.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_lock.dart';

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
      ..alarmSetupDone = true;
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

  /// The app on the Areas list.
  Future<void> openAreas(WidgetTester tester, {JobRunner? runner}) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      OldBrainFixApp(store: store, lock: biometrics, jobRunner: runner),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip(en.browseTooltip));
  }

  /// The place Grooming opened from the Areas list, its search done.
  Future<void> openGrooming(WidgetTester tester) async {
    await openAreas(tester);
    await tap(tester, key('grooming-row'));
    expect(find.byType(GroomingScreen), findsOneWidget);
  }

  /// Opens the place while [runner] holds the search: the page shows.
  Future<void> openHeld(WidgetTester tester, _GatedRunner runner) async {
    await openAreas(tester, runner: runner);
    await tester.tap(key('grooming-row'));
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
    await openAreas(tester, runner: runner);
    expect(
      find.descendant(of: key('grooming-row'), matching: find.byType(Text)),
      findsOneWidget,
      reason: 'its name alone',
    );

    await tester.tap(key('grooming-row'));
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
    await tap(tester, key('grooming-row'));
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
    await openAreas(tester);
    await tap(tester, key('grooming-row'));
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

  testWidgets('two Logins of one username for one site are one subject', (
    tester,
  ) async {
    final logins = Logins(store);
    String login(String name, String address) {
      final id = capture(name);
      logins.make(id);
      logins.setUsername(id, 'ada');
      logins.setPassword(id, 'pass $name');
      logins.setAddresses(id, [address]);
      return id;
    }

    final old = login('Bank', 'https://www.bank.example/login');
    final bank = login('Bank 2', 'bank.example');
    await openGrooming(tester);
    expect(key('grooming-subject-$bank'), findsOneWidget);
    expect(key('grooming-note-$old'), findsOneWidget);
    expect(find.text(en.groomingSubject(2)), findsOneWidget);
    expect(find.text(en.groomingSubjectProposal('login', 1)), findsOneWidget);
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
