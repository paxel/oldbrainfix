import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/legacy_screen.dart';
import 'package:oldbrainfix/src/legacy_space_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';
import 'fake_photos.dart';
import 'legacy_seed.dart';
import 'one_time_code_test.dart' show FakePairing;

/// Opening a Legacy copy held on the phone (obf-1202, ADR 0066): Ben's
/// Device holds Ann's copy; its Legacy Sheet's key, typed or scanned,
/// opens it into a space of its own, "Legacy of Ann", whose Areas show
/// and can be taken over into his own Notes, and which closes again. The
/// space's store reaches none of the app's services: Ann's Routine never
/// rings on Ben's phone, while his own does.
void main() {
  // 09:00 on Thursday, 3 December 2026, on the test machine's clock.
  final now = DateTime(2026, 12, 3, 9);
  late Directory dir;
  late Store ann;
  late Store ben;
  late LegacyDirs dirs;
  late String spaces;
  late HeldLegacy held;
  late LegacyContact named;
  late String accounts;
  late String pills;
  late String water;
  late FakeAlarms alarms;
  late FakePhotos photos;
  late FakePairing pairing;

  Schedule daily(int hour) => Schedule(
    start: Day(2026, 12, 1),
    times: [ClockTime(hour, 0)],
    rule: Recurrence.parse('FREQ=DAILY'),
  );

  /// Ann's Accounts hold her pills, with a daily Routine at 20:00, and
  /// her route with a photo; Ben has a Routine of his own at 19:00. His
  /// Device holds her copy.
  setUp(() async {
    dir = Directory.systemTemp.createTempSync('legacy_open_');
    Directory('${dir.path}/ann').createSync();
    ann = Store.inMemory(clock: () => now)
      ..applyProfileDefaults(name: 'Desk')
      ..renameOwnProfile('Ann');
    ben = Store.inMemory(clock: () => now)
      ..applyProfileDefaults(name: 'Pixel')
      ..renameOwnProfile('Ben')
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    joinByInvite(ann, ben);
    accounts = Places(ann).addArea('Accounts').id;
    final notes = Notes(ann);
    pills = Routines(ann)
        .spawn(notes.capture('Pills', place: accounts).id, daily(20))
        .id;
    notes.capture('Route', place: accounts, photos: [onePixelPng]);
    water = Routines(ben).create('Water the plants', daily(19)).id;
    dirs = legacyDirsIn('${dir.path}/app');
    spaces = legacySpacesIn('${dir.path}/app');
    final handed = await handLegacyOver(ann, ben, '${dir.path}/ann', dirs.held);
    held = handed.held;
    named = handed.named;
    alarms = FakeAlarms();
    photos = FakePhotos(nextPhoto: onePixelPng);
    pairing = FakePairing();
  });
  tearDown(() {
    ann.close();
    ben.close();
    dir.deleteSync(recursive: true);
  });

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Ben's app, with the Legacy Contacts page opened over the Agenda as
  /// the Backups page opens it.
  Future<void> start(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      OldBrainFixApp(
        store: ben,
        alarms: alarms,
        photos: photos,
        pairing: pairing,
        legacy: dirs,
      ),
    );
    await tester.pumpAndSettle();
    final agenda = tester.element(find.byType(AgendaScreen));
    unawaited(
      Navigator.of(agenda).push(
        MaterialPageRoute<void>(
          builder: (_) => LegacyContactsScreen(store: ben),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LegacyContactsScreen), findsOneWidget);
  }

  String annId() => ann.ownProfile!.id;

  /// Nothing of Ann's rings: Ben's own Routine is armed, hers is not.
  void ringsOnlyBens() {
    expect(alarms.ids.where((id) => id.contains(water)), isNotEmpty);
    expect(alarms.ids.where((id) => id.contains(pills)), isEmpty);
  }

  testWidgets('a held copy is listed with its person and Backup, and a '
      'wrong key says so under the field', (tester) async {
    await start(tester);
    expect(find.text('Legacies you hold'), findsOneWidget);
    expect(key('legacy-held-${annId()}'), findsOneWidget);
    expect(find.text('Ann'), findsOneWidget);
    expect(find.text('Backup of December 3, 2026'), findsOneWidget);

    await tap(tester, key('legacy-held-open-${annId()}'));
    expect(find.byType(LegacyOpenScreen), findsOneWidget);
    expect(find.text('Open the Legacy of Ann'), findsOneWidget);

    await tester.enterText(key('legacy-open-key'), 'not a key');
    await tap(tester, key('legacy-open-go'));
    expect(
      find.text('That is not a Legacy key. Check it against the Legacy Sheet.'),
      findsOneWidget,
    );

    // A key, but another one than this copy's.
    await tester.enterText(
      key('legacy-open-key'),
      encodeRecoveryCode(Uint8List.fromList(List.filled(32, 7))),
    );
    await tap(tester, key('legacy-open-go'));
    expect(
      find.text(
        'This key does not open the copy on this Device. Check it against '
        'the Legacy Sheet of this person.',
      ),
      findsOneWidget,
    );
    expect(find.byType(LegacyOpenScreen), findsOneWidget);
    expect(legacySpaces(ben, spaces), isEmpty);
    // Nothing is left behind of the attempt.
    expect(Directory(spaces).listSync(), isEmpty);
  });

  testWidgets('the right key opens the space, its Areas show, taking one '
      'over copies it into the own Notes, and nothing of it rings', (
    tester,
  ) async {
    await start(tester);
    ringsOnlyBens();

    await tap(tester, key('legacy-held-open-${annId()}'));
    await tester.enterText(key('legacy-open-key'), named.sheetCode);
    await tap(tester, key('legacy-open-go'));

    expect(find.byType(LegacySpaceScreen), findsOneWidget);
    expect(
      find.text('Legacy of Ann: nothing here syncs or rings.'),
      findsOneWidget,
    );
    final space = legacySpaces(ben, spaces).single;
    expect(space.name, 'Ann');
    expect(key('legacy-area-$accounts'), findsOneWidget);
    expect(find.text('Accounts'), findsOneWidget);
    expect(find.text('2 Notes'), findsOneWidget);
    // The space stays apart from Ben's own Areas.
    expect(Places(ben).areas().map((a) => a.name), isNot(contains('Accounts')));
    ringsOnlyBens();

    await tap(tester, key('legacy-area-show-$accounts'));
    expect(find.textContaining('Pills'), findsWidgets);
    expect(find.textContaining('Route'), findsWidgets);
    ringsOnlyBens();
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tap(tester, key('legacy-area-take-$accounts'));
    expect(find.text('2 Notes taken over'), findsOneWidget);
    final taken = Places(ben).areas().singleWhere((a) => a.name == 'Accounts');
    final notes = Notes(ben);
    expect(
      notes.inside(taken.id).map((n) => n.text),
      unorderedEquals(['Pills', 'Route']),
    );
    // The photo came along.
    final route = notes.inside(taken.id).singleWhere((n) => n.text == 'Route');
    expect(notes.photoBytes(route.photos.single), onePixelPng);
    // Her Routine stayed in the space.
    expect(Routines(ben).all().map((r) => r.id), [water]);
    await tester.pumpAndSettle();
    ringsOnlyBens();

    // Back on the list, the space shows in place of the copy.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(key('legacy-space-${space.id}'), findsOneWidget);
    expect(find.text('Legacy of Ann'), findsOneWidget);
    expect(key('legacy-held-${annId()}'), findsNothing);
    ringsOnlyBens();
  });

  testWidgets('a scanned Legacy Sheet opens the copy; a picture without '
      'its key says so under the field', (tester) async {
    await start(tester);
    await tap(tester, key('legacy-held-open-${annId()}'));

    pairing.text = null;
    await tap(tester, key('legacy-open-scan'));
    expect(
      find.text(
        'No Legacy key was found in the picture. Try again a little closer, '
        'or type the key.',
      ),
      findsOneWidget,
    );

    pairing.text = named.sheetCode;
    await tap(tester, key('legacy-open-scan'));
    expect(find.byType(LegacySpaceScreen), findsOneWidget);
    expect(legacySpaces(ben, spaces), hasLength(1));
  });

  testWidgets('a space opens again from the list, and Close asks first, '
      'deletes it and leaves the copy to open again', (tester) async {
    final space = (await tester.runAsync(
      () => openLegacySpace(ben, held, named.sheetCode, spaces),
    ))!;
    await start(tester);
    expect(key('legacy-space-${space.id}'), findsOneWidget);
    expect(key('legacy-held-${annId()}'), findsNothing);

    await tap(tester, key('legacy-space-open-${space.id}'));
    expect(find.byType(LegacySpaceScreen), findsOneWidget);
    expect(key('legacy-area-$accounts'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tap(tester, key('legacy-space-close-${space.id}'));
    expect(find.text('Close Legacy of Ann?'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(legacySpaces(ben, spaces), hasLength(1));

    await tap(tester, key('legacy-space-close-${space.id}'));
    await tap(tester, key('legacy-space-close-confirm'));
    expect(legacySpaces(ben, spaces), isEmpty);
    expect(File(space.path).parent.existsSync(), isFalse);
    expect(key('legacy-space-${space.id}'), findsNothing);
    expect(key('legacy-held-${annId()}'), findsOneWidget);
    ringsOnlyBens();
  });
}
