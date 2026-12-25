import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// The month calendar's rule and marks; `tool/gen_fixtures.dart` writes
/// the same cases into `month_marks.json`, which the Rust core reads.
void main() {
  DateTime utc(DateTime at) => at;
  Schedule schedule(String start, List<String> times, String? rule) => Schedule(
    start: Day.tryParse(start) ?? (throw FormatException('start', start)),
    times: [
      for (final time in times)
        ClockTime.tryParse(time) ?? (throw FormatException('time', time)),
    ],
    rule: rule == null ? null : Recurrence.parse(rule),
  );

  group('more than once a week', () {
    const more = [
      ('daily', '2026-11-02', <String>[], 'FREQ=DAILY'),
      (
        'Monday to Friday',
        '2026-11-02',
        ['08:00'],
        'FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR',
      ),
      (
        'Mon, Wed and Fri',
        '2026-11-02',
        <String>[],
        'FREQ=WEEKLY;BYDAY=MO,WE,FR',
      ),
      ('twice a day', '2026-11-02', ['08:00', '20:00'], 'FREQ=DAILY'),
      (
        'twice a day by the rule',
        '2026-11-02',
        <String>[],
        'FREQ=DAILY;BYHOUR=8,12',
      ),
      ('every other day', '2026-11-02', <String>[], 'FREQ=DAILY;INTERVAL=2'),
      ('daily for three days', '2026-11-02', <String>[], 'FREQ=DAILY;COUNT=3'),
      (
        'Monday to Friday for a week',
        '2026-11-02',
        <String>[],
        'FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR;UNTIL=20261106',
      ),
      ('weekly at two times', '2026-11-02', ['08:00', '18:00'], 'FREQ=WEEKLY'),
      (
        'every weekday of the month',
        '2026-11-02',
        <String>[],
        'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR',
      ),
    ];
    const rarer = [
      ('weekly', '2026-11-02', ['10:00'], 'FREQ=WEEKLY'),
      ('every 7 days', '2026-11-02', <String>[], 'FREQ=DAILY;INTERVAL=7'),
      (
        'daily on Mondays only',
        '2026-11-02',
        <String>[],
        'FREQ=DAILY;BYDAY=MO',
      ),
      (
        'every Monday of the month',
        '2026-11-02',
        <String>[],
        'FREQ=MONTHLY;BYDAY=MO',
      ),
      (
        'Monday and Thursday every other week',
        '2026-11-05',
        <String>[],
        'FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH',
      ),
      (
        'the 1st and the 15th',
        '2026-11-01',
        <String>[],
        'FREQ=MONTHLY;BYMONTHDAY=1,15',
      ),
      ('monthly', '2026-11-02', <String>[], 'FREQ=MONTHLY'),
      ('yearly', '2026-11-02', <String>[], 'FREQ=YEARLY'),
      ('a Reminder', '2026-11-02', ['09:00'], null),
    ];
    for (final (name, start, times, rule) in more) {
      test('$name is', () {
        expect(schedule(start, times, rule).moreThanWeekly, isTrue);
      });
    }
    for (final (name, start, times, rule) in rarer) {
      test('$name is not', () {
        expect(schedule(start, times, rule).moreThanWeekly, isFalse);
      });
    }
  });

  test('a month marks the days of what is due once a week or rarer, '
      'each in the Agenda\'s order, and leaves out the daily ones', () {
    final store = Store.inMemory(clock: () => DateTime.utc(2026, 11, 29, 8));
    addTearDown(store.close);
    final routines = Routines(store);
    routines
      ..create('Dentist', schedule('2026-11-17', ['10:00'], null))
      ..create('Pills', schedule('2026-11-01', ['08:00'], 'FREQ=DAILY'))
      ..create('Bins', schedule('2026-10-06', [], 'FREQ=WEEKLY;BYDAY=TU'))
      ..create('Rent', schedule('2026-01-01', [], 'FREQ=MONTHLY;BYMONTHDAY=1'))
      ..create('Last year', schedule('2025-11-10', [], null))
      ..create('Choir', schedule('2026-12-02', ['19:00'], 'FREQ=WEEKLY'));
    final marks = routines.monthMarks(2026, 11, utc);
    expect(
      {
        for (final MapEntry(:key, :value) in marks.entries)
          '$key': [for (final row in value) row.note?.text],
      },
      {
        '2026-11-01': ['Rent'],
        '2026-11-03': ['Bins'],
        '2026-11-10': ['Bins'],
        '2026-11-17': ['Bins', 'Dentist'],
        '2026-11-24': ['Bins'],
      },
    );
  });

  test('an Occurrence Tomorrow added lies on its new day', () {
    final store = Store.inMemory(clock: () => DateTime.utc(2026, 11, 29, 8));
    addTearDown(store.close);
    final routines = Routines(store);
    final bins = routines.create(
      'Bins',
      Schedule(start: Day(2026, 11, 3), rule: Recurrence.parse('FREQ=WEEKLY')),
    );
    routines.tomorrow(bins.id, Occurrence(Day(2026, 11, 10), null));
    final marks = routines.monthMarks(2026, 11, utc);
    expect(marks[Day(2026, 11, 11)]?.single.moved, isTrue);
    expect(marks[Day(2026, 11, 10)]?.single.skipped, isNotNull);
  });
}
