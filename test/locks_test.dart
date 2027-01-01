import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oldbrainfix/src/browser.dart';
import 'package:oldbrainfix/src/look.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/agenda_widget.dart';
import 'package:oldbrainfix/src/alarm_platform.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/app_lock.dart';
import 'package:oldbrainfix/src/areas_screen.dart';
import 'package:oldbrainfix/src/all_routines_screen.dart';
import 'package:oldbrainfix/src/backup_screen.dart';
import 'package:oldbrainfix/src/bundle_platform.dart';
import 'package:oldbrainfix/src/calendar_mirror.dart';
import 'package:oldbrainfix/src/calendar_platform.dart';
import 'package:oldbrainfix/src/capture_requests.dart';
import 'package:oldbrainfix/src/capture_screen.dart';
import 'package:oldbrainfix/src/file_into_screen.dart';
import 'package:oldbrainfix/src/forgot_pin_screen.dart';
import 'package:oldbrainfix/src/host_screen.dart';
import 'package:oldbrainfix/src/l10n.dart';
import 'package:oldbrainfix/src/lock_screen.dart';
import 'package:oldbrainfix/src/merge_into_screen.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/missed_summary_card.dart';
import 'package:oldbrainfix/src/notes_screen.dart';
import 'package:oldbrainfix/src/nudge_screen.dart';
import 'package:oldbrainfix/src/pairing_platform.dart';
import 'package:oldbrainfix/src/photo_platform.dart';
import 'package:oldbrainfix/src/ring_screen.dart';
import 'package:oldbrainfix/src/routine_editor_screen.dart';
import 'package:oldbrainfix/src/running.dart';
import 'package:oldbrainfix/src/trash_screen.dart';
import 'package:oldbrainfix/src/settings_screen.dart';
import 'package:oldbrainfix/src/sync_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';
import 'bundle_test.dart' show FakeBundles;
import 'fake_calendar.dart';
import 'fake_capture_requests.dart';
import 'fake_lock.dart';
import 'fake_mirror.dart';
import 'fake_photos.dart';
import 'open_settings.dart';
import 'open_capture.dart';

/// Reads [code] out of every photo.
class _ReadsCode extends NoPairing {
  final String code;

  const _ReadsCode(this.code);

  @override
  Future<String?> readQr(Uint8List photo) async => code;
}

