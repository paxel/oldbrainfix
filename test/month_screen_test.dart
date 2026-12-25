import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/appointments.dart';
import 'package:oldbrainfix/src/calendar_screen.dart';
import 'package:oldbrainfix/src/month_screen.dart';
import 'package:oldbrainfix/src/routine_editor_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_appointments.dart';

/// The month calendar: it opens from the Agenda's calendar icon, marks
/// the days of the Reminders, of the Routines due once a week or rarer
/// and of the appointments, leaves the daily ones out, shows a day
/// tapped in the Agenda's form, and "+" starts a Reminder on that day.
void main() {
  late Store store;
  late FakeAppointments source;

  setUp(() {
    // 09:00 on Saturday, 24 October 2026, on the test machine's clock.
    final now = DateTime(2026, 10, 24, 9);
    store = Store.inMemory(clock: () => now)..starterSetOffered = true;
    source = FakeAppointments(allowed: true);
    store
      ..agendaCalendarOn = true
      ..agendaCalendars = {'1'};
    final routines = Routines(store);
    routines.create(
      'Pills',
      Schedule(
        start: Day(2026, 10, 1),
        times: [ClockTime(8, 0)],
        rule: Recurrence.parse('FREQ=DAILY'),
      ),
    );
    routines.create(
      'Bins',
      Schedule(
        start: Day(2026, 10, 6),
        rule: Recurrence.parse('FREQ=WEEKLY;BYDAY=TU'),
      ),
    );
    routines.create(
      'Dentist',
      Schedule(start: Day(2026, 10, 27), times: [ClockTime(10, 0)]),
    );
    source.add(
      Appointment(
        id: 'a',
        calendarId: '1',
        title: 'Holiday',
        begin: DateTime.utc(2026, 10, 30),
        end: DateTime.utc(2026, 10, 31),
        allDay: true,
      ),
    );
  });
  tearDown(() => store.close());

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openMonth(WidgetTester tester) async {
    await tester.pumpWidget(OldBrainFixApp(store: store, appointments: source));
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const ValueKey('monthCalendar')));
  }

  Finder day(int d) => find.byKey(ValueKey('month-day-${Day(2026, 10, d)}'));
  Finder mark(int d) => find.byKey(ValueKey('month-mark-${Day(2026, 10, d)}'));

  testWidgets('the Agenda\'s calendar icon opens the month, its days '
      'marked where a weekly Routine, a Reminder or an appointment lies, '
      'never for a daily one', (tester) async {
    await openMonth(tester);
    expect(find.byType(MonthScreen), findsOneWidget);
    expect(find.text('October 2026'), findsOneWidget);
    for (final d in [6, 13, 20, 27, 30]) {
      expect(mark(d), findsOneWidget, reason: 'day $d');
    }
    for (final d in [1, 24, 25, 26, 28]) {
      expect(day(d), findsOneWidget);
      expect(mark(d), findsNothing, reason: 'day $d');
    }
    // Today shows at first, without the daily Pills.
    expect(find.text('Saturday, 24 Oct'), findsOneWidget);
    expect(find.text('Pills'), findsNothing);
    expect(find.text('Nothing planned'), findsOneWidget);
  });

  testWidgets('a tap on a day shows its list in the Agenda\'s form', (
    tester,
  ) async {
    await openMonth(tester);
    await tap(tester, day(27));
    expect(find.text('Tuesday, 27 Oct'), findsOneWidget);
    expect(find.text('Bins'), findsOneWidget);
    expect(find.text('Dentist'), findsOneWidget);
    expect(find.text('Pills'), findsNothing);
    // All day before the time, as on the Agenda.
    expect(
      tester.getTopLeft(find.text('Bins')).dy,
      lessThan(tester.getTopLeft(find.text('Dentist')).dy),
    );

    await tap(tester, day(30));
    expect(find.text('Holiday'), findsOneWidget);
    expect(find.text('Bins'), findsNothing);
  });

  testWidgets('a day\'s box checks its Occurrence off, as on the Agenda', (
    tester,
  ) async {
    await openMonth(tester);
    await tap(tester, day(20));
    final routines = Routines(store);
    final bins = routines.all().firstWhere(
      (r) => routines.note(r)?.text == 'Bins',
    );
    await tap(tester, find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(
      Routines(store)
          .byId(bins.id)
          ?.doneAt(Occurrence(Day(2026, 10, 20), null)),
      isNotNull,
    );
  });

  testWidgets('a weekly Session\'s box only shows Done, as on the Agenda', (
    tester,
  ) async {
    final push = Notes(store).capture('Push-ups').id;
    Tallies(store).addField(push, name: 'Times', unit: 'times', target: 20);
    Sessions(store).create(
      'Sport',
      Schedule(start: Day(2026, 10, 1), rule: Recurrence.parse('FREQ=WEEKLY')),
      pool: [push],
      count: 1,
      rule: SessionRule.rolling,
    );
    await openMonth(tester);
    // Thursdays from the 1st.
    await tap(tester, day(29));
    expect(find.text('Sport'), findsOneWidget);
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).onChanged, isNull);
  });

  testWidgets('where this Device hides what is checked, a day of Done ones '
      'is marked no more', (tester) async {
    store.agendaHidesChecked = true;
    final routines = Routines(store);
    final bins = routines.all().firstWhere(
      (r) => routines.note(r)?.text == 'Bins',
    );
    routines.markDone(bins.id, Occurrence(Day(2026, 10, 20), null));
    await openMonth(tester);
    expect(mark(20), findsNothing);
    expect(mark(13), findsOneWidget);
  });

  testWidgets('a paused Routine lies on no day of its pause, as on the '
      'Agenda (obf-1378)', (tester) async {
    final routines = Routines(store);
    final bins = routines.all().firstWhere(
      (r) => routines.note(r)?.text == 'Bins',
    );
    routines.pause(bins.id, deviceWallClock, backOn: Day(2026, 11, 3));
    await openMonth(tester);
    // Before the pause it stays.
    expect(mark(20), findsOneWidget);
    await tap(tester, day(27));
    expect(find.text('Dentist'), findsOneWidget);
    expect(find.text('Bins'), findsNothing);
  });

  testWidgets('"+" on a day opens the editor with that day as its start', (
    tester,
  ) async {
    await openMonth(tester);
    await tap(tester, day(29));
    await tap(tester, find.byKey(const ValueKey('month-add')));
    final editor = tester.widget<RoutineEditorScreen>(
      find.byType(RoutineEditorScreen),
    );
    expect(editor.initial?.schedule.start, Day(2026, 10, 29));
    expect(editor.initial?.schedule.once, isTrue);
  });

  testWidgets('the arrows go to the next and the previous month', (
    tester,
  ) async {
    await openMonth(tester);
    await tap(tester, find.byKey(const ValueKey('month-next')));
    expect(find.text('November 2026'), findsOneWidget);
    // Bins every Tuesday, the first of November the 3rd.
    expect(
      find.byKey(ValueKey('month-mark-${Day(2026, 11, 3)}')),
      findsOneWidget,
    );
    await tap(tester, find.byKey(const ValueKey('month-previous')));
    await tap(tester, find.byKey(const ValueKey('month-previous')));
    expect(find.text('September 2026'), findsOneWidget);
  });

  testWidgets('the Calendar page moved onto the month\'s bar', (tester) async {
    await openMonth(tester);
    await tap(tester, find.byKey(const ValueKey('calendarPage')));
    expect(find.byType(CalendarScreen), findsOneWidget);
  });
}
