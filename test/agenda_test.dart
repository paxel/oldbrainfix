import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/look.dart';
import 'package:oldbrainfix/src/note_card.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/routine_editor_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'chips.dart';
import 'editor_actions.dart';
import 'held_ticks.dart';
import 'open_capture.dart';
import 'reveal.dart';
import 'open_settings.dart';

void main() {
  late Store store;
  late Notes notes;
  late Routines routines;
  // 09:00 on Saturday, 24 October 2026, on the test machine's clock.
  var now = DateTime(2026, 10, 24, 9);
  final today = Day(2026, 10, 24);
  final tomorrow = Day(2026, 10, 25);

  setUp(() {
    now = DateTime(2026, 10, 24, 9);
    store = Store.inMemory(clock: () => now)..starterSetOffered = true;
    // Every group of the editor's bar open, as left (obf-1239).
    openEditorGroups(store);
    notes = Notes(store);
    routines = Routines(store);
  });
  tearDown(() => store.close());

  ClockTime at(int hour, [int minute = 0]) => ClockTime(hour, minute);

  Schedule daily(List<ClockTime> times) => Schedule(
    start: Day(2026, 10, 1),
    times: times,
    rule: Recurrence.parse('FREQ=DAILY'),
  );

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Opens the Routine of the Agenda row [row] through its menu's Edit
  /// schedule, as a tap on the row opens its Note (#270).
  Future<void> editSchedule(WidgetTester tester, Finder row) async {
    await tester.longPress(row);
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const ValueKey('row-schedule')));
  }

  /// A phone-tall page at the test's width: the title's own line under
  /// the bar's buttons leaves the default 600 too short for an editor.
  void tall(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(2400, 3600)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  /// The Agenda's rows from top to bottom as "time text", with [x] when
  /// Done.
  List<String> agendaRows(WidgetTester tester) => [
    for (final box in tester.widgetList<Checkbox>(find.byType(Checkbox)))
      () {
        final row = find.ancestor(
          of: find.byWidget(box),
          matching: find.byType(Row),
        );
        final texts = tester
            .widgetList<Text>(
              find.descendant(of: row.first, matching: find.byType(Text)),
            )
            .map((t) => t.data)
            .join(' ');
        return '${box.value == true ? '[x] ' : ''}$texts';
      }(),
  ];

  /// Whether [text] is drawn faded, as tomorrow is.
  bool dimmed(WidgetTester tester, String text) => tester
      .widgetList<Opacity>(
        find.ancestor(of: find.text(text), matching: find.byType(Opacity)),
      )
      .any((o) => o.opacity == AgendaScreen.tomorrowOpacity);

  group('the Agenda', () {
    testWidgets('is the home screen, its one floating button the "+" that '
        'makes Reminders, Routines and Sessions (obf-1304), capture being '
        'the Dashboard\'s (obf-1277), and no folder in the top bar '
        '(obf-1279)', (tester) async {
      await start(tester);
      expect(find.byType(AgendaScreen), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsOneWidget);
      expect(find.byKey(const ValueKey('agenda-plus')), findsOneWidget);
      expect(find.byTooltip('Capture a Note'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byIcon(Icons.folder_outlined),
        ),
        findsNothing,
      );
      expect(
        find.text('Nothing due today. Capture a thought from the Dashboard.'),
        findsOneWidget,
      );
      // Only today tells how to capture; tomorrow and every later day
      // with nothing due say "Nothing planned".
      expect(find.text('Nothing due tomorrow.'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Nothing planned').first).dy,
        greaterThan(tester.getTopLeft(find.text('Tomorrow')).dy),
      );
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.bottomNavigationBar, isNull);
      expect(scaffold.bottomSheet, isNull);
    });

    testWidgets('its first heading sits as close under the bar with a status '
        'bar as without one: the bar took its height (obf-1318)', (
      tester,
    ) async {
      Future<double> gap(double status) async {
        tester.view
          ..physicalSize = const Size(1080, 2340)
          ..devicePixelRatio = 3
          ..padding = FakeViewPadding(top: status * 3)
          ..viewPadding = FakeViewPadding(top: status * 3);
        await start(tester);
        final bar = find.descendant(
          of: find.byType(AgendaScreen),
          matching: find.byType(AppBar),
        );
        final gap =
            tester.getTopLeft(find.text('Today')).dy -
            tester.getBottomLeft(bar).dy;
        await tester.pumpWidget(const SizedBox());
        return gap;
      }

      addTearDown(tester.view.reset);
      final without = await gap(0);
      expect(await gap(24), without);
    });

    testWidgets('its bar says "Agenda", the brain and "Old Brain Fix" being '
        'the Dashboard\'s (obf-1308)', (tester) async {
      await start(tester);
      final bar = find.byType(AppBar);
      expect(
        find.descendant(of: bar, matching: find.text('Agenda')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: bar, matching: find.byKey(const ValueKey('brain'))),
        findsNothing,
      );
      expect(
        find.descendant(of: bar, matching: find.text('Old Brain Fix')),
        findsNothing,
      );
    });

    testWidgets('today all-day first, then by time; a gap; tomorrow dimmed', (
      tester,
    ) async {
      routines.create('pills', daily([at(20), at(8)]));
      routines.create('tidy up', daily([]));
      routines.create('dentist', Schedule(start: tomorrow, times: [at(10)]));
      routines.create('call Mum', Schedule(start: today, times: [at(12)]));
      await start(tester);

      expect(agendaRows(tester).take(8), [
        'All day tidy up',
        '08:00 pills',
        '12:00 call Mum',
        '20:00 pills',
        'All day tidy up',
        '08:00 pills',
        '10:00 dentist',
        '20:00 pills',
      ]);
      expect(find.text('Today'), findsOneWidget);
      expect(dimmed(tester, 'Tomorrow'), isTrue);
      expect(dimmed(tester, 'dentist'), isTrue);
      expect(dimmed(tester, 'call Mum'), isFalse);
      final todayEnd = tester.getRect(find.text('20:00').first).bottom;
      final tomorrowStart = tester.getRect(find.text('Tomorrow')).top;
      expect(tomorrowStart - todayEnd, greaterThan(32));
    });

    /// Starts on a page tall enough for the whole week to be built.
    Future<void> startTall(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await start(tester);
    }

    /// The heading texts from top to bottom.
    List<String> headings(WidgetTester tester, List<String> texts) {
      final found = [
        for (final text in texts)
          if (find.text(text).evaluate().isNotEmpty) text,
      ];
      found.sort(
        (a, b) => tester
            .getTopLeft(find.text(a))
            .dy
            .compareTo(tester.getTopLeft(find.text(b)).dy),
      );
      return found;
    }

    testWidgets('tomorrow stands as far under today as each later day '
        'under the one before (obf-1137)', (tester) async {
      routines.create('pills', daily([at(20)]));
      await startTall(tester);

      /// The dimmed block of [day], its heading and rows.
      Rect block(String day) => tester.getRect(
        find.ancestor(of: find.text(day), matching: find.byType(Opacity)).first,
      );
      final todayEnd = tester
          .getRect(
            find
                .ancestor(
                  of: find.text('20:00').first,
                  matching: find.byWidgetPredicate(
                    (w) => '${w.key}'.contains("'row-"),
                  ),
                )
                .first,
          )
          .bottom;
      final tomorrow = block('Tomorrow');
      // Folded at first, with its count (obf-1305).
      final after = block('Monday, 26 Oct · 1');
      expect(after.top - tomorrow.bottom, 16);
      expect(tomorrow.top - todayEnd, after.top - tomorrow.bottom);
    });

    testWidgets('a week: days three to seven under weekday and date, dimmed, '
        'across a month end', (tester) async {
      // 12:00 on Wednesday, 28 October 2026.
      now = DateTime(2026, 10, 28, 12);
      routines.create('dentist', Schedule(start: Day(2026, 11, 2)));
      routines.create(
        'bins',
        Schedule(start: Day(2026, 10, 30), times: [at(7)]),
      );
      await startTall(tester);

      // The days after tomorrow start folded, each with its count
      // (obf-1305); a tap on its heading unfolds it.
      const folded = [
        'Friday, 30 Oct · 1',
        'Saturday, 31 Oct · 0',
        'Sunday, 1 Nov · 0',
        'Monday, 2 Nov · 1',
        'Tuesday, 3 Nov · 0',
      ];
      expect(headings(tester, ['Today', 'Tomorrow', ...folded]), [
        'Today',
        'Tomorrow',
        ...folded,
      ]);
      expect(find.text('bins'), findsNothing);
      expect(find.text('Nothing planned'), findsOneWidget);
      for (final day in folded) {
        await tap(tester, find.text(day));
      }

      const week = [
        'Today',
        'Tomorrow',
        'Friday, 30 Oct',
        'Saturday, 31 Oct',
        'Sunday, 1 Nov',
        'Monday, 2 Nov',
        'Tuesday, 3 Nov',
      ];
      expect(headings(tester, week), week);
      for (final day in week.skip(1)) {
        expect(dimmed(tester, day), isTrue, reason: day);
      }
      expect(dimmed(tester, 'Today'), isFalse);
      expect(agendaRows(tester), ['07:00 bins', 'All day dentist']);
      expect(dimmed(tester, 'bins'), isTrue);
      expect(dimmed(tester, 'dentist'), isTrue);
      // Each empty day from tomorrow on says so, dimmed.
      expect(find.text('Nothing planned'), findsNWidgets(4));
      expect(dimmed(tester, 'Nothing planned'), isTrue);
      final bins = tester.getTopLeft(find.text('bins')).dy;
      expect(bins, greaterThan(tester.getTopLeft(find.text(week[2])).dy));
      expect(bins, lessThan(tester.getTopLeft(find.text(week[3])).dy));
      final dentist = tester.getTopLeft(find.text('dentist')).dy;
      expect(dentist, greaterThan(tester.getTopLeft(find.text(week[5])).dy));
      expect(dentist, lessThan(tester.getTopLeft(find.text(week[6])).dy));
    });

    testWidgets('rows are tighter than in 0.3.1, their boxes and ⋮ still '
        '40 dp (#208)', (tester) async {
      routines.create('pills', daily([at(8)]));
      routines.create('call Mum', daily([at(12)]));
      await start(tester);
      Finder card(String text) => find
          .ancestor(of: find.text(text), matching: find.byType(Embossed))
          .first;
      // 0.3.1: 56 high, 68 from one row's top to the next's.
      expect(tester.getSize(card('pills')).height, lessThanOrEqualTo(48));
      expect(
        tester.getTopLeft(card('call Mum')).dy -
            tester.getTopLeft(card('pills')).dy,
        lessThanOrEqualTo(54),
      );
      final box = tester.getSize(find.byType(Checkbox).first);
      expect(box.width, greaterThanOrEqualTo(40));
      expect(box.height, greaterThanOrEqualTo(40));
      final menu = tester.getSize(find.byTooltip('More').first);
      expect(menu.height, greaterThanOrEqualTo(40));
    });

    testWidgets('a day after tomorrow is checked off today', (tester) async {
      final dentist = routines.create(
        'dentist',
        Schedule(start: Day(2026, 10, 27)),
      );
      await startTall(tester);
      // Folded at first (obf-1305): its row shows once it is unfolded.
      expect(find.byType(Checkbox), findsNothing);
      await tap(tester, find.text('Tuesday, 27 Oct · 1'));
      await tap(tester, find.byType(Checkbox));
      expect(agendaRows(tester), ['[x] All day dentist']);
      expect(
        routines.byId(dentist.id)?.doneAt(Occurrence(Day(2026, 10, 27))),
        now.toUtc(),
      );
    });

    testWidgets('a tap on a day\'s heading folds or unfolds it, kept until '
        'the app is closed (obf-1305)', (tester) async {
      routines.create('pills', daily([at(20)]));
      await startTall(tester);
      // Today and tomorrow unfolded; the day after folded, with its count.
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Tomorrow'), findsOneWidget);
      expect(find.text('Monday, 26 Oct · 1'), findsOneWidget);
      expect(find.text('20:00'), findsNWidgets(2));
      // A button that says whether it is unfolded.
      expect(
        tester.getSemantics(find.text('Today')),
        isSemantics(
          label: 'Today',
          isButton: true,
          hasExpandedState: true,
          isExpanded: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.text('Monday, 26 Oct · 1')),
        isSemantics(
          label: 'Monday, 26 Oct · 1',
          isButton: true,
          hasExpandedState: true,
          isExpanded: false,
          hasTapAction: true,
        ),
      );

      await tap(tester, find.text('Today'));
      expect(find.text('Today · 1'), findsOneWidget);
      expect(find.text('20:00'), findsOneWidget);
      await tap(tester, find.text('Monday, 26 Oct · 1'));
      expect(find.text('Monday, 26 Oct'), findsOneWidget);
      expect(find.text('20:00'), findsNWidgets(2));

      // A change read again keeps the folds.
      routines.create('call Mum', daily([at(12)]));
      await tester.pumpAndSettle();
      expect(find.text('Today · 2'), findsOneWidget);
      expect(find.text('Monday, 26 Oct'), findsOneWidget);

      // A new start folds as at first.
      await tester.pumpWidget(const SizedBox());
      await start(tester);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Monday, 26 Oct · 2'), findsOneWidget);
    });

    testWidgets('the week in German', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('de')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      now = DateTime(2026, 10, 28, 12);
      await startTall(tester);
      // The days after tomorrow folded, with their counts (obf-1305).
      const week = [
        'Heute',
        'Morgen',
        'Freitag, 30. Okt. · 0',
        'Samstag, 31. Okt. · 0',
        'Sonntag, 1. Nov. · 0',
        'Montag, 2. Nov. · 0',
        'Dienstag, 3. Nov. · 0',
      ];
      expect(headings(tester, week), week);
      expect(find.text('Nichts geplant'), findsOneWidget);
    });

    testWidgets('each time of day is checked off on its own', (tester) async {
      final pills = routines.create('pills', daily([at(8), at(14)]));
      await start(tester);
      await tap(tester, find.byType(Checkbox).first);
      expect(agendaRows(tester).take(2), ['[x] 08:00 pills', '14:00 pills']);
      expect(
        routines.byId(pills.id)?.doneAt(Occurrence(today, at(8))),
        isNotNull,
      );
      expect(
        routines.byId(pills.id)?.doneAt(Occurrence(today, at(14))),
        isNull,
      );
      // Unchecking takes it back.
      await tap(tester, find.byType(Checkbox).first);
      expect(agendaRows(tester).first, '08:00 pills');
    });

    testWidgets('a box ticks and its row strikes in the frame after the tap, '
        'saved after that frame (#338); a box tapped while one waits is '
        'saved too, two quick taps end as the second left it, and a failed '
        'save shows it open again and says so', (tester) async {
      final pills = routines.create('pills', daily([at(8), at(14)]));
      DateTime? doneAt(int hour) =>
          routines.byId(pills.id)?.doneAt(Occurrence(today, at(hour)));
      // Whether the row of the [i]th box draws a text struck through.
      bool struck(int i) => tester
          .widgetList<Text>(
            find.descendant(
              of: find
                  .ancestor(
                    of: find.byType(Checkbox).at(i),
                    matching: find.byType(Row),
                  )
                  .first,
              matching: find.byType(Text),
            ),
          )
          .any(
            (t) =>
                t.style?.decoration?.contains(TextDecoration.lineThrough) ??
                false,
          );
      await start(tester);
      final ticks = HeldTicks();

      await tester.tap(find.byType(Checkbox).first);
      await tester.pump();
      expect(agendaRows(tester).first, '[x] 08:00 pills');
      expect(struck(0), isTrue);
      expect(doneAt(8), isNull);

      await tester.tap(find.byType(Checkbox).at(1));
      await tester.pump();
      await tester.tap(find.byType(Checkbox).first);
      await tester.pump();
      expect(agendaRows(tester).take(2), ['08:00 pills', '[x] 14:00 pills']);
      expect(struck(0), isFalse);
      await ticks.release(tester);
      expect(doneAt(8), isNull);
      expect(doneAt(14), isNotNull);
      expect(agendaRows(tester).take(2), ['08:00 pills', '[x] 14:00 pills']);

      ticks.failWith(Exception('disk full'));
      await tester.tap(find.byType(Checkbox).first);
      await tester.pump();
      expect(agendaRows(tester).first, '[x] 08:00 pills');
      await ticks.release(tester);
      expect(agendaRows(tester).first, '08:00 pills');
      expect(doneAt(8), isNull);
      expect(find.text('A tick could not be saved.'), findsOneWidget);
    });

    testWidgets('with checked items hidden, a Done Occurrence leaves the '
        'Agenda; off, it strikes through (#217)', (tester) async {
      store.agendaHidesChecked = true;
      final pills = routines.create('pills', daily([at(8), at(14)]));
      routines.create(
        'weekly report',
        Schedule(start: tomorrow, rule: Recurrence.parse('FREQ=WEEKLY')),
      );
      routines.markDone(pills.id, Occurrence(tomorrow, at(8)));
      await start(tester);
      // Tomorrow's checked off already is gone too.
      expect(agendaRows(tester).take(4), [
        '08:00 pills',
        '14:00 pills',
        'All day weekly report',
        '14:00 pills',
      ]);
      await tap(tester, find.byType(Checkbox).first);
      expect(agendaRows(tester).take(3), [
        '14:00 pills',
        'All day weekly report',
        '14:00 pills',
      ]);
      expect(
        routines.byId(pills.id)?.doneAt(Occurrence(today, at(8))),
        isNotNull,
      );
      // Everything of today checked off: the day says so.
      await tap(tester, find.byType(Checkbox).first);
      expect(
        find.text('Nothing due today. Capture a thought from the Dashboard.'),
        findsOneWidget,
      );
      store.agendaHidesChecked = false;
      routines.markDone(pills.id, Occurrence(tomorrow, at(14)));
      await tester.pumpAndSettle();
      expect(agendaRows(tester).take(5), [
        '[x] 08:00 pills',
        '[x] 14:00 pills',
        'All day weekly report',
        '[x] 08:00 pills',
        '[x] 14:00 pills',
      ]);
    });

    testWidgets('moves on to the new day at midnight while open', (
      tester,
    ) async {
      now = DateTime(2026, 10, 24, 23, 59);
      routines.create('dentist', Schedule(start: tomorrow, times: [at(10)]));
      await start(tester);
      expect(dimmed(tester, 'dentist'), isTrue);

      now = DateTime(2026, 10, 25, 0, 0, 30);
      await tester.pump(const Duration(minutes: 1, seconds: 1));
      expect(dimmed(tester, 'dentist'), isFalse);
      expect(find.text('Nothing planned'), findsWidgets);
    });

    testWidgets('tomorrow is checked off today, and stays where it is', (
      tester,
    ) async {
      final report = routines.create(
        'weekly report',
        Schedule(start: tomorrow, rule: Recurrence.parse('FREQ=WEEKLY')),
      );
      await start(tester);
      await tap(tester, find.byType(Checkbox));
      expect(agendaRows(tester), ['[x] All day weekly report']);
      expect(
        routines.byId(report.id)?.doneAt(Occurrence(tomorrow)),
        now.toUtc(),
      );
      expect(routines.byId(report.id)?.schedule.next(tomorrow, 2), [
        Occurrence(tomorrow),
        Occurrence(Day(2026, 11, 1)),
      ]);
    });
  });

  group('spawning', () {
    testWidgets('a captured Note\'s card offers a Reminder; it leaves '
        'Unsorted and shows on the Agenda', (tester) async {
      await start(tester);
      await openTextCapture(tester);
      await tester.enterText(find.byType(TextField), 'call the plumber');
      await saveCapture(tester);

      expect(find.text('Just captured'), findsOneWidget);
      expect(find.byType(NoteCard), findsOneWidget);
      await tap(tester, find.byTooltip('Routine, Reminder, Frog or Session'));
      expect(find.byType(BottomSheet), findsNothing);
      await tap(tester, find.text('Remind me…'));

      expect(find.byType(RoutineEditorScreen), findsOneWidget);
      expect(find.text('New Reminder'), findsOneWidget);
      expect(
        find.text('call the plumber'),
        findsOneWidget,
        reason: 'back-link',
      );
      // Once, at the next full hour.
      await tap(tester, find.text('Save'));

      final note = notes.all().single;
      expect(note.isUnsorted, isFalse);
      final reminder = routines.ofNote(note.id).single;
      expect(reminder.isReminder, isTrue);
      expect(reminder.schedule.on(today), [Occurrence(today, at(10))]);
      expect(agendaRows(tester), ['10:00 call the plumber']);
      expect(find.text('Unsorted'), findsNothing, reason: 'nor on its card');
      await tester.longPress(find.text('call the plumber').first);
      await tester.pumpAndSettle();
      expect(find.text('Not filed'), findsOneWidget);
    });

    testWidgets('the captured card stays through a dialog, not a return', (
      tester,
    ) async {
      await start(tester);
      await openTextCapture(tester);
      await tester.enterText(find.byType(TextField), 'milk');
      await saveCapture(tester);
      final binding = tester.binding;
      // A system dialog or the notification shade over the app.
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Just captured'), findsOneWidget);
      // The app left for the background and came back.
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(find.text('Just captured'), findsNothing);
      expect(find.byType(NoteCard), findsNothing);
    });

    testWidgets('a Note spawns several from its editor, each linking back', (
      tester,
    ) async {
      final dentist = notes.capture('dentist');
      tall(tester);
      await start(tester);
      await swipeToAreas(tester);
      await tap(tester, find.byTooltip('All Notes'));
      await tester.longPress(find.text('dentist'));
      await tester.pumpAndSettle();

      await revealInEditor(tester, find.byKey(const ValueKey('badge-add')));
      await tap(tester, find.byKey(const ValueKey('badge-add')));
      await tap(tester, find.byKey(const ValueKey('spawn-remind')));
      await tap(tester, find.text('Save'));
      await tap(tester, find.byKey(const ValueKey('badge-add')));
      await tap(tester, find.byKey(const ValueKey('spawn-remind')));
      // It starts as a Reminder; Every … makes it a Routine (#344).
      await tester.ensureVisible(find.text('Every …'));
      await tap(tester, find.text('Every …'));
      expect(find.text('New Routine'), findsOneWidget);
      await tap(tester, find.text('Save'));

      expect(find.byType(NoteEditorScreen), findsOneWidget);
      // The Routine keeps the Reminder's time it started with (#344).
      await revealInEditor(tester, find.text('Every day · 10:00'));
      expect(find.text('Every day · 10:00'), findsOneWidget);
      expect(find.textContaining('Once, '), findsOneWidget);
      final spawned = routines.ofNote(dentist.id);
      expect(spawned, hasLength(2));
      expect(spawned.where((r) => r.isReminder), hasLength(1));

      await tap(tester, find.text('Every day · 10:00'));
      expect(find.text('From the Note'), findsOneWidget);
      await tap(tester, find.text('dentist'));
      expect(find.byType(NoteEditorScreen), findsOneWidget);
    });

    testWidgets('a browser card offers a Routine from a menu at the finger: '
        'Remind me… switched to repeating (#344)', (tester) async {
      notes.capture('water the plants');
      await start(tester);
      await swipeToAreas(tester);
      await tap(tester, find.byTooltip('All Notes'));
      await tap(tester, find.byTooltip('Routine, Reminder, Frog or Session'));
      expect(find.byType(BottomSheet), findsNothing);
      await tap(tester, find.text('Remind me…').last);
      expect(find.text('New Reminder'), findsOneWidget);
      await tester.ensureVisible(find.text('Every …'));
      await tap(tester, find.text('Every …'));
      expect(find.text('New Routine'), findsOneWidget);
      await tap(tester, find.text('Save'));
      final routine = routines.all().single;
      expect(routine.isReminder, isFalse);
      // The time the Reminder started with is kept.
      expect(routine.schedule.times, [at(10)]);
      expect(notes.all().single.isUnsorted, isFalse);
    });

    testWidgets('Remind me… switched to repeating and back to Once keeps '
        'its day and time (#344)', (tester) async {
      notes.capture('water the plants');
      await start(tester);
      await swipeToAreas(tester);
      await tap(tester, find.byTooltip('All Notes'));
      await tap(tester, find.byTooltip('Routine, Reminder, Frog or Session'));
      await tap(tester, find.text('Remind me…').last);
      await tester.ensureVisible(find.text('Every …'));
      await tap(tester, find.text('Every …'));
      expect(find.text('New Routine'), findsOneWidget);
      // Switching scrolled the list, and ensureVisible only sets where it
      // goes: lay it out there before tapping.
      await tester.ensureVisible(find.text('Once'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Once'));
      expect(find.text('New Reminder'), findsOneWidget);
      await tap(tester, find.text('Save'));
      final reminder = routines.all().single;
      expect(reminder.isReminder, isTrue);
      expect(reminder.schedule.on(today), [Occurrence(today, at(10))]);
    });

    testWidgets('a Routine made directly makes its Note, not Unsorted', (
      tester,
    ) async {
      await start(tester);
      // On All Routines and Reminders, not the Agenda's bar (obf-1185).
      await tap(tester, find.byKey(const ValueKey('allRoutines')));
      await tap(tester, find.byTooltip('New Routine or Reminder'));
      expect(
        tester
            .widget<TextButton>(
              find.ancestor(
                of: find.text('Save'),
                matching: find.byType(TextButton),
              ),
            )
            .onPressed,
        isNull,
        reason: 'nothing typed yet',
      );
      await tester.enterText(find.byType(TextField).first, 'pills');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Save'));

      final note = notes.all().single;
      expect(note.text, 'pills');
      expect(note.isUnsorted, isFalse);
      expect(routines.note(routines.all().single)?.id, note.id);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(agendaRows(tester).take(2), ['All day pills', 'All day pills']);
    });
  });

  group('schedule editor', () {
    Future<void> openNew(WidgetTester tester) async {
      tall(tester);
      await start(tester);
      await tap(tester, find.byKey(const ValueKey('allRoutines')));
      await tap(tester, find.byTooltip('New Routine or Reminder'));
      await tester.enterText(find.byType(TextField).first, 'pills');
      await tester.pumpAndSettle();
    }

    testWidgets('every N weeks, and several times a day', (tester) async {
      await openNew(tester);
      await reveal(tester, find.byTooltip('More'));
      await tap(tester, find.byTooltip('More'));
      final weeks = find.descendant(
        of: find.byKey(const ValueKey('everyUnit')),
        matching: find.text('weeks'),
      );
      await reveal(tester, weeks);
      await tap(tester, weeks);
      // A new Routine starts All day; the picker opens at the current
      // time, 09:25 here.
      now = DateTime(2026, 10, 24, 9, 25);
      expect(find.text('All day'), findsOneWidget);
      await reveal(tester, find.text('Add a time'));
      await tap(tester, find.text('Add a time'));
      await tap(tester, find.text('OK'));
      expect(find.text('All day'), findsNothing);
      await tap(tester, find.text('Save'));

      final schedule = routines.all().single.schedule;
      expect(schedule.rule?.format(), 'FREQ=WEEKLY;INTERVAL=2');
      expect(schedule.times, [ClockTime(9, 25)]);
      expect(schedule.start, today);
    });

    testWidgets('its short choices are a wrapping row of choice chips', (
      tester,
    ) async {
      await openNew(tester);
      expect(find.byType(SegmentedButton<bool>), findsNothing);
      expect(find.byType(SegmentedButton<RepeatKind>), findsNothing);
      expect(find.byType(RadioListTile<bool>), findsNothing);
      expect(find.byType(RadioListTile<RepeatKind>), findsNothing);
      expect(chipLabels(tester, find.byType(ChoiceChips<bool>)), [
        'Simple',
        'Advanced',
      ]);
      expect(pickedChip(tester, find.byType(ChoiceChips<bool>)), 'Simple');
      expect(chipLabels(tester, find.byType(ChoiceChips<RepeatKind>)), [
        'Once',
        'Every …',
        'Weekdays',
        'Monthly on a day',
        'Monthly on a weekday',
      ]);
      // A row: the second chip stands beside the first.
      final first = tester.getTopLeft(chip('Once'));
      final second = tester.getTopLeft(chip('Every …'));
      expect(second.dy, first.dy);
      expect(second.dx, greaterThan(first.dx));

      await tap(tester, chip('Weekdays'));
      await tester.ensureVisible(find.text('Save'));
      await tap(tester, find.text('Save'));
      expect(
        routines.all().single.schedule.rule?.format(),
        'FREQ=WEEKLY;BYDAY=SA',
      );
    });

    testWidgets('chosen weekdays', (tester) async {
      await openNew(tester);
      await tap(tester, find.text('Weekdays'));
      // Saturday, the start's weekday, comes ticked; add Monday.
      await tester.ensureVisible(find.text('Mon'));
      await tap(tester, find.text('Mon'));
      await tap(tester, find.text('Save'));
      expect(
        routines.all().single.schedule.rule?.format(),
        'FREQ=WEEKLY;BYDAY=MO,SA',
      );
    });

    testWidgets('the advanced mode takes an RRULE and shows what comes', (
      tester,
    ) async {
      await openNew(tester);
      await tap(tester, find.text('Advanced'));
      expect(find.text('FREQ=DAILY'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField).last,
        'FREQ=DAILY;BYSETPOS=1',
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Not a rule this app understands: BYSETPOS'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextButton>(
              find.ancestor(
                of: find.text('Save'),
                matching: find.byType(TextButton),
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byType(TextField).last,
        'FREQ=MONTHLY;BYDAY=1MO,-1FR',
      );
      await tester.pumpAndSettle();
      expect(find.text('Mon, 11/2/2026  All day'), findsOneWidget);
      await tap(tester, find.text('Save'));

      final routine = routines.all().single;
      expect(routine.schedule.rule?.format(), 'FREQ=MONTHLY;BYDAY=1MO,-1FR');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await swipeToAreas(tester);
      await tap(tester, find.byTooltip('All Notes'));
      await tester.longPress(find.text('pills'));
      await tester.pumpAndSettle();
      await tap(
        tester,
        find.text('Rule: FREQ=MONTHLY;BYDAY=1MO,-1FR · All day'),
      );
      // A rule the simple editor cannot show opens in the advanced mode.
      expect(find.text('FREQ=MONTHLY;BYDAY=1MO,-1FR'), findsOneWidget);
    });

    testWidgets('monthly on the last Friday, and it reopens as built', (
      tester,
    ) async {
      await openNew(tester);
      await tap(tester, find.text('Monthly on a weekday'));
      // Saturday the 24th is the month's fourth Saturday.
      await reveal(tester, find.text('Last'));
      await tap(tester, find.text('Last'));
      await reveal(tester, find.text('Friday'));
      await tap(tester, find.text('Friday'));
      await tester.ensureVisible(find.text('Save'));
      await tap(tester, find.text('Save'));
      expect(
        routines.all().single.schedule.rule?.format(),
        'FREQ=MONTHLY;BYDAY=-1FR',
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      await swipeToAreas(tester);
      await tap(tester, find.byTooltip('All Notes'));
      await tester.longPress(find.text('pills'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Every month on the last Friday · All day'));
      // In the simple editor, as it was built.
      expect(find.text('FREQ=MONTHLY;BYDAY=-1FR'), findsNothing);
      bool picked(String text) => chipPicked(tester, text);

      expect(picked('Monthly on a weekday'), isTrue);
      await reveal(tester, find.text('Friday'));
      expect(picked('Last'), isTrue);
      expect(picked('Friday'), isTrue);
    });

    testWidgets('an end after a number of times', (tester) async {
      await openNew(tester);
      await reveal(tester, find.text('After a number of times'));
      await tap(tester, find.text('After a number of times'));
      await reveal(tester, find.text('How many times'));
      await tap(tester, find.byTooltip('More').last);
      expect(find.text('11'), findsOneWidget);
      await tester.ensureVisible(find.text('Save'));
      await tap(tester, find.text('Save'));
      expect(
        routines.all().single.schedule.rule?.format(),
        'FREQ=DAILY;COUNT=11',
      );
    });

    testWidgets('a Routine is trashed without asking; its Note stays', (
      tester,
    ) async {
      final routine = routines.create('pills', daily([at(8)]));
      await start(tester);
      await editSchedule(tester, find.text('pills').first);
      await tap(tester, find.byTooltip('Delete'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(routines.byId(routine.id)?.isTrashed, isTrue);
      expect(notes.all().single.isUnsorted, isFalse);
      expect(find.byType(Checkbox), findsNothing);
    });

    testWidgets('editor and Agenda fit a phone in German', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.localesTestValue = const [Locale('de')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      routines.create('Tabletten', daily([at(8), at(20)]));
      await start(tester);
      expect(find.text('Morgen'), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('allRoutines')));
      await tap(tester, find.byTooltip('Neue Routine oder Erinnerung'));
      await tap(tester, find.text('Alle …'));
      await tap(tester, find.text('Wochentage'));
      await tap(tester, find.text('Monatlich an einem Wochentag'));
      await reveal(tester, find.text('Nach einer bestimmten Anzahl'));
      await tap(tester, find.text('Nach einer bestimmten Anzahl'));
      expect(tester.takeException(), isNull);
      // Back to the top, where the mode is chosen.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Erweitert'));
      expect(find.text('Wiederholregel (RRULE)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the Agenda loads once per change (#205)', () {
    setUp(() {
      // A Frog makes the first load on a day write its pick, a change of
      // the log the Agenda listens to.
      Frogs(store).spawn(notes.capture('eat the frog').id);
      routines.create('pills', daily([at(10)]));
    });

    testWidgets('on starting', (tester) async {
      AgendaScreen.loads = 0;
      await start(tester);
      expect(find.text('eat the frog'), findsOneWidget);
      expect(AgendaScreen.loads, 1);
    });

    testWidgets('on a check-off', (tester) async {
      await start(tester);
      AgendaScreen.loads = 0;
      await tap(tester, find.byType(Checkbox).first);
      expect(agendaRows(tester).first, startsWith('[x] '));
      expect(AgendaScreen.loads, 1);
    });

    testWidgets('on a sync arrival, however many entries it brings', (
      tester,
    ) async {
      await start(tester);
      AgendaScreen.loads = 0;
      // As a sync applies what came: one batch, and one more write
      // straight after it.
      store.batch(() {
        notes.capture('from the laptop');
        routines.create('stretch', daily([at(11)]));
      });
      routines.create('walk', daily([at(12)]));
      await tester.pumpAndSettle();
      expect(find.text('stretch'), findsWidgets);
      expect(find.text('walk'), findsWidgets);
      expect(AgendaScreen.loads, 1);
    });

    for (final newDay in [false, true]) {
      testWidgets(
        'on a resume${newDay ? ' on a new day, which picks anew' : ''}',
        (tester) async {
          await start(tester);
          AgendaScreen.loads = 0;
          if (newDay) now = now.add(const Duration(days: 1));
          final before = store.currentSeq();
          for (final state in [
            AppLifecycleState.inactive,
            AppLifecycleState.hidden,
            AppLifecycleState.paused,
            AppLifecycleState.hidden,
            AppLifecycleState.inactive,
            AppLifecycleState.resumed,
          ]) {
            tester.binding.handleAppLifecycleStateChanged(state);
          }
          await tester.pumpAndSettle();
          // The new day's pick went into the log as the Agenda read it.
          expect(store.currentSeq() > before, newDay);
          expect(AgendaScreen.loads, 1);
        },
      );
    }
  });
}
