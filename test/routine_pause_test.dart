import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/all_routines_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/app_lock.dart';
import 'package:oldbrainfix/src/dates.dart';
import 'package:oldbrainfix/src/routine_editor_screen.dart';
import 'package:oldbrainfix/src/schedule_text.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';
import 'open_settings.dart';

/// Pausing a Routine (obf-1378, ADR 0091): Pause… in the Routine editor
/// of a repeating one, never a Reminder, with a day it comes back on or
/// none; its line, "Back on …" or "Paused", in the editor, in All
/// Routines and Reminders and on its Note's card; Unpause ends it.
void main() {
  late Store store;
  late Notes notes;
  late Routines routines;
  final en = lookupAppLocalizations(const Locale('en'));
  // 09:00 on Saturday, 24 October 2026, on the test machine's clock.
  var now = DateTime(2026, 10, 24, 9);
  final today = Day(2026, 10, 24);

  setUp(() {
    now = DateTime(2026, 10, 24, 9);
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    notes = Notes(store);
    routines = Routines(store);
  });
  tearDown(() => store.close());

  Schedule daily() => Schedule(
    start: Day(2026, 10, 1),
    times: [ClockTime(8, 0)],
    rule: Recurrence.parse('FREQ=DAILY'),
  );

  /// The line of a Routine paused until [day].
  String backOn(Day day) => en.routineBackOn(shortDayInWords('en', day, today));

  /// The editor's preview line of the 08:00 Occurrence on [day] of
  /// October 2026 (obf-1378).
  String next(int day) {
    final o = Occurrence(Day(2026, 10, day), ClockTime(8, 0));
    return '${dayText('en', o.day)}  ${occurrenceTime(en, 'en', o)}';
  }

  final panel = find.byKey(const ValueKey('routinePause'));
  final pauseButton = find.byKey(const ValueKey('routine-pause'));
  final line = find.byKey(const ValueKey('routine-pause-line'));
  final unpause = find.byKey(const ValueKey('routine-unpause'));
  final ok = find.byKey(const ValueKey('routine-pause-ok'));
  final backOnSwitch = find.byKey(const ValueKey('routine-pause-back-on'));

  /// Opens the editor of [routine] over the Agenda.
  Future<void> edit(WidgetTester tester, Routine routine) async {
    await tester.pumpWidget(OldBrainFixApp(store: store, alarms: FakeAlarms()));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(AgendaScreen));
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<bool>(
          builder: (_) => RoutineEditorScreen(
            notes: notes,
            places: Places(store),
            routineId: routine.id,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(RoutineEditorScreen), findsOneWidget);
  }

  /// Scrolls the editor's lazy page until [target] is built and on
  /// screen.
  Future<void> scrollTo(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(
      target,
      200,
      scrollable: find
          .descendant(
            of: find.byType(RoutineEditorScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// The day [n] of the month shown in the dialog's calendar.
  Finder calendarDay(int n) => find.descendant(
    of: find.byType(CalendarDatePicker),
    matching: find.text('$n'),
  );

  group('the Routine editor', () {
    testWidgets('Pause… with a day shows "Back on" that day', (tester) async {
      final pills = routines.create('pills', daily());
      await edit(tester, pills);
      await scrollTo(tester, panel);
      expect(line, findsNothing);
      expect(unpause, findsNothing);

      await tap(tester, pauseButton);
      expect(find.text(en.routinePauseTitle), findsOneWidget);
      expect(find.text(en.routinePauseBackOnHint), findsOneWidget);
      // No day is picked at first.
      expect(tester.widget<Switch>(backOnSwitch).value, isFalse);
      await tap(tester, calendarDay(27));
      expect(tester.widget<Switch>(backOnSwitch).value, isTrue);
      await tap(tester, ok);

      expect(find.byType(AlertDialog), findsNothing);
      expect(
        routines.pauseOf(pills.id, deviceWallClock)?.backOn,
        Day(2026, 10, 27),
      );
      await scrollTo(tester, line);
      expect(tester.widget<Text>(line).data, backOn(Day(2026, 10, 27)));
      expect(unpause, findsOneWidget);
      // Still open: the pause is written at once, not by Save.
      expect(find.byType(RoutineEditorScreen), findsOneWidget);
    });

    testWidgets('Pause… without a day shows "Paused"', (tester) async {
      final pills = routines.create('pills', daily());
      await edit(tester, pills);
      await scrollTo(tester, panel);
      await tap(tester, pauseButton);
      await tap(tester, ok);

      final pause = routines.pauseOf(pills.id, deviceWallClock);
      expect(pause, isNotNull);
      expect(pause?.backOn, isNull);
      await scrollTo(tester, line);
      expect(tester.widget<Text>(line).data, en.routinePaused);
    });

    testWidgets('a day picked again, or the switch off, picks none', (
      tester,
    ) async {
      final pills = routines.create('pills', daily());
      await edit(tester, pills);
      await scrollTo(tester, panel);
      await tap(tester, pauseButton);
      await tap(tester, calendarDay(27));
      await tap(tester, calendarDay(27));
      expect(tester.widget<Switch>(backOnSwitch).value, isFalse);
      await tap(tester, calendarDay(28));
      await tap(tester, backOnSwitch);
      expect(tester.widget<Switch>(backOnSwitch).value, isFalse);
      await tap(tester, ok);
      expect(routines.pauseOf(pills.id, deviceWallClock)?.backOn, isNull);
    });

    testWidgets('Cancel pauses nothing', (tester) async {
      final pills = routines.create('pills', daily());
      await edit(tester, pills);
      await scrollTo(tester, panel);
      await tap(tester, pauseButton);
      await tap(tester, calendarDay(27));
      await tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(en.cancel),
        ),
      );
      expect(routines.pauseOf(pills.id, deviceWallClock), isNull);
      expect(line, findsNothing);
    });

    testWidgets('Pause… while paused opens on its day and changes it', (
      tester,
    ) async {
      final pills = routines.create('pills', daily());
      routines.pause(pills.id, deviceWallClock, backOn: Day(2026, 10, 27));
      // A minute on: the change is not on the same instant as the pause.
      now = now.add(const Duration(minutes: 1));
      await edit(tester, pills);
      await scrollTo(tester, line);
      expect(tester.widget<Text>(line).data, backOn(Day(2026, 10, 27)));

      await tap(tester, pauseButton);
      expect(tester.widget<Switch>(backOnSwitch).value, isTrue);
      await tap(tester, calendarDay(30));
      await tap(tester, ok);
      expect(
        routines.pauseOf(pills.id, deviceWallClock)?.backOn,
        Day(2026, 10, 30),
      );
      await scrollTo(tester, line);
      expect(tester.widget<Text>(line).data, backOn(Day(2026, 10, 30)));
    });

    testWidgets('Unpause ends the pause at once', (tester) async {
      final pills = routines.create('pills', daily());
      routines.pause(pills.id, deviceWallClock);
      now = now.add(const Duration(minutes: 1));
      await edit(tester, pills);
      await scrollTo(tester, unpause);
      await tap(tester, unpause);

      expect(routines.pauseOf(pills.id, deviceWallClock), isNull);
      expect(line, findsNothing);
      expect(unpause, findsNothing);
      expect(pauseButton, findsOneWidget);
    });

    testWidgets('a pause set elsewhere shows while the editor is open', (
      tester,
    ) async {
      final pills = routines.create('pills', daily());
      await edit(tester, pills);
      await scrollTo(tester, panel);
      routines.pause(pills.id, deviceWallClock);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(line).data, en.routinePaused);
    });

    testWidgets('the next Occurrences leave out what lies in the pause, and '
        'follow Pause… and Unpause (obf-1378)', (tester) async {
      final pills = routines.create('pills', daily());
      await edit(tester, pills);
      await scrollTo(tester, panel);
      expect(find.text(next(25)), findsOneWidget);

      await tap(tester, pauseButton);
      await tap(tester, calendarDay(27));
      await tap(tester, ok);
      // This morning's began before the pause.
      expect(find.text(next(24)), findsOneWidget);
      expect(find.text(next(25)), findsNothing);
      expect(find.text(next(27)), findsOneWidget);

      now = now.add(const Duration(minutes: 1));
      await scrollTo(tester, unpause);
      await tap(tester, unpause);
      expect(find.text(next(25)), findsOneWidget);
      expect(find.text(next(27)), findsNothing);
    });

    testWidgets('paused until Unpause it previews none, and it still comes '
        'up (obf-1378)', (tester) async {
      final walk = routines.create(
        'walk',
        Schedule(
          start: Day(2026, 10, 25),
          times: [ClockTime(8, 0)],
          rule: Recurrence.parse('FREQ=DAILY'),
        ),
      );
      routines.pause(walk.id, deviceWallClock);
      await edit(tester, walk);
      await scrollTo(tester, panel);
      for (final day in [25, 26, 27]) {
        expect(find.text(next(day)), findsNothing, reason: 'day $day');
      }
      expect(find.text(en.neverDue), findsNothing);
    });

    testWidgets('a Reminder has no Pause…', (tester) async {
      final call = routines.create(
        'call mum',
        Schedule(start: Day(2026, 10, 25), times: [ClockTime(10, 0)]),
      );
      expect(call.isReminder, isTrue);
      await edit(tester, call);
      // Past where the panel would be: the Heads-ups follow it.
      await scrollTo(tester, find.byKey(const ValueKey('headsUps')));
      expect(panel, findsNothing);
      expect(pauseButton, findsNothing);
    });
  });

  group('All Routines and Reminders', () {
    Future<void> show(WidgetTester tester) async {
      final lock = AppLock(store: store);
      addTearDown(lock.dispose);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: LockScope(
            lock: lock,
            child: AllRoutinesScreen(notes: notes, places: Places(store)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets("a paused Routine's row shows its line, one that runs none", (
      tester,
    ) async {
      final pills = routines.create('pills', daily());
      final water = routines.create('water plants', daily());
      final walk = routines.create('walk', daily());
      routines.pause(pills.id, deviceWallClock, backOn: Day(2026, 11, 2));
      routines.pause(water.id, deviceWallClock);
      await show(tester);

      Finder inRow(Routine r, String text) => find.descendant(
        of: find.byKey(ValueKey('routine-${r.id}')),
        matching: find.text(text),
      );
      expect(inRow(pills, backOn(Day(2026, 11, 2))), findsOneWidget);
      expect(inRow(water, en.routinePaused), findsOneWidget);
      expect(inRow(walk, en.routinePaused), findsNothing);

      // Unpaused elsewhere, the line goes.
      now = now.add(const Duration(minutes: 1));
      routines.unpause(water.id, deviceWallClock);
      await tester.pumpAndSettle();
      expect(inRow(water, en.routinePaused), findsNothing);
    });
  });

  group("the Note's card", () {
    testWidgets('shows the line of its paused Routine', (tester) async {
      final note = notes.capture('pills').id;
      final pills = routines.spawn(note, daily());
      routines.pause(pills.id, deviceWallClock, backOn: Day(2026, 11, 2));
      await tester.pumpWidget(
        OldBrainFixApp(store: store, alarms: FakeAlarms()),
      );
      await tester.pumpAndSettle();
      await swipeToAreas(tester);
      await tester.tap(find.byTooltip('All Notes'));
      await tester.pumpAndSettle();

      final paused = find.byKey(ValueKey('card-paused-${pills.id}'));
      expect(paused, findsOneWidget);
      expect(
        find.descendant(
          of: paused,
          matching: find.text(backOn(Day(2026, 11, 2))),
        ),
        findsOneWidget,
      );
      // Today's 08:00 began before the pause at 09:00 and stays to tick
      // (ADR 0091); the paused days after it bring none.
      expect(
        find.byWidgetPredicate(
          (widget) => switch (widget.key) {
            ValueKey<String>(:final value) => value.startsWith(
              'card-occurrence-${pills.id}@',
            ),
            _ => false,
          },
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('card-occurrence-${pills.id}@2026-10-24T08:00')),
        findsOneWidget,
      );
    });
  });
}
