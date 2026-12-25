import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/look.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/missed_summary_card.dart';
import 'package:oldbrainfix/src/routine_editor_screen.dart';
import 'package:oldbrainfix/src/settings_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';
import 'open_settings.dart';

void main() {
  late Store store;
  late Routines routines;
  late FakeAlarms alarms;
  // 09:00 on Saturday, 24 October 2026, on the test machine's clock.
  var now = DateTime(2026, 10, 24, 9);
  final today = Day(2026, 10, 24);

  setUp(() {
    now = DateTime(2026, 10, 24, 9);
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    routines = Routines(store);
    alarms = FakeAlarms();
  });
  tearDown(() => store.close());

  ClockTime at(int hour, [int minute = 0]) => ClockTime(hour, minute);

  Schedule daily(List<ClockTime> times) => Schedule(
    start: Day(2026, 10, 1),
    times: times,
    rule: Recurrence.parse('FREQ=DAILY'),
  );

  /// Makes a Routine as of [made], before its Occurrences were due.
  Routine madeAt(DateTime made, String text, Schedule schedule) {
    final saved = now;
    now = made;
    final routine = routines.create(text, schedule);
    now = saved;
    return routine;
  }

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(OldBrainFixApp(store: store, alarms: alarms));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Opens the Routine of the Agenda row [row] through its menu's Edit
  /// schedule, as a tap on the row opens its Note (#270).
  Future<void> editSchedule(WidgetTester tester, Finder row) async {
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.longPress(row);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('row-schedule')));
    await tester.pumpAndSettle();
  }

  final card = find.byType(MissedSummaryCard);
  Finder inCard(Finder finder) => find.descendant(of: card, matching: finder);

  group('the Missed Summary', () {
    testWidgets('shows on top of the Agenda what was Missed and how often', (
      tester,
    ) async {
      madeAt(DateTime(2026, 10, 21, 6), 'pills\ntwo of them', daily([at(8)]));
      madeAt(
        DateTime(2026, 10, 22, 6),
        'call mum',
        Schedule(start: Day(2026, 10, 23), times: [at(10)]),
      );
      await start(tester);

      expect(card, findsOneWidget);
      expect(inCard(find.text('Missed')), findsOneWidget);
      // 21st, 22nd and 23rd; today's 08:00 still Re-nags.
      expect(inCard(find.text('pills · 3 times')), findsOneWidget);
      expect(inCard(find.text('call mum · once')), findsOneWidget);
      expect(inCard(find.byType(Checkbox)), findsNWidgets(4));
      final cardTop = tester.getTopLeft(card).dy;
      expect(cardTop, lessThan(tester.getTopLeft(find.text('Today')).dy));
    });

    testWidgets('lists the latest few to check off, and how many more', (
      tester,
    ) async {
      madeAt(DateTime(2026, 10, 18, 6), 'pills', daily([at(8)]));
      await start(tester);
      expect(inCard(find.text('pills · 6 times')), findsOneWidget);
      expect(
        inCard(find.byType(Checkbox)),
        findsNWidgets(MissedSummaryCard.shown),
      );
      expect(inCard(find.text('and 3 more')), findsOneWidget);
    });

    testWidgets('stays when the app opens again, until "seen"', (tester) async {
      madeAt(DateTime(2026, 10, 22, 6), 'pills', daily([at(8)]));
      await start(tester);
      expect(card, findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await start(tester);
      expect(card, findsOneWidget, reason: 'opening the app never clears it');

      // A text button with its icon (obf-1104).
      expect(inCard(find.byIcon(Icons.done_all)), findsOneWidget);
      await tap(tester, inCard(find.text('Seen')));
      expect(card, findsNothing);
      expect(store.missedSeen, now.toUtc());
      await tester.pumpWidget(const SizedBox());
      await start(tester);
      expect(card, findsNothing);
    });

    testWidgets('the Catch-up Notification shows it from any page '
        '(obf-1039)', (tester) async {
      madeAt(DateTime(2026, 10, 22, 6), 'pills', daily([at(8)]));
      await start(tester);
      await openDeviceSettings(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);

      // Tapped while the app runs on another page.
      alarms.tapCatchUp();
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsNothing);
      expect(card, findsOneWidget);
    });

    testWidgets('checking one off marks it Done late', (tester) async {
      final pills = madeAt(DateTime(2026, 10, 22, 6), 'pills', daily([at(8)]));
      await start(tester);
      expect(inCard(find.text('pills · 2 times')), findsOneWidget);

      // The latest first: the 23rd.
      await tap(tester, inCard(find.byType(Checkbox)).first);
      expect(
        routines.byId(pills.id)?.doneAt(Occurrence(Day(2026, 10, 23), at(8))),
        now.toUtc(),
      );
      expect(inCard(find.text('pills · once')), findsOneWidget);

      await tap(tester, inCard(find.byType(Checkbox)).first);
      expect(card, findsNothing, reason: 'nothing left Missed');
    });

    testWidgets('takes in what becomes Missed while the Agenda is open', (
      tester,
    ) async {
      madeAt(
        DateTime(2026, 10, 24, 6),
        'pills',
        Schedule(
          start: today,
          times: [at(8)],
          rule: Recurrence.parse('FREQ=DAILY;BYHOUR=8,10'),
        ),
      );
      await start(tester);
      expect(card, findsNothing);

      now = DateTime(2026, 10, 24, 10);
      await tester.pump(const Duration(hours: 1, seconds: 2));
      await tester.pumpAndSettle();
      expect(inCard(find.text('pills · once')), findsOneWidget);
    });

    testWidgets('fits a 320 dp phone in German; the day and time wrap '
        'instead of running off', (tester) async {
      tester.view.physicalSize = const Size(960, 1920);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.localesTestValue = const [Locale('de')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      // In Germany, which writes dates as German does (obf-1377).
      tester.platformDispatcher.localeTestValue = const Locale('de', 'DE');
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
      madeAt(DateTime(2026, 10, 21, 6), 'pills', daily([at(8)]));
      madeAt(
        DateTime(2026, 10, 21, 6),
        'dentist',
        Schedule(start: Day(2026, 10, 22)),
      );
      await start(tester);

      expect(inCard(find.text('Verpasst')), findsOneWidget);
      expect(inCard(find.text('Do., 22.10.2026  Ganztägig')), findsOneWidget);
      expect(inCard(find.text('Fr., 23.10.2026  08:00')), findsOneWidget);
      final right = tester.getTopRight(card).dx;
      for (final row in inCard(find.textContaining('.2026')).evaluate()) {
        expect(
          tester.getTopRight(find.byWidget(row.widget)).dx,
          lessThanOrEqualTo(right),
        );
      }
    });
  });

  group('Re-nag', () {
    testWidgets('the plan hands the interval and its end to the platform', (
      tester,
    ) async {
      final pills = madeAt(DateTime(2026, 10, 24, 6), 'pills', daily([at(8)]));
      store.renagInterval = const Duration(minutes: 15);
      await start(tester);
      final morning = alarms.armed.firstWhere(
        (a) => a.alarm.id == 'occurrence:${pills.id}@2026-10-24T08:00',
      );
      expect(morning.alarm.renag, const Duration(minutes: 15));
      expect(morning.alarm.ends, (
        day: Day(2026, 10, 25),
        time: ClockTime(8, 0),
      ));
      expect(alarms.labels?.catchUpTitle, 'Missed while the phone was off');
      expect(
        alarms.labels?.catchUpMany,
        '{count} alarms were Missed. '
        'Open the app to see them.',
      );
    });

    testWidgets('a Routine sets its own interval in its Ring\'s Re-nag, '
        'the Device\'s default only in Settings', (tester) async {
      final pills = routines.create('pills', daily([at(8)]));
      await start(tester);
      await editSchedule(tester, find.text('pills').first);
      expect(find.byType(RoutineEditorScreen), findsOneWidget);

      // Re-nag lies in the Ring (obf-1257).
      final section = find.byKey(const ValueKey('ring'));
      await tester.scrollUntilVisible(
        section,
        200,
        scrollable: find
            .descendant(
              of: find.byType(RoutineEditorScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tap(tester, section);
      expect(find.text('Rings again every 10 min until Done'), findsOneWidget);

      expect(find.byKey(const ValueKey('renagDevice')), findsNothing);

      await tap(
        tester,
        find.descendant(
          of: find.byKey(const ValueKey('renagThis')),
          matching: find.text('5 min'),
        ),
      );
      expect(find.text('Rings again every 5 min until Done'), findsOneWidget);
      expect(
        routines.byId(pills.id)?.renag,
        isNull,
        reason: 'the Routine changes on Save',
      );

      await tap(tester, find.text('Save'));
      expect(routines.byId(pills.id)?.renag, const Duration(minutes: 5));
      final [armed, ...] = alarms.armed;
      expect(armed.alarm.renag, const Duration(minutes: 5));
    });

    testWidgets('a Routine\'s own interval outside the choices stays chosen, '
        'and the Device default takes over again', (tester) async {
      final pills = routines.create('pills', daily([at(8)]));
      routines.setRenag(pills.id, const Duration(minutes: 20));
      await start(tester);
      await editSchedule(tester, find.text('pills').first);
      // Re-nag lies in the Ring (obf-1257).
      final section = find.byKey(const ValueKey('ring'));
      await tester.scrollUntilVisible(
        section,
        200,
        scrollable: find
            .descendant(
              of: find.byType(RoutineEditorScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tap(tester, section);
      final column = find.byKey(const ValueKey('renagThis'));
      expect(find.byType(DropdownButton<int?>), findsNothing);
      expect(
        find.descendant(of: column, matching: find.byType(ChoiceChip)),
        findsNWidgets(7),
        reason: 'the default, the five choices and 20 min',
      );
      expect(
        find.descendant(of: column, matching: find.text('20 min')),
        findsOneWidget,
      );
      int? chosen() => tester.widget<ChoiceChips<int>>(column).value;
      expect(chosen(), 20);

      await tap(
        tester,
        find.descendant(of: column, matching: find.text('Default (10 min)')),
      );
      expect(find.text('Rings again every 10 min until Done'), findsOneWidget);
      await tap(tester, find.text('Save'));
      expect(routines.byId(pills.id)?.renag, isNull);
    });

    testWidgets('a Device default changed in Settings is armed at once', (
      tester,
    ) async {
      routines.create('pills', daily([at(20)]));
      await start(tester);
      expect(alarms.armed.first.alarm.renag, const Duration(minutes: 10));
      await openSettingsPage(tester, SettingsPage.agenda);
      await tap(
        tester,
        find.descendant(
          of: find.byKey(const ValueKey('renagDevice')),
          matching: find.text('15 min'),
        ),
      );
      expect(store.renagInterval, const Duration(minutes: 15));
      expect(alarms.armed.first.alarm.renag, const Duration(minutes: 15));
    });

    testWidgets('the app arms again on its way to the background', (
      tester,
    ) async {
      routines.create('pills', daily([at(20)]));
      await start(tester);
      store.renagInterval = const Duration(minutes: 30);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pumpAndSettle();
      expect(alarms.armed.first.alarm.renag, const Duration(minutes: 30));
    });

    testWidgets('saving an unchanged schedule keeps what was Missed', (
      tester,
    ) async {
      madeAt(DateTime(2026, 10, 22, 6), 'pills', daily([at(8)]));
      await start(tester);
      // Tomorrow's row, scrolled to the top of the week.
      await editSchedule(tester, find.text('pills').at(1));
      await tap(tester, find.text('Save'));
      // The Agenda's own list, not the PageView around it (#258).
      await tester.scrollUntilVisible(
        card,
        -100,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      expect(inCard(find.text('pills · 2 times')), findsOneWidget);
    });
  });
}
