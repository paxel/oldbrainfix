import 'dart:io';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;

DateTime _wall(DateTime utc) => utc;

/// A Routine whose rule takes its day from its start keeps that day when
/// a Pack or a Backup brings it (obf-1396, ADR 0043): a yearly one
/// naming no day its day of the year, a monthly one its day of the month,
/// a weekly one naming no weekday its weekday. Every other Routine starts
/// on the day of Add (Q464).
void main() {
  // Add on Thursday, 24 December 2026.
  final today = Day(2026, 12, 24);
  late Store ann;
  late Store ben;

  setUp(() {
    var now = DateTime.utc(2026, 12, 24, 10);
    DateTime clock() => now = now.add(const Duration(seconds: 1));
    ann = device(clock, 'Ann')..renameOwnProfile('Ann');
    ben = device(clock, 'Ben')..renameOwnProfile('Ben');
  });

  /// The schedule of Ben's copy of a Note of Ann's with a Routine of
  /// [rule] from [start] at 08:00, added from a Pack; its rule and times
  /// as they were.
  Schedule added(String rule, Day start) {
    final text = 'Every $rule from $start';
    final note = Notes(ann).capture(text);
    Routines(ann).spawn(
      note.id,
      Schedule(
        start: start,
        times: [ClockTime(8, 0)],
        rule: Recurrence.parse(rule),
      ),
    );
    final pack = ann.packOf(note.id);
    final opened = ben.openPack(ann.writePack(pack, pack.allKeys()));
    ben.addPack(
      opened,
      opened.pack.allKeys(),
      claim: true,
      wallClock: _wall,
      suffix: 'Pack',
      noArea: 'From a Pack',
    );
    final copy = Notes(ben).all().singleWhere((n) => n.text == text);
    final schedule = Routines(ben).ofNote(copy.id).single.schedule;
    expect(schedule.rule?.format(), Recurrence.parse(rule).format());
    expect(schedule.times, [ClockTime(8, 0)]);
    return schedule;
  }

  List<Day> days(Schedule s, int n) => [
    for (final o in s.next(s.start, n)) o.day,
  ];

  test('a yearly Routine naming no day keeps its day of the year, the year '
      'after too', () {
    final valentine = added('FREQ=YEARLY', Day(2024, 2, 14));
    expect(valentine.start, Day(2027, 2, 14));
    expect(days(valentine, 2), [Day(2027, 2, 14), Day(2028, 2, 14)]);
  });

  test('a monthly Routine naming no day keeps its day of the month, a '
      'weekly one naming no weekday its weekday', () {
    expect(today.weekday, DateTime.thursday);
    final third = added('FREQ=MONTHLY', Day(2026, 3, 3));
    expect(third.start, Day(2027, 1, 3));
    expect(days(third, 2), [Day(2027, 1, 3), Day(2027, 2, 3)]);
    final tuesday = Day(2026, 3, 3);
    expect(tuesday.weekday, DateTime.tuesday);
    final weekly = added('FREQ=WEEKLY', tuesday);
    expect(weekly.start, Day(2026, 12, 29));
    expect(weekly.start.weekday, DateTime.tuesday);
    expect(days(weekly, 2), [Day(2026, 12, 29), Day(2027, 1, 5)]);
  });

  test('a yearly Routine of named months keeps its day in them; an '
      'INTERVAL keeps the day, not the years it fell in', () {
    final months = added('FREQ=YEARLY;BYMONTH=2,3', Day(2025, 3, 14));
    expect(months.start, Day(2027, 2, 14));
    expect(days(months, 2), [Day(2027, 2, 14), Day(2027, 3, 14)]);
    final second = added('FREQ=YEARLY;INTERVAL=2', Day(2024, 2, 14));
    expect(second.start, Day(2027, 2, 14));
    expect(days(second, 2), [Day(2027, 2, 14), Day(2029, 2, 14)]);
  });

  test('one whose start is still to come starts on it; a daily one on '
      'the day of Add', () {
    expect(added('FREQ=MONTHLY', Day(2027, 3, 3)).start, Day(2027, 3, 3));
    expect(added('FREQ=DAILY', Day(2027, 3, 3)).start, today);
  });

  test('a COUNT stays and counts from the new start', () {
    final twice = added('FREQ=YEARLY;COUNT=2', Day(2020, 2, 14));
    expect(twice.start, Day(2027, 2, 14));
    expect(days(twice, 3), [Day(2027, 2, 14), Day(2028, 2, 14)]);
  });

  test('a 29 February starts on the next one, a 31st on the next month '
      'that has it; one that falls on no day starts on the day of Add', () {
    final leap = added('FREQ=YEARLY', Day(2024, 2, 29));
    expect(leap.start, Day(2028, 2, 29));
    final last = added('FREQ=MONTHLY', Day(2026, 10, 31));
    expect(last.start, Day(2026, 12, 31));
    expect(days(last, 2), [Day(2026, 12, 31), Day(2027, 1, 31)]);
    expect(added('FREQ=MONTHLY;BYMONTH=2', Day(2026, 1, 30)).start, today);
  });

  test('a daily Routine, one naming its days and one of every other day '
      'start on the day of Add, as before', () {
    for (final (rule, start) in [
      ('FREQ=DAILY', Day(2025, 1, 6)),
      ('FREQ=WEEKLY;BYDAY=TU', Day(2026, 3, 3)),
      ('FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=14', Day(2024, 2, 14)),
      ('FREQ=MONTHLY;BYMONTHDAY=3', Day(2026, 3, 3)),
      ('FREQ=DAILY;INTERVAL=2', Day(2025, 1, 7)),
    ]) {
      expect(added(rule, start).start, today, reason: rule);
    }
  });

  test('a Backup\'s Note brings its yearly Routine on its day of the '
      'year', () async {
    final dir = Directory.systemTemp.createTempSync('pack-routine-days');
    addTearDown(() => dir.deleteSync(recursive: true));
    final note = Notes(ann).capture('Valentine');
    Routines(ann).spawn(
      note.id,
      Schedule(
        start: Day(2024, 2, 14),
        times: [ClockTime(8, 0)],
        rule: Recurrence.parse('FREQ=YEARLY'),
      ),
    );
    await setUpBackups(
      ann,
      'correct horse battery',
      kdf: const BackupKdf(memory: 64, iterations: 1),
    );
    final path = '${dir.path}/ann.$backupExtension';
    await writeBackup(ann, path);
    final opened = await openBackupNotes(
      ann,
      path,
      ann.backupKey ?? fail('no Backup key'),
    );
    final i = opened.pack.notes.indexWhere((n) => n.text == 'Valentine');
    final ticks = opened.pack.tick(
      opened.pack.backupTicks(),
      PackItemKeys.note(i),
      true,
    );
    final back = await addBackupNotes(
      ann,
      opened,
      ticks,
      wallClock: _wall,
      suffix: 'Backup',
      noArea: 'From a Backup',
    );
    final copy = Notes(ann).all().singleWhere(
      (n) => n.text == 'Valentine' && n.place == back.areas.single,
    );
    final schedule = Routines(ann).ofNote(copy.id).single.schedule;
    expect(schedule.start, Day(2027, 2, 14));
    expect(schedule.rule?.format(), 'FREQ=YEARLY');
    expect(schedule.times, [ClockTime(8, 0)]);
  });
}