void main() {
  late Store store;
  late Notes notes;
  late Places places;
  late Routines routines;
  late FakeAlarms alarms;
  late FakeBiometrics biometrics;
  late FakePhotos photos;
  late FakeCaptureRequests requests;
  late FakeCalendar calendar;
  // 09:00 on Saturday, 24 October 2026, on the test machine's clock.
  var now = DateTime(2026, 10, 24, 9);
  final en = lookupAppLocalizations(const Locale('en'));
  const pin = '2468';

  // The app's localizations load these; the snapshot test runs without.
  setUpAll(initializeDateFormatting);

  setUp(() {
    now = DateTime(2026, 10, 24, 9);
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    notes = Notes(store);
    places = Places(store);
    routines = Routines(store);
    alarms = FakeAlarms();
    biometrics = FakeBiometrics(can: false);
    photos = FakePhotos();
    requests = FakeCaptureRequests();
    calendar = FakeCalendar();
    // Few rounds, so the tests stay quick; the hash says how many.
    store.setPin(pin, iterations: 10);
  });
  tearDown(() => store.close());

  Schedule daily(int hour) => Schedule(
    start: Day(2026, 10, 1),
    times: [ClockTime(hour, 0)],
    rule: Recurrence.parse('FREQ=DAILY'),
  );

  /// "Doctor", locked, with "Pills" in it at 10:00 every day.
  ({Area doctor, Note note, Routine routine}) lockedDoctor({
    bool masked = true,
  }) {
    final doctor = places.addArea('Doctor');
    final note = notes.capture('Pills', place: doctor.id);
    final routine = routines.spawn(note.id, daily(10));
    store.setAreaLocked(doctor.id, true);
    store.setAreaMasked(doctor.id, masked);
    return (doctor: doctor, note: note, routine: routine);
  }

  Future<void> start(WidgetTester tester, {MirrorPlatform? mirror}) async {
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        alarms: alarms,
        lock: biometrics,
        photos: photos,
        requests: requests,
        calendar: calendar,
        mirror: mirror ?? const NoMirror(),
        mirrorDelay: const Duration(milliseconds: 100),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Starts on a page tall enough for the Agenda's whole week.
  Future<void> startWeek(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await start(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  /// The app goes to the background for [away] and comes back.
  Future<void> away(WidgetTester tester, Duration away) async {
    final binding = tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    now = now.add(away);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  /// Types [pin] into the PIN dialog and unlocks.
  Future<void> enterPin(WidgetTester tester, String pin) async {
    await tester.enterText(find.byKey(const ValueKey('pinField')), pin);
    await tap(tester, find.widgetWithText(TextButton, en.unlock));
  }

  final lockScreen = find.byType(LockScreen);

  group('the App Lock', () {
    setUp(() => store.appLockOn = true);

    testWidgets('stands in front of the Agenda from the start', (tester) async {
      final semantics = tester.ensureSemantics();
      routines.create('Call the vet', daily(10));
      await start(tester);

      expect(lockScreen, findsOneWidget);
      expect(find.text(en.lockedTitle), findsOneWidget);
      expect(find.text('Call the vet'), findsNothing);
      // Not even for a screen reader.
      expect(find.bySemanticsLabel(RegExp('Call the vet')), findsNothing);
      expect(find.bySemanticsLabel(RegExp(en.lockedTitle)), findsWidgets);
      semantics.dispose();
    });

    testWidgets('opens with the PIN, not with a wrong one', (tester) async {
      routines.create('Call the vet', daily(10));
      await start(tester);

      await tester.enterText(find.byKey(const ValueKey('lockPin')), '1357');
      await tap(tester, find.byKey(const ValueKey('unlockPin')));
      expect(find.text(en.pinWrong), findsOneWidget);
      expect(lockScreen, findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('lockPin')), pin);
      await tap(tester, find.byKey(const ValueKey('unlockPin')));
      expect(lockScreen, findsNothing);
      expect(find.text('Call the vet'), findsWidgets);
    });

    testWidgets("an Occurrence's notification tapped marks its row on the "
        'Agenda only after the unlock (obf-1039)', (tester) async {
      final routine = routines.create('Call the vet', daily(10));
      alarms.tapOccurrence((
        routineId: routine.id,
        occurrenceKey: '2026-10-24T10:00',
      ));
      await start(tester);

      final marked = find.byKey(const ValueKey('agenda-marked'));
      expect(lockScreen, findsOneWidget);
      expect(marked, findsNothing);
      await tester.enterText(find.byKey(const ValueKey('lockPin')), pin);
      await tap(tester, find.byKey(const ValueKey('unlockPin')));
      expect(lockScreen, findsNothing);
      expect(find.byType(NoteEditorScreen), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(ValueKey('row-${routine.id}@2026-10-24T10:00')),
          matching: marked,
        ),
        findsOneWidget,
      );
    });

    testWidgets('opens with biometrics where they are on', (tester) async {
      biometrics.can = true;
      biometrics.answer = false;
      store.biometricsOn = true;
      await start(tester);

      final button = find.byKey(const ValueKey('unlockBiometrics'));
      await tap(tester, button);
      expect(biometrics.asked, [en.unlockApp]);
      expect(lockScreen, findsOneWidget);

      biometrics.answer = true;
      await tap(tester, button);
      expect(lockScreen, findsNothing);
      expect(find.byType(AgendaScreen), findsOneWidget);
    });

    testWidgets('offers no biometrics while they are off', (tester) async {
      await start(tester);
      expect(find.byKey(const ValueKey('unlockBiometrics')), findsNothing);
    });

    testWidgets('lets "+" capture without unlocking', (tester) async {
      await start(tester);

      await openTextCapture(tester);
      expect(find.byType(CaptureScreen), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'buy stamps');
      await back(tester);

      expect(notes.all().single.text, 'buy stamps');
      expect(lockScreen, findsOneWidget);
      expect(find.text('buy stamps'), findsNothing);
    });

    testWidgets('fans out the ways of "+" as on the Agenda', (tester) async {
      photos.nextPhoto = onePixelPng;
      await start(tester);

      await tap(tester, find.byIcon(Icons.add));
      for (final way in ['text', 'photo', 'gallery', 'paste']) {
        expect(fanEntry(way), findsOneWidget);
      }
      await tap(tester, fanEntry('photo'));

      expect(photos.taken, 1);
      expect(find.byType(CaptureScreen), findsOneWidget);
      await back(tester);
      expect(notes.all().single.photos, hasLength(1));
      expect(lockScreen, findsOneWidget);
    });

    testWidgets('lets Paste in the fan of "+" capture without unlocking', (
      tester,
    ) async {
      photos.clipboard = SharedItem(text: 'pills', photos: [onePixelPng]);
      await start(tester);

      await tap(tester, find.byIcon(Icons.add));
      await tap(tester, fanEntry('paste'));

      expect(photos.pastes, 1);
      expect(find.byType(CaptureScreen), findsOneWidget);
      await back(tester);
      expect(notes.all().single.text, 'pills');
      expect(notes.all().single.photos, hasLength(1));
      expect(lockScreen, findsOneWidget);
    });

    testWidgets('lets a share open Capture without unlocking', (tester) async {
      await start(tester);

      photos.share(const SharedItem(text: 'https://example.org/pills'));
      await tester.pumpAndSettle();
      expect(find.byType(CaptureScreen), findsOneWidget);
      await back(tester);

      expect(notes.all().single.text, 'https://example.org/pills');
      expect(lockScreen, findsOneWidget);
    });

    testWidgets('lets a shortcut open Capture at start without unlocking', (
      tester,
    ) async {
      requests.waiting = CaptureMode.text;
      await start(tester);

      expect(find.byType(CaptureScreen), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'water plants');
      await back(tester);

      expect(notes.all().single.text, 'water plants');
      expect(lockScreen, findsOneWidget);
    });

    testWidgets('locks again after the re-lock time away, and the browser '
        'goes', (tester) async {
      notes.capture('secret plan');
      await start(tester);
      await tester.enterText(find.byKey(const ValueKey('lockPin')), pin);
      await tap(tester, find.byKey(const ValueKey('unlockPin')));
      await swipeToAreas(tester);
      await tap(tester, find.byTooltip(en.allNotesTitle));
      expect(find.text('secret plan'), findsOneWidget);

      await away(tester, const Duration(seconds: 30));
      expect(lockScreen, findsNothing, reason: 'the default is 1 min');
      expect(find.text('secret plan'), findsOneWidget);

      await away(tester, const Duration(minutes: 2));
      expect(lockScreen, findsOneWidget);
      expect(find.byType(AllNotesScreen, skipOffstage: false), findsNothing);
      // Only the Areas list beside the Agenda, hidden under the lock.
      expect(find.byType(AreasScreen, skipOffstage: false), findsOneWidget);
      expect(find.text('secret plan'), findsNothing);

      await tester.enterText(find.byKey(const ValueKey('lockPin')), pin);
      await tap(tester, find.byKey(const ValueKey('unlockPin')));
      expect(find.byType(AgendaScreen), findsOneWidget);
      expect(find.byType(AreasScreen), findsNothing);
    });

    testWidgets('locks at once when the Device says so', (tester) async {
      store.relockAfter = Duration.zero;
      await start(tester);
      await tester.enterText(find.byKey(const ValueKey('lockPin')), pin);
      await tap(tester, find.byKey(const ValueKey('unlockPin')));

      await away(tester, Duration.zero);
      expect(lockScreen, findsOneWidget);
    });

    testWidgets('keeps Capture open when it locks again meanwhile', (
      tester,
    ) async {
      await start(tester);
      await tester.enterText(find.byKey(const ValueKey('lockPin')), pin);
      await tap(tester, find.byKey(const ValueKey('unlockPin')));
      await swipeToAreas(tester);
      await tap(tester, find.byTooltip(en.allNotesTitle));
      await back(tester);
      await back(tester);
      await openTextCapture(tester);
      await tester.enterText(find.byType(TextField), 'long thought');

      await away(tester, const Duration(minutes: 5));
      expect(find.byType(CaptureScreen), findsOneWidget);

      await back(tester);
      expect(lockScreen, findsOneWidget);
      expect(notes.all().single.text, 'long thought');
    });

    testWidgets('the page Running goes when it locks again, also over '
        'Capture, and opens nothing while locked (obf-1078)', (tester) async {
      await start(tester);
      await tester.enterText(find.byKey(const ValueKey('lockPin')), pin);
      await tap(tester, find.byKey(const ValueKey('unlockPin')));
      // Running is a button of the Dashboard (obf-1306).
      await openRunningPage(tester);
      expect(find.byType(RunningScreen), findsOneWidget);

      await away(tester, const Duration(minutes: 5));
      expect(tester.takeException(), isNull);
      expect(lockScreen, findsOneWidget);
      expect(find.byType(RunningScreen, skipOffstage: false), findsNothing);

      await tester.enterText(find.byKey(const ValueKey('lockPin')), pin);
      await tap(tester, find.byKey(const ValueKey('unlockPin')));
      await openTextCapture(tester);
      // As a tap on the line under Capture's bar does.
      openRunning(tester.element(find.byType(CaptureScreen)));
      await tester.pumpAndSettle();
      expect(find.byType(RunningScreen), findsOneWidget);
      await away(tester, const Duration(minutes: 5));
      expect(tester.takeException(), isNull);
      expect(find.byType(RunningScreen, skipOffstage: false), findsNothing);
      expect(find.byType(CaptureScreen), findsOneWidget);

      openRunning(tester.element(find.byType(CaptureScreen)));
      await tester.pumpAndSettle();
      expect(find.byType(RunningScreen, skipOffstage: false), findsNothing);
    });

    testWidgets('keeps a share open in Capture over the browser when it '
        'locks again, and the browser goes', (tester) async {
      notes.capture('secret plan');
      await start(tester);
      await tester.enterText(find.byKey(const ValueKey('lockPin')), pin);
      await tap(tester, find.byKey(const ValueKey('unlockPin')));
      await swipeToAreas(tester);
      await tap(tester, find.byTooltip(en.allNotesTitle));

      photos.share(const SharedItem(text: 'https://example.org/pills'));
      await tester.pumpAndSettle();
      expect(find.byType(CaptureScreen), findsOneWidget);

      await away(tester, const Duration(minutes: 5));
      expect(find.byType(CaptureScreen), findsOneWidget);
      expect(find.byType(AllNotesScreen, skipOffstage: false), findsNothing);
      // Only the Areas list beside the Agenda, hidden under the lock.
      expect(find.byType(AreasScreen, skipOffstage: false), findsOneWidget);

      await back(tester);
      expect(lockScreen, findsOneWidget);
      expect(find.text('secret plan'), findsNothing);
      expect(
        notes.all().map((n) => n.text),
        contains('https://example.org/pills'),
      );
    });

    testWidgets('keeps the full-screen alarm over the lock', (tester) async {
      final routine = routines.create('Pills', daily(10));
      await start(tester);

      alarms.ring(
        Ringing(
          routineId: routine.id,
          occurrenceKey: Occurrence(Day(2026, 10, 24), ClockTime(10, 0)).key,
          title: 'Pills',
          body: '10:00',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(RingScreen), findsOneWidget);

      await tap(tester, find.byKey(const ValueKey('ringDone')));
      expect(routines.byId(routine.id)?.done, isNotEmpty);
      expect(lockScreen, findsOneWidget);
    });

    testWidgets('applies Done from a notification while locked', (
      tester,
    ) async {
      final routine = routines.create('Pills', daily(10));
      await start(tester);

      final occurrence = Occurrence(Day(2026, 10, 24), ClockTime(10, 0));
      alarms.tap(DoneTapped(1, routine.id, occurrence.key, now.toUtc()));
      await tester.pumpAndSettle();

      expect(routines.byId(routine.id)?.doneAt(occurrence), isNotNull);
      expect(lockScreen, findsOneWidget);
    });

    testWidgets('opens the Nudge screen only after the unlock', (tester) async {
      notes.capture('nees mor sauce');
      await start(tester);

      alarms.tapNudge();
      await tester.pumpAndSettle();
      expect(find.byType(NudgeScreen), findsNothing);
      expect(lockScreen, findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('lockPin')), pin);
      await tap(tester, find.byKey(const ValueKey('unlockPin')));
      expect(find.byType(NudgeScreen), findsOneWidget);
    });
  });

  group('an Area Lock', () {
    testWidgets('keeps the Area closed until the PIN is given', (tester) async {
      lockedDoctor();
      await start(tester);
      await swipeToAreas(tester);

      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      await tap(tester, find.text('Doctor'));
      expect(find.byKey(const ValueKey('pinField')), findsOneWidget);
      await enterPin(tester, '1357');
      expect(find.text(en.pinWrong), findsOneWidget);
      await tap(tester, find.widgetWithText(TextButton, en.cancel));
      expect(find.byType(AreaScreen), findsNothing);

      await tap(tester, find.text('Doctor'));
      await enterPin(tester, pin);
      expect(find.byType(AreaScreen), findsOneWidget);
      expect(find.text('Pills'), findsOneWidget);
    });

    testWidgets('closed again on its page, covers it with its name and '
        'Unlock, and shows it again as it was (obf-1275)', (tester) async {
      lockedDoctor();
      await start(tester);
      await swipeToAreas(tester);
      await tap(tester, find.text('Doctor'));
      await enterPin(tester, pin);
      expect(find.text('Pills'), findsOneWidget);

      await away(tester, store.relockAfter + const Duration(minutes: 1));
      final cover = find.byKey(const ValueKey('area-lock-cover'));
      expect(cover, findsOneWidget);
      expect(find.byType(AreaScreen), findsOneWidget, reason: 'still there');
      expect(
        find.descendant(of: cover, matching: find.text(en.areaLocked)),
        findsOneWidget,
      );
      expect(find.text(en.unlockArea('Doctor')), findsOneWidget);

      await tap(tester, find.byKey(const ValueKey('area-lock-unlock')));
      await enterPin(tester, pin);
      expect(cover, findsNothing);
      expect(find.byType(AreaScreen), findsOneWidget);
      expect(find.text('Pills'), findsOneWidget);
    });

    testWidgets('closed again in the editor, covers it and keeps the text '
        'typed (obf-1275)', (tester) async {
      final (doctor: _, :note, routine: _) = lockedDoctor();
      await start(tester);
      await swipeToAreas(tester);
      await tap(tester, find.text('Doctor'));
      await enterPin(tester, pin);
      final page = tester.element(find.byType(AreaScreen));
      unawaited(openNote(page, notes, places, note));
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditorScreen), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Pills at noon');
      await tester.pump();

      await away(tester, store.relockAfter + const Duration(minutes: 1));
      expect(find.byKey(const ValueKey('area-lock-cover')), findsOneWidget);
      expect(find.byType(NoteEditorScreen), findsOneWidget);

      await tap(tester, find.byKey(const ValueKey('area-lock-unlock')));
      await enterPin(tester, pin);
      expect(find.byKey(const ValueKey('area-lock-cover')), findsNothing);
      expect(find.byType(NoteEditorScreen), findsOneWidget);
      expect(find.text('Pills at noon'), findsOneWidget);
    });

    testWidgets('asks for the PIN before its menu does anything', (
      tester,
    ) async {
      final (:doctor, note: _, routine: _) = lockedDoctor();
      await start(tester);
      await swipeToAreas(tester);
      // The Area's own ⋮, not the list's in the top bar (obf-1096).
      final menu = find.byKey(ValueKey('area-menu-${doctor.id}'));

      await tap(tester, menu);
      await tap(tester, find.text(en.rename));
      expect(find.byKey(const ValueKey('pinField')), findsOneWidget);
      await tap(tester, find.widgetWithText(TextButton, en.cancel));
      expect(find.text(en.rename), findsNothing, reason: 'no name asked');

      await tap(tester, menu);
      await tap(tester, find.text(en.rename));
      await enterPin(tester, pin);
      expect(find.byKey(const ValueKey('pinField')), findsNothing);
      expect(find.byType(AlertDialog), findsOneWidget, reason: 'the name');
    });

    testWidgets('opens with biometrics where they are on', (tester) async {
      lockedDoctor();
      biometrics.can = true;
      store.biometricsOn = true;
      await start(tester);
      await swipeToAreas(tester);

      await tap(tester, find.text('Doctor'));
      expect(biometrics.asked, [en.unlockArea('Doctor')]);
      expect(find.byType(AreaScreen), findsOneWidget);
    });

    testWidgets('keeps its Notes out of search and All Notes until opened, '
        'and closes back on the Agenda', (tester) async {
      lockedDoctor();
      notes.capture('Pills for the cat');
      await start(tester);
      await swipeToAreas(tester);

      await tester.enterText(find.byType(TextField), 'Pill');
      await tester.pump(BrowserSearchField.pause);
      await tester.pumpAndSettle();
      // On the card and among the places found under it (obf-1047).
      expect(find.text('Pills for the cat'), findsNWidgets(2));
      expect(find.text('Pills'), findsNothing);

      await tap(tester, find.byTooltip(en.allNotesTitle));
      expect(find.text('Pills for the cat'), findsOneWidget);
      expect(find.text('Pills'), findsNothing);
      await back(tester);

      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Doctor'));
      await enterPin(tester, pin);
      await back(tester);
      await tap(tester, find.byTooltip(en.allNotesTitle));
      expect(find.text('Pills'), findsOneWidget, reason: 'open now');
      await back(tester);
      await back(tester);

      // Back on the Agenda: closed again.
      await swipeToAreas(tester);
      await tap(tester, find.byTooltip(en.allNotesTitle));
      expect(find.text('Pills'), findsNothing);
    });

    testWidgets('shows a Masked Occurrence on the Agenda without its title, '
        'checkable without unlocking', (tester) async {
      final (:routine, doctor: _, note: _) = lockedDoctor();
      await startWeek(tester);

      expect(find.text('Pills'), findsNothing);
      // Today's and tomorrow's: the days after are folded (obf-1305).
      expect(find.text(en.maskedRoutineAt('10:00')), findsNWidgets(2));

      await tap(tester, find.byType(Checkbox).first);
      expect(find.byKey(const ValueKey('pinField')), findsNothing);
      final occurrence = Occurrence(Day(2026, 10, 24), ClockTime(10, 0));
      expect(routines.byId(routine.id)?.doneAt(occurrence), isNotNull);
    });

    testWidgets('asks for the PIN before a Masked row opens its Note '
        '(#270)', (tester) async {
      lockedDoctor();
      await start(tester);

      await tap(tester, find.text(en.maskedRoutineAt('10:00')).first);
      expect(find.byType(NoteEditorScreen), findsNothing);
      await enterPin(tester, pin);
      expect(find.byType(NoteEditorScreen), findsOneWidget);
      expect(find.text('Pills'), findsOneWidget);
    });

    testWidgets("asks for the PIN before a Masked row's Edit schedule opens "
        'its Routine (#270)', (tester) async {
      final (:routine, doctor: _, note: _) = lockedDoctor();
      await start(tester);

      await tap(tester, find.byKey(ValueKey('row-menu-${routine.id}')).first);
      await tap(tester, find.byKey(const ValueKey('row-schedule')));
      expect(find.byType(RoutineEditorScreen), findsNothing);
      await enterPin(tester, pin);
      expect(find.byType(RoutineEditorScreen), findsOneWidget);
    });

    testWidgets("a tap on a locked Area's notification marks its Masked "
        'row, asking for no PIN and showing nothing of it (obf-1039)', (
      tester,
    ) async {
      final (:routine, doctor: _, note: _) = lockedDoctor();
      await start(tester);

      alarms.tapOccurrence((
        routineId: routine.id,
        occurrenceKey: '2026-10-24T10:00',
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pinField')), findsNothing);
      expect(find.byType(NoteEditorScreen), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(ValueKey('row-${routine.id}@2026-10-24T10:00')),
          matching: find.byKey(const ValueKey('agenda-marked')),
        ),
        findsOneWidget,
      );
      expect(find.text('Pills'), findsNothing);
    });

    testWidgets("asks for the PIN before a Masked row's History opens; "
        'the row shares no calendar file (obf-1014)', (tester) async {
      final (:routine, doctor: _, note: _) = lockedDoctor();
      await start(tester);

      await tap(tester, find.byKey(ValueKey('row-menu-${routine.id}')).first);
      expect(find.text(en.share), findsNothing);
      await tap(tester, find.byKey(const ValueKey('row-history')));
      expect(find.byKey(const ValueKey('pinField')), findsOneWidget);
      await tap(tester, find.widgetWithText(TextButton, en.cancel));
      expect(
        find.text('Pills'),
        findsNothing,
        reason: 'the title stays hidden',
      );

      await tap(tester, find.byKey(ValueKey('row-menu-${routine.id}')).first);
      await tap(tester, find.byKey(const ValueKey('row-history')));
      await enterPin(tester, pin);
      expect(find.byKey(const ValueKey('pinField')), findsNothing);
      expect(find.text(en.historyTitle), findsWidgets);
    });

    testWidgets('shows a Reminder Masked as "Private Reminder"', (
      tester,
    ) async {
      final doctor = places.addArea('Doctor');
      final note = notes.capture('Blood test', place: doctor.id);
      routines.spawn(
        note.id,
        Schedule(start: Day(2026, 10, 24), times: [ClockTime(11, 0)]),
      );
      store.setAreaLocked(doctor.id, true);
      await start(tester);

      expect(find.text('Blood test'), findsNothing);
      expect(find.text(en.maskedReminder), findsOneWidget);
      expect({for (final a in alarms.armed) a.title}, {en.maskedReminder});
    });

    testWidgets('shows its Occurrences in full when the Area says so', (
      tester,
    ) async {
      lockedDoctor(masked: false);
      await startWeek(tester);

      // Today's and tomorrow's: the days after are folded (obf-1305).
      expect(find.text('Pills'), findsNWidgets(2));
      expect(alarms.armed.map((a) => a.title), everyElement('Pills'));
    });

    testWidgets('arms Masked alarms, for the notification and the ring '
        'screen', (tester) async {
      lockedDoctor();
      routines.create('Water plants', daily(12));
      await start(tester);

      final titles = {for (final a in alarms.armed) a.title};
      expect(titles, {en.maskedRoutineAt('10:00'), 'Water plants'});
    });

    testWidgets('shows a Masked Missed Occurrence, checkable', (tester) async {
      // Made two days ago: yesterday's 10:00 was Missed.
      now = DateTime(2026, 10, 22, 9);
      final (:routine, doctor: _, note: _) = lockedDoctor();
      now = DateTime(2026, 10, 24, 9);
      await start(tester);

      final card = find.byType(MissedSummaryCard);
      expect(card, findsOneWidget);
      expect(
        find.descendant(of: card, matching: find.textContaining('Pills')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: card,
          matching: find.textContaining(en.maskedRoutine),
        ),
        findsOneWidget,
      );
      await tap(
        tester,
        find.descendant(of: card, matching: find.byType(Checkbox)).first,
      );
      expect(find.byKey(const ValueKey('pinField')), findsNothing);
      expect(routines.byId(routine.id)?.done, isNotEmpty);
    });

    testWidgets('masks the Agenda widget', (tester) async {
      lockedDoctor();
      routines.create('Water plants', daily(12));
      final snapshot = AgendaSnapshot.of(store, deviceWallClock, en, 'en');
      expect(
        [
          for (final row in [...?snapshot.days['2026-10-24']]) row.title,
        ],
        [en.maskedRoutineAt('10:00'), 'Water plants'],
      );
    });

    testWidgets('masks the calendar mirror', (tester) async {
      final mirror = FakeMirror(allowed: true);
      store.mirrorCalendar = (id: '1', name: 'Personal');
      lockedDoctor();
      routines.create('Water plants', daily(12));
      await start(tester, mirror: mirror);

      final titles = {
        for (final event in mirror.mirroredIn('1').values) event.title,
      };
      expect(titles, {en.maskedRoutine, 'Water plants'});
    });
  });

  group('lists elsewhere leave a closed Area out', () {
    /// [screen] with the app's lock above it, the way the app shows it.
    Future<void> show(
      WidgetTester tester,
      Widget screen, {
      List<String> open = const [],
    }) async {
      final lock = AppLock(store: store);
      addTearDown(lock.dispose);
      open.forEach(lock.openArea);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: LockScope(lock: lock, child: screen),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the trash, Notes and Routines alike', (tester) async {
      final (:doctor, :note, :routine) = lockedDoctor();
      final other = notes.capture('Blood test', place: doctor.id);
      notes.trash(other.id);
      routines.trash(routine.id);
      notes.trash(notes.capture('Milk').id);
      await show(tester, TrashScreen(notes: notes, places: places));

      expect(find.text('Milk'), findsOneWidget);
      expect(find.text('Blood test'), findsNothing);
      expect(find.textContaining(note.text), findsNothing);
    });

    testWidgets('merging into', (tester) async {
      lockedDoctor();
      notes.capture('Pill box');
      final milk = notes.capture('Milk');
      await show(
        tester,
        MergeIntoScreen(notes: notes, places: places, noteId: milk.id),
      );

      expect(find.text('Pill box'), findsOneWidget);
      expect(find.text('Pills'), findsNothing);
    });

    testWidgets('filing into: the Area takes Notes, its Topics stay hidden', (
      tester,
    ) async {
      final (:doctor, note: _, routine: _) = lockedDoctor();
      final dentist = places.addTopic(doctor.id, 'Dentist');
      final home = places.addArea('Home');
      places.addTopic(home.id, 'Garden');
      // Filed into last before the lock closed (#272): the Topic stays
      // hidden on top too, and no new Topic is made there.
      store.filedInto(dentist.id);
      await show(tester, FileIntoScreen(places: places));
      // The closed Area has no arrow: nothing would show under it
      // (obf-1262); the open one shows its Topics by its arrow.
      expect(find.byKey(ValueKey('file-into-fold-${doctor.id}')), findsNothing);
      await tester.tap(find.byKey(ValueKey('file-into-fold-${home.id}')));
      await tester.pumpAndSettle();

      expect(find.text('Doctor'), findsOneWidget);
      expect(find.text('Dentist'), findsNothing);
      expect(find.text('Garden'), findsOneWidget);
      expect(find.text(en.fileIntoRecent), findsNothing);
      expect(
        find.byKey(ValueKey('file-into-new-topic-${doctor.id}')),
        findsNothing,
      );
      expect(
        find.byKey(ValueKey('file-into-new-topic-${home.id}')),
        findsOneWidget,
      );
    });

    testWidgets('all Routines and Reminders, and so the exported file', (
      tester,
    ) async {
      lockedDoctor();
      routines.create('Water plants', daily(12));
      await show(
        tester,
        CalendarScope(
          calendar: calendar,
          child: AllRoutinesScreen(notes: notes, places: places),
        ),
      );

      expect(find.text('Water plants'), findsOneWidget);
      expect(find.textContaining('Pills'), findsNothing);
      await tap(tester, find.byTooltip(en.exportCalendarFile));
      final (_, ics) = calendar.shared.single;
      expect(ics, contains('SUMMARY:Water plants'));
      expect(ics, isNot(contains('Pills')));
    });

    testWidgets('all Routines and Reminders: each card carries its Area\'s '
        'colour and icon, an opened Masked Area\'s too', (tester) async {
      final (:doctor, note: _, routine: _) = lockedDoctor();
      places.setColour(doctor.id, 'C62828');
      places.setIcon(doctor.id, 'health');
      final home = places.addArea('Home');
      places.setColour(home.id, '2E7D32');
      places.setIcon(home.id, 'garden');
      routines.spawn(
        notes.capture('Water plants', place: home.id).id,
        daily(12),
      );
      routines.create('Call Mum', daily(18));
      await show(
        tester,
        AllRoutinesScreen(notes: notes, places: places),
        open: [doctor.id],
      );

      Finder card(String text) => find.ancestor(
        of: find.text(text),
        matching: find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('routine-'),
        ),
      );
      Color? edge(Finder card) => tester
          .widgetList<Container>(
            find.descendant(of: card, matching: find.byType(Container)),
          )
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.border)
          .whereType<Border>()
          .where((b) => b.left != BorderSide.none)
          .map((b) => b.left.color)
          .singleOrNull;
      Color? icon(Finder card, IconData data) => tester
          .widget<Icon>(find.descendant(of: card, matching: find.byIcon(data)))
          .color;

      expect(edge(card('Water plants')), const Color(0xFF2E7D32));
      expect(icon(card('Water plants'), Icons.yard), const Color(0xFF2E7D32));
      // Open, the Masked Area's Routine shows in full, with its mark.
      expect(edge(card('Pills')), const Color(0xFFC62828));
      expect(icon(card('Pills'), Icons.favorite), const Color(0xFFC62828));
      // Unsorted, it carries no Area's mark.
      expect(edge(card('Call Mum')), isNull);
    });
  });

  group('Settings', () {
    Future<void> openSettings(WidgetTester tester) async {
      await openSettingsPage(tester, SettingsPage.privacy);
    }

    testWidgets('turn the App Lock on with a new PIN, and off only with '
        'the PIN', (tester) async {
      // No PIN yet on this Device.
      store.setLocalSetting('lockPin', '');
      await start(tester);
      await openSettings(tester);

      final appLock = find.byKey(const ValueKey('appLock'));
      await tap(tester, appLock);
      await tester.enterText(find.byKey(const ValueKey('newPin')), '1357');
      await tester.enterText(find.byKey(const ValueKey('newPinAgain')), '1358');
      await tap(tester, find.widgetWithText(TextButton, en.save));
      expect(find.text(en.pinMismatch), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('newPinAgain')), '1357');
      await tap(tester, find.widgetWithText(TextButton, en.save));
      expect(store.appLockOn, isTrue);
      expect(store.checkPin('1357'), isTrue);
      expect(lockScreen, findsNothing, reason: 'locks next time');

      await tap(tester, appLock);
      await tap(tester, find.widgetWithText(TextButton, en.cancel));
      expect(store.appLockOn, isTrue);
      await tap(tester, appLock);
      await enterPin(tester, '1357');
      expect(store.appLockOn, isFalse);
    });

    testWidgets('lock an Area, and mask or show its alarms', (tester) async {
      final doctor = places.addArea('Doctor');
      routines.spawn(notes.capture('Pills', place: doctor.id).id, daily(10));
      await start(tester);
      expect({for (final a in alarms.armed) a.title}, {'Pills'});
      await openSettings(tester);
      await tap(tester, find.byKey(const ValueKey('areaLocks')));

      await tap(tester, find.byKey(ValueKey('areaLock-${doctor.id}')));
      expect(store.isAreaLocked(doctor.id), isTrue);
      expect(
        {for (final a in alarms.armed) a.title},
        {en.maskedRoutineAt('10:00')},
      );

      // Showing them in full asks for the PIN.
      await tap(tester, find.text(en.areaAlarmsFull));
      await enterPin(tester, pin);
      expect(store.isAreaMasked(doctor.id), isFalse);
      expect({for (final a in alarms.armed) a.title}, {'Pills'});

      await tap(tester, find.byKey(ValueKey('areaLock-${doctor.id}')));
      await enterPin(tester, pin);
      expect(store.isAreaLocked(doctor.id), isFalse);
    });

    testWidgets('choose the re-lock time in a radio column that keeps a '
        'value outside the choices', (tester) async {
      store.relockAfter = const Duration(minutes: 10);
      await start(tester);
      await openSettings(tester);

      final column = find.byKey(const ValueKey('relock'));
      await tester.scrollUntilVisible(
        column,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: column, matching: find.byType(ChoiceChip)),
        findsNWidgets(5),
      );
      int chosen() => tester.widget<ChoiceChips<int>>(column).value;
      expect(chosen(), 10);
      expect(
        find.descendant(of: column, matching: find.text('10 min')),
        findsOneWidget,
      );

      await tap(
        tester,
        find.descendant(of: column, matching: find.text(en.relockAtOnce)),
      );
      expect(store.relockAfter, Duration.zero);
      expect(chosen(), 0);
      expect(store.allEntries(), isEmpty, reason: 'settings are never synced');
    });

    testWidgets('offer biometrics only where the Device has them', (
      tester,
    ) async {
      await start(tester);
      await openSettings(tester);
      expect(find.byKey(const ValueKey('biometrics')), findsNothing);
    });

    testWidgets('name Face ID and Touch ID on the iPhone (#244)', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        biometrics.can = true;
        await start(tester);
        await openSettings(tester);
        expect(find.text('Unlock with Face ID or Touch ID'), findsOneWidget);
        expect(find.text(en.unlockBiometrics), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('switch biometrics on with the PIN, once they work', (
      tester,
    ) async {
      biometrics.can = true;
      biometrics.answer = false;
      await start(tester);
      await openSettings(tester);

      final toggle = find.byKey(const ValueKey('biometrics'));
      await tap(tester, toggle);
      await enterPin(tester, pin);
      expect(store.biometricsOn, isFalse, reason: 'they failed');
      biometrics.answer = true;
      await tap(tester, toggle);
      await enterPin(tester, pin);
      expect(store.biometricsOn, isTrue);
    });

    testWidgets('never let the screen lock alone in: switching biometrics '
        'on asks for the PIN first', (tester) async {
      lockedDoctor();
      biometrics.can = true;
      await start(tester);
      await openSettings(tester);

      await tap(tester, find.byKey(const ValueKey('biometrics')));
      expect(find.byKey(const ValueKey('pinField')), findsOneWidget);
      expect(biometrics.asked, isEmpty);
      await tap(tester, find.widgetWithText(TextButton, en.cancel));
      expect(store.biometricsOn, isFalse);
    });
  });

  group('a forgotten PIN (obf-1427)', () {
    Finder key(String name) => find.byKey(ValueKey(name));

    /// Sets Backups up; their recovery key.
    Future<String> backups() => setUpBackups(
      store,
      'correct horse',
      kdf: const BackupKdf(memory: 64, iterations: 1),
    );

    Future<void> typeKey(WidgetTester tester, String code) async {
      await tester.enterText(key('restore-code'), code);
      await tester.ensureVisible(key('restore'));
      await tap(tester, key('restore'));
    }

    Future<void> newPin(WidgetTester tester, String pin) async {
      await tester.enterText(key('newPin'), pin);
      await tester.enterText(key('newPinAgain'), pin);
      await tap(tester, find.widgetWithText(TextButton, en.save));
    }

    testWidgets('at the App Lock the recovery key lets a new PIN be set, '
        'and the app opens', (tester) async {
      store.appLockOn = true;
      final code = await backups();
      await start(tester);
      await tap(tester, key('forgotPin'));
      await typeKey(tester, code);
      // Given up: still locked, the old PIN stays.
      await tap(tester, find.widgetWithText(TextButton, en.cancel));
      expect(store.checkPin(pin), isTrue);
      // Right counts once: the key is asked for again.
      expect(find.text(code), findsNothing);
      await typeKey(tester, code);
      await newPin(tester, '97531');
      expect(lockScreen, findsNothing);
      expect(store.checkPin('97531'), isTrue);
      expect(store.checkPin(pin), isFalse);
    });

    testWidgets('another recovery key opens nothing', (tester) async {
      store.appLockOn = true;
      final other = Store.inMemory();
      addTearDown(other.close);
      await backups();
      final code = await setUpBackups(
        other,
        'correct horse',
        kdf: const BackupKdf(memory: 64, iterations: 1),
      );
      await start(tester);
      await tap(tester, key('forgotPin'));
      await typeKey(tester, code);
      expect(key('forgotPinWrong'), findsOneWidget);
      expect(key('newPin'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(lockScreen, findsOneWidget);
    });

    testWidgets('the page stays while the camera locks the app again', (
      tester,
    ) async {
      store
        ..appLockOn = true
        ..relockAfter = Duration.zero;
      await backups();
      await start(tester);
      await tap(tester, key('forgotPin'));
      await away(tester, const Duration(minutes: 1));
      expect(find.byType(ForgotPinScreen), findsOneWidget);
    });

    testWidgets('a phone put down halfway lets nobody in: what was typed '
        'and the New PIN dialog are gone', (tester) async {
      store.appLockOn = true;
      final code = await backups();
      await start(tester);
      await tester.enterText(key('lockPin'), pin);
      await away(tester, store.relockAfter);
      await tap(tester, key('unlockPin'));
      expect(lockScreen, findsOneWidget);
      await tap(tester, key('forgotPin'));
      await tester.enterText(key('restore-passphrase'), 'correct horse');
      await tester.enterText(key('restore-code'), code);
      // A short look elsewhere keeps them.
      await away(tester, const Duration(seconds: 1));
      expect(find.text(code), findsOneWidget);
      await away(tester, store.relockAfter);
      expect(find.text(code), findsNothing);
      expect(find.text('correct horse'), findsNothing);
      await typeKey(tester, code);
      expect(key('newPin'), findsOneWidget);
      await away(tester, store.relockAfter);
      expect(key('newPin'), findsNothing);
      expect(find.text(code), findsNothing);
      expect(find.byType(ForgotPinScreen), findsOneWidget);
      expect(store.checkPin(pin), isTrue);
    });

    /// [page] over a first page, with the [AppLock] it listens to.
    Future<AppLock> over(
      WidgetTester tester,
      Widget page, {
      PairingPlatform pairing = const NoPairing(),
    }) async {
      final lock = AppLock(store: store, platform: biometrics);
      addTearDown(lock.dispose);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => LockScope(
            lock: lock,
            child: PhotoScope(
              photos: photos,
              bytes: (_) => null,
              child: PairingScope(
                pairing: pairing,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => page)),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tap(tester, find.text('open'));
      return lock;
    }

    /// The phone is put down until after the re-lock time; no frame is
    /// drawn meanwhile.
    void putDown(AppLock lock) {
      lock.hidden();
      now = now.add(store.relockAfter);
      lock.shown();
    }

    testWidgets('a check that ends while the phone is put down lets nobody '
        'set a PIN', (tester) async {
      await backups();
      final derived = Completer<Uint8List>();
      final lock = await over(
        tester,
        ForgotPinScreen(store: store, derive: (_, _, _) => derived.future),
      );
      await tester.enterText(key('restore-passphrase'), 'correct horse');
      await tester.ensureVisible(key('restore'));
      await tester.tap(key('restore'));
      await tester.pump();
      lock.hidden();
      derived.complete(
        await tester.runAsync(
          () => backupPassKey(
            'correct horse',
            store.backupPass!.kdf,
            store.backupPass!.salt,
          ),
        ),
      );
      await tester.idle();
      now = now.add(store.relockAfter);
      lock.shown();
      await tester.pumpAndSettle();
      expect(key('newPin'), findsNothing);
      expect(find.byType(ForgotPinScreen), findsOneWidget);
      expect(store.checkPin(pin), isTrue);
    });

    testWidgets('a page opened over the New PIN dialog stays when the dialog '
        'goes', (tester) async {
      final lock = await over(tester, const Scaffold(body: Text('below')));
      final context = tester.element(find.text('below'));
      String? given = 'nothing yet';
      unawaited(askNewPin(context, store).then((p) => given = p));
      await tester.pumpAndSettle();
      unawaited(
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('an alarm')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      putDown(lock);
      await tester.pumpAndSettle();
      expect(find.text('an alarm'), findsOneWidget);
      expect(given, isNull);
      Navigator.of(context).pop();
      await tester.pumpAndSettle();
      expect(key('newPin'), findsNothing);
      expect(find.text('below'), findsOneWidget);
    });

    testWidgets('a scanned key stays, a typed one is gone after a long time '
        'in the camera', (tester) async {
      final code = await backups();
      photos.camera = Completer();
      final lock = await over(
        tester,
        ForgotPinScreen(store: store),
        pairing: _ReadsCode(code),
      );
      await tester.enterText(key('restore-code'), 'typed');
      await tap(tester, key('restore-scan'));
      putDown(lock);
      await tester.pumpAndSettle();
      expect(find.text('typed'), findsNothing);
      photos.camera!.complete(Uint8List(1));
      await tester.pumpAndSettle();
      expect(find.text(code), findsOneWidget);
    });

    testWidgets('the page with this Device\'s code goes when the phone is put '
        'down, and lets nobody in', (tester) async {
      late Future<bool> Function(JoinAsk, ProfileChoice?) asks;
      final lock = await over(
        tester,
        HostScreen(
          store: store,
          title: 'Pair',
          start:
              (
                _, {
                required name,
                required ask,
                inviting,
                required onSession,
              }) async {
                asks = ask;
                throw StateError('no network here');
              },
        ),
      );
      var let = true;
      unawaited(
        asks(
          const JoinAsk(device: 'x', name: 'Stranger'),
          null,
        ).then((v) => let = v),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JoinAskDialog), findsOneWidget);
      putDown(lock);
      await tester.pumpAndSettle();
      expect(find.byType(JoinAskDialog), findsNothing);
      expect(find.byType(HostScreen), findsNothing);
      expect(let, isFalse);
    });

    testWidgets('at Change PIN a new PIN is asked for once', (tester) async {
      final code = await backups();
      await start(tester);
      await openSettingsPage(tester, SettingsPage.privacy);
      await tap(tester, key('changePin'));
      await tap(tester, key('forgotPin'));
      await typeKey(tester, code);
      await newPin(tester, '97531');
      expect(key('newPin'), findsNothing);
      expect(key('pinField'), findsNothing);
      expect(store.checkPin('97531'), isTrue);
    });

    for (final way in ['show-code', 'join', 'send-bundle']) {
      testWidgets('Sync asks for the PIN before $way, as it hands out the '
          'locked Areas', (tester) async {
        tester.view.physicalSize = const Size(800, 4000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        lockedDoctor();
        final lock = AppLock(store: store, platform: biometrics);
        addTearDown(lock.dispose);
        var went = false;
        final bundles = FakeBundles(Directory.systemTemp);
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: LockScope(
              lock: lock,
              child: BundleScope(
                bundles: bundles,
                child: SyncScreen(
                  store: store,
                  host:
                      (
                        _, {
                        required name,
                        required ask,
                        inviting,
                        required onSession,
                      }) async {
                        went = true;
                        throw StateError('not reached');
                      },
                  join: (_, _, {required name}) async {
                    went = true;
                    throw StateError('not reached');
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          key('code'),
          encodePairCode('192.168.1.5', 4711, '123456', List.filled(32, 7)),
        );
        await tap(tester, key(way));
        expect(key('pinField'), findsOneWidget);
        await tap(tester, find.widgetWithText(TextButton, en.cancel));
        expect(went, isFalse);
        expect(bundles.shared, isEmpty);
        expect(find.byType(HostScreen), findsNothing);
      });
    }

    testWidgets('without Backups it only says what stays locked', (
      tester,
    ) async {
      store.appLockOn = true;
      await start(tester);
      await tap(tester, key('forgotPin'));
      expect(find.text(en.forgotPinNoBackups), findsOneWidget);
      expect(find.text(en.forgotPinStaysLocked), findsOneWidget);
      expect(key('restore'), findsNothing);
    });

    testWidgets('the passphrase works as well', (tester) async {
      await backups();
      bool? set;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => set = await Navigator.of(context).push(
                MaterialPageRoute<bool>(
                  builder: (_) =>
                      ForgotPinScreen(store: store, derive: backupPassKey),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tap(tester, find.text('open'));
      await tester.enterText(key('restore-passphrase'), 'correct horse');
      await tap(tester, key('restore'));
      await newPin(tester, '97531');
      expect(set, isTrue);
      expect(store.checkPin('97531'), isTrue);
    });

    for (final ready in [false, true]) {
      testWidgets(
        ready
            ? 'the Recovery Sheet asks for the PIN first, so it opens no '
                  'locked Area'
            : 'setting Backups up asks for the PIN first, so it opens no '
                  'locked Area',
        (tester) async {
          lockedDoctor();
          if (ready) await backups();
          final lock = AppLock(store: store, platform: biometrics);
          addTearDown(lock.dispose);
          await tester.pumpWidget(
            MaterialApp(
              localizationsDelegates: appLocalizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: LockScope(
                lock: lock,
                child: BackupScreen(store: store, derive: backupPassKey),
              ),
            ),
          );
          await tester.pumpAndSettle();
          if (ready) {
            await tap(tester, key('sheet-share'));
          } else {
            await tester.enterText(key('passphrase'), 'my own words');
            await tester.enterText(key('passphrase-again'), 'my own words');
            await tester.ensureVisible(key('set-up'));
            await tap(tester, key('set-up'));
          }
          expect(key('pinField'), findsOneWidget);
          await tap(tester, find.widgetWithText(TextButton, en.cancel));
          expect(store.backupsSetUp, ready);
        },
      );
    }

    testWidgets('a new PIN without Backups warns and leads to them; the '
        'warning stays in the Settings until they are set up', (tester) async {
      store.setLocalSetting('lockPin', '');
      await start(tester);
      await openSettingsPage(tester, SettingsPage.privacy);
      expect(key('noWayBack'), findsNothing);
      await tap(tester, key('appLock'));
      expect(key('noWayBack'), findsOneWidget);
      await tester.ensureVisible(key('noWayBackSetUp'));
      await tap(tester, key('noWayBackSetUp'));
      expect(find.byType(BackupScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await newPin(tester, '1357');
      expect(store.appLockOn, isTrue);
      expect(key('noWayBack'), findsOneWidget);
      await backups();
      store.appLockOn = false;
      await tester.pumpWidget(const SizedBox());
      await start(tester);
      await openSettingsPage(tester, SettingsPage.privacy);
      expect(key('changePin'), findsOneWidget);
      expect(key('noWayBack'), findsNothing);
    });

    testWidgets('on a small phone in German with Fat fingers and Pictograms '
        'nothing overflows', (tester) async {
      tester.view
        ..physicalSize = const Size(360, 720)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.localesTestValue = const [Locale('de')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      store
        ..appLockOn = true
        ..fatFingers = true
        ..pictograms = true;
      await backups();
      await start(tester);
      await tester.ensureVisible(key('forgotPin'));
      await tap(tester, key('forgotPin'));
      await tester.drag(find.byType(ListView).last, const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
