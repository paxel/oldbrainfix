import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// Central European time: summer time (+2) ends on 2026-10-25 at 01:00
/// UTC, winter time (+1) after it.
DateTime europe(DateTime utc) => utc.add(
  Duration(hours: utc.isBefore(DateTime.utc(2026, 10, 25, 1)) ? 2 : 1),
);

ClockTime at(int hour, [int minute = 0]) => ClockTime(hour, minute);

void main() {
  late DateTime now;
  late Store store;
  late Notes notes;
  late Routines routines;
  final today = Day(2026, 10, 24);
  final tomorrow = Day(2026, 10, 25);

  setUp(() {
    // 09:00 on Saturday, 24 October 2026, in Europe.
    now = DateTime.utc(2026, 10, 24, 7);
    store = Store.inMemory(clock: () => now);
    notes = Notes(store);
    routines = Routines(store);
  });
  tearDown(() => store.close());

  Schedule daily(List<ClockTime> times, {Day? start}) => Schedule(
    start: start ?? today,
    times: times,
    rule: Recurrence.parse('FREQ=DAILY'),
  );

  List<String> rows(List<AgendaRow> rows) => [
    for (final row in rows) '${row.occurrence.key} ${row.note?.text}',
  ];

  group('spawning', () {
    test('a Note spawns several Routines and Reminders, each linked back', () {
      final dentist = notes.capture('dentist Tuesday 10:00');
      final dayBefore = routines.spawn(
        dentist.id,
        Schedule(start: Day(2026, 10, 26), times: [at(18)]),
      );
      final hourBefore = routines.spawn(
        dentist.id,
        Schedule(start: Day(2026, 10, 27), times: [at(9)]),
      );
      expect(dayBefore.isReminder, isTrue);
      expect(routines.note(dayBefore)?.id, dentist.id);
      expect(routines.note(hourBefore)?.id, dentist.id);
      expect(routines.ofNote(dentist.id).map((r) => r.id).toSet(), {
        dayBefore.id,
        hourBefore.id,
      });
    });

    test('a Note that spawns a Routine leaves Unsorted, and stays out', () {
      final pills = notes.capture('pills');
      expect(notes.byId(pills.id)?.isUnsorted, isTrue);
      final routine = routines.spawn(pills.id, daily([at(8)]));
      expect(notes.byId(pills.id)?.isUnsorted, isFalse);
      routines.trash(routine.id);
      expect(routines.all(), isEmpty);
      expect(notes.byId(pills.id)?.isUnsorted, isFalse);
    });

    test('a deleted place sends a spawning Note back to Unsorted', () {
      final places = Places(store);
      final health = places.addArea('Health');
      final pills = notes.capture('pills', place: health.id);
      routines.spawn(pills.id, daily([at(8)]));
      places.deleteArea(health.id, NotesGo.unsorted);
      expect(notes.byId(pills.id)?.isUnsorted, isTrue);
      expect(routines.ofNote(pills.id), hasLength(1));
    });

    test('a deleted place sending its Notes to the trash takes their '
        'Routines along, and restoring a Note brings them back', () {
      final places = Places(store);
      final health = places.addArea('Health');
      final pills = notes.capture('pills', place: health.id);
      final routine = routines.spawn(pills.id, daily([at(8)]));
      places.deleteArea(health.id, NotesGo.trash);
      expect(notes.byId(pills.id)?.isTrashed, isTrue);
      expect(routines.all(), isEmpty);
      routines.restoreNote(pills.id);
      expect(routines.ofNote(pills.id).map((r) => r.id), [routine.id]);
    });

    test('creating a Routine directly captures its Note, not Unsorted', () {
      final routine = routines.create('  water the plants ', daily([]));
      final note = routines.note(routine);
      expect(note?.text, 'water the plants');
      expect(note?.captured, now);
      expect(note?.isUnsorted, isFalse);
      expect(notes.all().single.id, note?.id);
      expect(() => routines.create(' ', daily([])), throwsArgumentError);
    });

    test('only a Note in the lists spawns', () {
      final gone = notes.capture('gone');
      notes.trash(gone.id);
      expect(
        () => routines.spawn(gone.id, daily([at(8)])),
        throwsArgumentError,
      );
      expect(
        () => routines.spawn('note:none', daily([at(8)])),
        throwsArgumentError,
      );
      expect(routines.all(), isEmpty);
    });

    test('a merged Note\'s Routines link to the Note it went into', () {
      final pills = notes.capture('pills');
      final meds = notes.capture('medication');
      final routine = routines.spawn(pills.id, daily([at(8)]));
      notes.merge(pills.id, meds.id);
      expect(routines.note(routine)?.id, meds.id);
      expect(routines.ofNote(meds.id).single.id, routine.id);
    });

    test('the schedule survives the log, an advanced rule included', () {
      final note = notes.capture('first Monday: rent');
      final schedule = Schedule(
        start: Day(2026, 11, 1),
        times: [at(9, 30)],
        rule: Recurrence.parse('FREQ=MONTHLY;BYDAY=1MO;COUNT=12'),
      );
      final id = routines.spawn(note.id, schedule).id;
      final read = Routines(store).byId(id)?.schedule;
      expect(read?.start, Day(2026, 11, 1));
      expect(read?.times, [at(9, 30)]);
      expect(read?.rule?.format(), 'FREQ=MONTHLY;COUNT=12;BYDAY=1MO');
      final rescheduled = Schedule(start: today, times: [at(7)]);
      routines.reschedule(id, rescheduled);
      expect(routines.byId(id)?.isReminder, isTrue);
      expect(routines.byId(id)?.schedule.times, [at(7)]);
    });
  });

  group('Done', () {
    test('several times a day are checked off one by one', () {
      final note = notes.capture('pills');
      final id = routines.spawn(note.id, daily([at(8), at(14), at(20)])).id;
      final [morning, noon, evening] = routines.byId(id)!.schedule.on(today);
      routines.markDone(id, noon);
      final routine = routines.byId(id);
      expect(routine?.doneAt(noon), now);
      expect(routine?.doneAt(morning), isNull);
      expect(routine?.doneAt(evening), isNull);
      routines.unmarkDone(id, noon);
      expect(routines.byId(id)?.doneAt(noon), isNull);
    });

    test('Done keeps when it was tapped when it is applied later', () {
      final note = notes.capture('pills');
      final id = routines.spawn(note.id, daily([at(8)])).id;
      final [morning] = routines.byId(id)!.schedule.on(today);
      final tapped = now.subtract(const Duration(hours: 2));
      routines.markDone(id, morning, at: tapped);
      expect(routines.byId(id)?.doneAt(morning), tapped.toUtc());
    });

    test('Done early or late never moves the schedule (ADR 0006)', () {
      final note = notes.capture('water the plants');
      final id = routines
          .spawn(
            note.id,
            Schedule(
              start: Day(2026, 10, 19),
              times: [at(8)],
              rule: Recurrence.parse('FREQ=WEEKLY;BYDAY=MO,TH,SA'),
            ),
          )
          .id;
      final before = routines
          .byId(id)!
          .schedule
          .between(Day(2026, 10, 19), Day(2026, 11, 30));
      // Thursday's, late on Saturday; next Monday's, early on Saturday.
      routines.markDone(id, Occurrence(Day(2026, 10, 22), at(8)));
      routines.markDone(id, Occurrence(Day(2026, 10, 26), at(8)));
      final after = routines
          .byId(id)!
          .schedule
          .between(Day(2026, 10, 19), Day(2026, 11, 30));
      expect(after, before);
      expect(
        routines.byId(id)?.doneAt(Occurrence(Day(2026, 10, 26), at(8))),
        now,
      );
    });

    test('only an Occurrence that is due can be Done', () {
      final note = notes.capture('pills');
      final id = routines.spawn(note.id, daily([at(8)])).id;
      expect(
        () => routines.markDone(id, Occurrence(today, at(9))),
        throwsArgumentError,
      );
      expect(
        () => routines.markDone(id, Occurrence(today.addDays(-1), at(8))),
        throwsArgumentError,
        reason: 'before the start',
      );
    });

    test('Done is kept when the schedule changes', () {
      final note = notes.capture('pills');
      final id = routines.spawn(note.id, daily([at(8)])).id;
      routines.markDone(id, Occurrence(today, at(8)));
      routines.reschedule(id, daily([at(8), at(20)]));
      expect(routines.byId(id)?.doneAt(Occurrence(today, at(8))), now);
    });
  });

  group('Done moves the Note to the trash, when chosen (#211)', () {
    final once = Schedule(start: today, times: [at(8)]);
    final morning = Occurrence(today, at(8));

    /// A Note with [text] and a one-time Reminder at 08:00 today.
    Routine reminder(String text) =>
        routines.spawn(notes.capture(text).id, once);

    bool trashed(Routine r) => notes.byId(r.noteId)?.isTrashed ?? false;

    test('off by default: Done checks off and moves nothing', () {
      final dentist = reminder('dentist');
      expect(store.trashesDoneReminder, isFalse);
      expect(routines.checkOff(dentist.id, morning), isFalse);
      expect(routines.byId(dentist.id)?.doneAt(morning), now);
      expect(trashed(dentist), isFalse);
    });

    test('on: the Note goes with its Reminder, and stays when unchecked', () {
      final dentist = reminder('dentist');
      store.trashesDoneReminder = true;
      expect(routines.checkOff(dentist.id, morning), isTrue);
      expect(trashed(dentist), isTrue);
      final gone = routines.byId(dentist.id);
      expect(gone?.doneAt(morning), now);
      expect(gone?.trashedWith, dentist.noteId);
      // No unchecking brings it back: it comes back from the trash, Done.
      expect(
        () => routines.unmarkDone(dentist.id, morning),
        throwsArgumentError,
      );
      routines.restoreNote(dentist.noteId);
      expect(trashed(dentist), isFalse);
      expect(routines.byId(dentist.id)?.doneAt(morning), now);
      routines.unmarkDone(dentist.id, morning);
      expect(trashed(dentist), isFalse);
    });

    test('a notification\'s Done applied later trashes too', () {
      final dentist = reminder('dentist');
      store.trashesDoneReminder = true;
      expect(Alarms(store).applyDone(dentist.id, morning.key, now), isTrue);
      expect(trashed(dentist), isTrue);
    });

    test('a Routine, a second schedule or a Note of a kind never go', () {
      store.trashesDoneReminder = true;
      final pills = routines.spawn(notes.capture('pills').id, daily([at(8)]));
      final twice = reminder('passport');
      routines.spawn(twice.noteId, Schedule(start: tomorrow, times: [at(8)]));
      final packing = reminder('packing');
      Checklists(store).make(packing.noteId);
      final groceries = reminder('groceries');
      ShoppingLists(store).make(groceries.noteId);
      final gym = reminder('gym');
      Tallies(store).addField(gym.noteId, name: 'Push-ups', unit: 'times');
      final squats = notes.capture('squats').id;
      Tallies(store).addField(squats, name: 'Squats', unit: 'times');
      final session = reminder('workout');
      Sessions(
        store,
      ).make(session.noteId, pool: [squats], count: 1, rule: SessionRule.least);
      for (final r in [pills, twice, packing, groceries, gym, session]) {
        expect(routines.checkOff(r.id, morning), isFalse, reason: r.noteId);
        expect(trashed(r), isFalse, reason: r.noteId);
        expect(routines.byId(r.id)?.doneAt(morning), now, reason: r.noteId);
      }
      // Its other schedule in the trash, the Reminder is the only one.
      final last = reminder('last one');
      final other = routines.spawn(last.noteId, daily([at(20)]));
      routines.trash(other.id);
      expect(routines.checkOff(last.id, morning), isTrue);
    });
  });

  group('Re-nag override', () {
    test('a Routine has its own Re-nag interval, or the Device\'s', () {
      final id = routines.create('pills', daily([at(8)])).id;
      expect(routines.byId(id)?.renag, isNull);
      routines.setRenag(id, const Duration(minutes: 5));
      expect(routines.byId(id)?.renag, const Duration(minutes: 5));
      expect(
        () => routines.setRenag(id, const Duration(seconds: 30)),
        throwsArgumentError,
      );
      routines.setRenag(id, null);
      expect(routines.byId(id)?.renag, isNull);
    });

    test('Escalation is off until turned on, after a number of Re-nags', () {
      final id = routines.create('pills', daily([at(8)])).id;
      expect(routines.byId(id)?.escalation, isNull);
      routines.setEscalation(id, 3);
      expect(routines.byId(id)?.escalation, 3);
      final entries = store.allEntries().length;
      routines.setEscalation(id, 3);
      expect(store.allEntries(), hasLength(entries), reason: 'unchanged');
      expect(() => routines.setEscalation(id, 0), throwsArgumentError);
      routines.setEscalation(id, null);
      expect(routines.byId(id)?.escalation, isNull);
    });

    test('the same schedule again writes nothing', () {
      final id = routines.create('pills', daily([at(8)])).id;
      final entries = store.allEntries().length;
      routines.reschedule(id, daily([at(8)]));
      expect(store.allEntries(), hasLength(entries));
      expect(routines.byId(id)?.scheduledAt, now);
      now = now.add(const Duration(hours: 1));
      routines.reschedule(id, daily([at(9)]));
      expect(store.allEntries(), hasLength(entries + 1));
      expect(routines.byId(id)?.scheduledAt, now);
    });
  });

  group('Agenda', () {
    test('today all-day first, then timed by time; then tomorrow', () {
      routines.create('pills', daily([at(20), at(8)]));
      routines.create('tidy up', daily([]));
      routines.create('dentist', Schedule(start: tomorrow, times: [at(10)]));
      routines.create('call Mum', Schedule(start: today, times: [at(12)]));
      final agenda = routines.agenda(europe);
      expect(agenda.today, today);
      expect(rows(agenda.todayRows), [
        '2026-10-24 tidy up',
        '2026-10-24T08:00 pills',
        '2026-10-24T12:00 call Mum',
        '2026-10-24T20:00 pills',
      ]);
      expect(rows(agenda.tomorrowRows), [
        '2026-10-25 tidy up',
        '2026-10-25T08:00 pills',
        '2026-10-25T10:00 dentist',
        '2026-10-25T20:00 pills',
      ]);
    });

    test('tomorrow\'s Occurrences can be checked off today', () {
      final routine = routines.create(
        'weekly report',
        Schedule(start: tomorrow, rule: Recurrence.parse('FREQ=WEEKLY')),
      );
      final row = routines.agenda(europe).tomorrowRows.single;
      routines.markDone(routine.id, row.occurrence);
      expect(routines.agenda(europe).tomorrowRows.single.done, now);
      expect(routines.byId(routine.id)?.schedule.next(tomorrow.addDays(1), 1), [
        Occurrence(Day(2026, 11, 1)),
      ]);
    });

    test('the day turns at the wall clock\'s midnight, across DST', () {
      final routine = routines.create('pills', daily([at(8)]));
      routines.markDone(routine.id, Occurrence(tomorrow, at(8)));
      // 00:30 on Sunday, before the clocks go back: Sunday's 08:00, Done.
      now = DateTime.utc(2026, 10, 24, 22, 30);
      var agenda = routines.agenda(europe);
      expect(agenda.today, tomorrow);
      expect(rows(agenda.todayRows), ['2026-10-25T08:00 pills']);
      expect(agenda.todayRows.single.done, isNotNull);
      // 23:30 on Sunday, winter time: still Sunday.
      now = DateTime.utc(2026, 10, 25, 22, 30);
      agenda = routines.agenda(europe);
      expect(agenda.today, tomorrow);
      expect(rows(agenda.tomorrowRows), ['2026-10-26T08:00 pills']);
    });

    test('a Reminder shows on its day only', () {
      routines.create('dentist', Schedule(start: Day(2026, 10, 27)));
      expect(routines.agenda(europe).todayRows, isEmpty);
      now = DateTime.utc(2026, 10, 26, 7);
      expect(rows(routines.agenda(europe).tomorrowRows), [
        '2026-10-27 dentist',
      ]);
      now = DateTime.utc(2026, 10, 28, 7);
      final agenda = routines.agenda(europe);
      expect(agenda.todayRows, isEmpty);
      expect(agenda.tomorrowRows, isEmpty);
    });

    test('over a week, the days after tomorrow cross a month end', () {
      routines.create('pills', daily([at(8)]));
      routines.create('dentist', Schedule(start: Day(2026, 11, 2)));
      expect(routines.agenda(europe).laterRows, isEmpty);
      now = DateTime.utc(2026, 10, 28, 11);
      final agenda = routines.agenda(europe, days: 7);
      expect(agenda.today, Day(2026, 10, 28));
      expect(agenda.laterRows, hasLength(5));
      expect(
        [for (var i = 0; i < 5; i++) '${agenda.later(i)}'],
        ['2026-10-30', '2026-10-31', '2026-11-01', '2026-11-02', '2026-11-03'],
      );
      expect(rows(agenda.laterRows[1]), ['2026-10-31T08:00 pills']);
      expect(rows(agenda.laterRows[3]), [
        '2026-11-02 dentist',
        '2026-11-02T08:00 pills',
      ]);
    });

    test('a trashed Routine leaves the Agenda', () {
      final routine = routines.create('pills', daily([at(8)]));
      routines.trash(routine.id);
      expect(routines.agenda(europe).todayRows, isEmpty);
    });
  });

  group("a card's Occurrences today (#215)", () {
    List<AgendaRow> cardRows(String note) =>
        routines.todayByNote(europe)[note] ?? const [];

    test('of each Routine the first open one today, else the last Done', () {
      final note = notes.capture('pills').id;
      final pills = routines.spawn(note, daily([at(8), at(20)]));
      expect(rows(cardRows(note)), ['2026-10-24T08:00 pills']);
      routines.markDone(pills.id, Occurrence(today, at(8)));
      expect(rows(cardRows(note)), [
        '2026-10-24T20:00 pills',
      ], reason: 'one ahead today is open too');
      routines.markDone(pills.id, Occurrence(today, at(20)));
      final done = cardRows(note).single;
      expect(done.occurrence, Occurrence(today, at(20)));
      expect(done.done, now, reason: 'Done today, there all day');
    });

    test('none for a Routine without one today, nor of another Note', () {
      final note = notes.capture('dentist').id;
      routines.spawn(note, Schedule(start: tomorrow, times: [at(10)]));
      final other = notes.capture('tidy up').id;
      routines.spawn(other, daily([]));
      expect(cardRows(note), isEmpty);
      expect(rows(cardRows(other)), ['2026-10-24 tidy up']);
    });
  });

  group('every Routine, kept until the log changes (obf-1162)', () {
    test('asked again, nothing is read from the log', () {
      routines.create('pills', daily([at(8)]));
      routines.create('walk', daily([at(18)]));
      routines.all();
      final before = (store.historyReads, store.loggedReads);
      expect(routines.all().map((r) => r.noteId), hasLength(2));
      expect((store.historyReads, store.loggedReads), before);
    });

    test('a change to the log is read again', () {
      final pills = routines.create('pills', daily([at(8)]));
      expect(routines.all().map((r) => r.id), [pills.id]);
      routines.trash(pills.id);
      expect(routines.all(), isEmpty);
      final walk = routines.create('walk', daily([at(18)]));
      expect(routines.all().map((r) => r.id), [walk.id]);
    });

    test('the list it hands out cannot be changed', () {
      routines.create('pills', daily([at(8)]));
      expect(() => routines.all().clear(), throwsUnsupportedError);
    });
  });

  group('trash', () {
    late Alarms alarms;
    setUp(() => alarms = Alarms(store));

    Set<String> planned() => {for (final a in alarms.plan(europe)) a.routineId};

    Set<String> missed() => {
      for (final r in alarms.missed(europe).routines) r.routine.id,
    };

    test('a Routine deleted on its own goes to the trash, its Note stays', () {
      final pills = routines.create('pills', daily([at(8)]));
      final note = routines.note(pills);
      routines.trash(pills.id);
      expect(routines.all(), isEmpty);
      expect(routines.ofNote(note?.id ?? ''), isEmpty);
      expect(routines.byId(pills.id)?.isTrashed, isTrue);
      expect(routines.trashed().map((r) => r.id), [pills.id]);
      expect(planned(), isEmpty);
      expect(notes.all().single.isUnsorted, isFalse);
      // A trashed Routine is neither changed nor checked off.
      expect(
        () => routines.markDone(pills.id, Occurrence(today, at(8))),
        throwsArgumentError,
      );
      expect(alarms.applyDone(pills.id, '2026-10-24T08:00', now), isFalse);
    });

    test('the trash lists Routines on their own, latest deletion first', () {
      final a = routines.create('a', daily([at(8)]));
      final b = routines.create('b', daily([at(8)]));
      routines.trash(b.id);
      now = now.add(const Duration(minutes: 1));
      routines.trash(a.id);
      expect(routines.trashed().map((r) => r.id), [a.id, b.id]);
    });

    test('nothing is Missed or Re-nagged from its time in the trash; '
        'restored, it goes on as scheduled (ADR 0006)', () {
      final pills = routines.create('pills', daily([at(8), at(20)]));
      routines.trash(pills.id);
      // Two days in the trash, then restored at 09:00 on the 26th.
      now = DateTime.utc(2026, 10, 26, 8);
      expect(missed(), isEmpty);
      routines.restore(pills.id);
      expect(routines.byId(pills.id)?.isTrashed, isFalse);
      expect(routines.trashed(), isEmpty);
      expect(missed(), isEmpty);
      final next = alarms.plan(europe).first;
      expect(next.occurrence, Occurrence(Day(2026, 10, 26), at(20)));
      expect(routines.agenda(europe).todayRows, hasLength(2));
    });

    test('after 30 days in the trash a Routine is purged', () {
      final pills = routines.create('pills', daily([at(8)]));
      routines.trash(pills.id);
      final trashedAt = now;
      expect(
        routines.purgeAt(routines.trashed().single),
        trashedAt.add(Notes.trashKeep),
      );
      now = trashedAt.add(Notes.trashKeep - const Duration(minutes: 1));
      routines.purgeTrash();
      expect(routines.trashed().map((r) => r.id), [pills.id]);
      now = trashedAt.add(Notes.trashKeep);
      routines.purgeTrash();
      expect(routines.byId(pills.id), isNull);
      expect(routines.trashed(), isEmpty);
      expect(notes.all(), hasLength(1));
    });

    test('a Note goes to the trash with its Routines, and comes back '
        'with them', () {
      final dentist = notes.capture('dentist');
      final dayBefore = routines.spawn(
        dentist.id,
        Schedule(start: today, times: [at(18)]),
      );
      final hourBefore = routines.spawn(
        dentist.id,
        Schedule(start: tomorrow, times: [at(9)]),
      );
      routines.trashNote(dentist.id);
      expect(notes.byId(dentist.id)?.isTrashed, isTrue);
      expect(routines.all(), isEmpty);
      expect(planned(), isEmpty);
      expect(routines.agenda(europe).todayRows, isEmpty);
      // They are in the trash with the Note, not on their own.
      expect(routines.trashed(), isEmpty);
      expect(notes.trashed().map((n) => n.id), [dentist.id]);
      // The same moment as the Note's, so both are purged together.
      expect(routines.byId(dayBefore.id)?.trashed, isNotNull);
      expect(
        routines.byId(dayBefore.id)?.trashed,
        notes.byId(dentist.id)?.trashed,
      );

      routines.restoreNote(dentist.id);
      expect(notes.byId(dentist.id)?.isTrashed, isFalse);
      expect(routines.ofNote(dentist.id).map((r) => r.id).toSet(), {
        dayBefore.id,
        hourBefore.id,
      });
      expect(planned(), {dayBefore.id, hourBefore.id});
    });

    test('Note and Routines are purged together', () {
      final dentist = notes.capture('dentist');
      final reminder = routines.spawn(
        dentist.id,
        Schedule(start: tomorrow, times: [at(9)]),
      );
      routines.trashNote(dentist.id);
      now = now.add(Notes.trashKeep);
      notes.purgeTrash();
      routines.purgeTrash();
      expect(notes.byId(dentist.id), isNull);
      expect(routines.byId(reminder.id), isNull);
    });

    test('restoring a Note leaves a Routine trashed on its own in the '
        'trash', () {
      final pills = notes.capture('pills');
      final morning = routines.spawn(pills.id, daily([at(8)]));
      final evening = routines.spawn(pills.id, daily([at(20)]));
      routines.trash(morning.id);
      routines.trashNote(pills.id);
      routines.restoreNote(pills.id);
      expect(routines.ofNote(pills.id).map((r) => r.id), [evening.id]);
      expect(routines.trashed().map((r) => r.id), [morning.id]);
    });

    test('Routines left behind before #262 link to the Note in the trash '
        'and then to nothing once it is purged', () {
      final pills = notes.capture('pills');
      final routine = routines.spawn(pills.id, daily([at(20)]));
      // How "Delete only the Note" trashed it.
      notes.trash(pills.id);
      expect(routines.all().map((r) => r.id), [routine.id]);
      expect(routines.note(routine)?.isTrashed, isTrue);
      expect(planned(), {routine.id});

      now = now.add(Notes.trashKeep);
      notes.purgeTrash();
      routines.purgeTrash();
      expect(routines.all().map((r) => r.id), [routine.id]);
      expect(routines.note(routine), isNull);
    });

    test('a Note left without its Routines comes back: they were never '
        'away, and its next deletion takes them along', () {
      final pills = notes.capture('pills');
      final routine = routines.spawn(pills.id, daily([at(20)]));
      notes.trash(pills.id);
      routines.restoreNote(pills.id);
      expect(routines.note(routine)?.isTrashed, isFalse);
      routines.trashNote(pills.id);
      expect(routines.all(), isEmpty);
    });

    test('a merged Note\'s Routines go with the Note it went into', () {
      final target = notes.capture('dentist');
      final merged = notes.capture('dentist Tuesday');
      final routine = routines.spawn(merged.id, daily([at(8)]));
      notes.merge(merged.id, target.id);
      routines.trashNote(target.id);
      expect(routines.all(), isEmpty);
      routines.restoreNote(target.id);
      expect(routines.ofNote(target.id).map((r) => r.id), [routine.id]);
    });

    test('a merged Note\'s Routines left behind before #262 link to the '
        'trashed target, then to nothing', () {
      final target = notes.capture('dentist');
      final merged = notes.capture('dentist Tuesday');
      final routine = routines.spawn(merged.id, daily([at(8)]));
      notes.merge(merged.id, target.id);
      notes.trash(target.id);
      final note = routines.note(routine);
      expect(note?.id, target.id);
      expect(note?.isTrashed, isTrue);
      now = now.add(Notes.trashKeep);
      notes.purgeTrash();
      expect(routines.note(routine), isNull);
      expect(routines.all().map((r) => r.id), [routine.id]);
    });
  });

  group('Ring (obf-1256)', () {
    test('a Routine rings with a shipped sound of its own, or the '
        'Device\'s', () {
      final id = routines.create('pills', daily([at(8)])).id;
      expect(routines.byId(id)?.sound, isNull);
      expect(routines.byId(id)?.ringNewer, isFalse);
      routines.setSound(id, 'marimba');
      expect(routines.byId(id)?.sound, 'marimba');
      expect(store.current(id, RoutineKeys.sound), 'marimba');
      final entries = store.allEntries().length;
      routines.setSound(id, 'marimba');
      expect(store.allEntries(), hasLength(entries), reason: 'unchanged');
      routines.setSound(id, null);
      expect(routines.byId(id)?.sound, isNull);
      expect(store.allEntries(), hasLength(entries + 1));
      routines.setSound(id, null);
      expect(store.allEntries(), hasLength(entries + 1), reason: 'unchanged');
      for (final name in shippedSounds) {
        routines.setSound(id, name);
        expect(routines.byId(id)?.sound, name);
      }
    });

    test('a name that is no shipped sound is refused', () {
      final id = routines.create('pills', daily([at(8)])).id;
      final entries = store.allEntries().length;
      for (final name in ['cowbell', '', 'Bell', ' bell', 'shipped:bell']) {
        expect(
          () => routines.setSound(id, name),
          throwsArgumentError,
          reason: name,
        );
      }
      expect(store.allEntries(), hasLength(entries));
    });

    test('a Ring reads as newer by its version or a sound not known', () {
      final daily = {
        RoutineKeys.start: '2026-10-24',
        RoutineKeys.times: '08:00',
        RoutineKeys.rule: 'FREQ=DAILY',
      };
      for (final fields in [
        daily,
        {...daily, RoutineKeys.ringVersion: '1'},
        {...daily, RoutineKeys.sound: 'bell'},
        {...daily, RoutineKeys.sound: 'chime', RoutineKeys.ringVersion: '1'},
        <String, String?>{...daily, RoutineKeys.sound: null},
      ]) {
        expect(Routines.ringIsNewer(fields), isFalse, reason: '$fields');
      }
      for (final fields in [
        {...daily, RoutineKeys.ringVersion: '2'},
        {...daily, RoutineKeys.ringVersion: '01'},
        {...daily, RoutineKeys.ringVersion: ''},
        {...daily, RoutineKeys.sound: 'bell', RoutineKeys.ringVersion: '2'},
        {...daily, RoutineKeys.sound: 'cowbell'},
        {...daily, RoutineKeys.sound: ''},
        {...daily, RoutineKeys.sound: 'Bell'},
      ]) {
        expect(Routines.ringIsNewer(fields), isTrue, reason: '$fields');
      }
    });

    test('a Ring of a later version stays a Routine with the Device\'s '
        'sound, and nothing here changes it', () {
      for (final (field, value) in [
        (RoutineKeys.ringVersion, '2'),
        (RoutineKeys.sound, 'cowbell'),
      ]) {
        final id = routines.create('pills', daily([at(8)])).id;
        routines.setSound(id, 'bell');
        routines.setRenag(id, const Duration(minutes: 15));
        routines.setEscalation(id, 3);
        store.append(id, field, value);
        final routine = routines.byId(id);
        expect(routine, isNotNull);
        expect(routine?.ringNewer, isTrue);
        expect(routine?.sound, isNull);
        expect(routines.all().map((r) => r.id), contains(id));
        final before = store.history(id).length;
        expect(() => routines.setSound(id, 'urgent'), throwsStateError);
        expect(() => routines.setSound(id, 'cowbell'), throwsStateError);
        // None is what it reads as already, so asking for none again
        // writes nothing either.
        routines.setSound(id, null);
        expect(store.history(id), hasLength(before));
        // Its Re-nag and Escalation ring as read, and change no more
        // than its sound (obf-1257); the same again writes nothing.
        expect(routine?.renag, const Duration(minutes: 15));
        expect(routine?.escalation, 3);
        expect(
          () => routines.setRenag(id, const Duration(minutes: 5)),
          throwsStateError,
        );
        expect(() => routines.setRenag(id, null), throwsStateError);
        expect(() => routines.setEscalation(id, 2), throwsStateError);
        expect(() => routines.setEscalation(id, null), throwsStateError);
        routines.setRenag(id, const Duration(minutes: 15));
        routines.setEscalation(id, 3);
        expect(store.history(id), hasLength(before));
        // The rest of the Routine changes as ever.
        routines.reschedule(id, daily([at(9)]));
        expect(store.history(id), hasLength(greaterThan(before)));
      }
    });
  });

  group('schedules of a later version (ADR 0034)', () {
    /// A Routine of [noteId] with [fields] as a later version writes them.
    String written(String noteId, Map<String, String> fields) {
      const id = 'routine:later';
      store.batch(() {
        store.append(id, RoutineKeys.type, RoutineKeys.typeRoutine);
        store.append(id, RoutineKeys.note, noteId);
        for (final MapEntry(:key, :value) in fields.entries) {
          store.append(id, key, value);
        }
      });
      return id;
    }

    test('a schedule reads as newer by its version or a part not known', () {
      final daily = {
        RoutineKeys.start: '2026-10-24',
        RoutineKeys.times: '08:00',
        RoutineKeys.rule: 'FREQ=DAILY',
      };
      for (final fields in [
        daily,
        {...daily, RoutineKeys.scheduleVersion: '1'},
        {...daily, RoutineKeys.times: ''},
      ]) {
        expect(Routines.scheduleOf(fields), isNotNull, reason: '$fields');
        expect(Routines.scheduleIsNewer(fields), isFalse, reason: '$fields');
      }
      for (final fields in [
        {...daily, RoutineKeys.scheduleVersion: '2'},
        {...daily, RoutineKeys.scheduleVersion: '01'},
        {...daily, RoutineKeys.scheduleVersion: ' 1'},
        {...daily, RoutineKeys.scheduleVersion: '1.0'},
        {...daily, RoutineKeys.scheduleVersion: ''},
        {RoutineKeys.scheduleVersion: '2'},
        {...daily, RoutineKeys.times: '08:00,8pm'},
        {...daily, RoutineKeys.times: '08:00,'},
        {...daily, RoutineKeys.rule: 'FREQ=DAILY;BYEASTER=1'},
        {...daily, RoutineKeys.start: '2026-13-01'},
      ]) {
        expect(Routines.scheduleOf(fields), isNull, reason: '$fields');
        expect(Routines.scheduleIsNewer(fields), isTrue, reason: '$fields');
      }
      for (final fields in [
        <String, String?>{},
        {RoutineKeys.times: '08:00', RoutineKeys.rule: 'FREQ=DAILY'},
        {RoutineKeys.scheduleVersion: '1'},
      ]) {
        expect(Routines.scheduleIsNewer(fields), isFalse, reason: '$fields');
      }
    });

    test('such a Routine is listed as needing a newer version, fires '
        'nothing and nothing here changes it', () {
      final pills = notes.capture('pills');
      final id = written(pills.id, {
        RoutineKeys.start: '2026-10-24',
        RoutineKeys.times: '08:00',
        RoutineKeys.rule: 'FREQ=DAILY',
        RoutineKeys.scheduleVersion: '2',
      });
      expect(routines.byId(id), isNull);
      expect(routines.all(), isEmpty);
      expect(routines.newer().map((r) => (r.id, r.noteId)), [(id, pills.id)]);
      expect(routines.newerOfNote(pills.id).map((r) => r.id), [id]);
      expect(routines.agenda(europe).todayRows, isEmpty);
      final before = store.history(id).length;
      final occurrence = Occurrence(today, at(8));
      for (final change in <void Function()>[
        () => routines.reschedule(id, daily([at(9)])),
        () => routines.setRenag(id, const Duration(minutes: 5)),
        () => routines.setEscalation(id, 2),
        () => routines.setSound(id, 'bell'),
        () => routines.trash(id),
        () => routines.markDone(id, occurrence),
        () => routines.unmarkDone(id, occurrence),
      ]) {
        expect(change, throwsArgumentError);
      }
      expect(store.history(id), hasLength(before));
      // Merged into another Note, it shows under that one.
      final box = notes.capture('pill box');
      notes.merge(pills.id, box.id);
      expect(routines.newerOfNote(box.id).map((r) => r.id), [id]);
      expect(routines.newerOfNote(pills.id), isEmpty);
      // In the trash, by a newer version, it is listed no more.
      store.append(id, RoutineKeys.trashed, now.toIso8601String());
      expect(routines.newer(), isEmpty);
    });
  });

  group('by name', () {
    Routine named(String id) => Routine(
      id: id,
      noteId: 'note:$id',
      schedule: Schedule(start: today),
    );
    List<String> order(Map<String, String> names) => [
      for (final r in routinesByName([
        for (final id in names.keys) named(id),
      ], (r) => names[r.id] ?? ''))
        r.id,
    ];

    test('alphabetical, whatever the case', () {
      expect(
        order({
          'routine:1': 'Cherry',
          'routine:2': 'apple',
          'routine:3': 'Banana',
        }),
        ['routine:2', 'routine:3', 'routine:1'],
      );
    });

    test('equal names go by id', () {
      expect(
        order({
          'routine:b': 'Pills',
          'routine:a': 'pills',
          'routine:c': 'PILLS',
        }),
        ['routine:a', 'routine:b', 'routine:c'],
      );
    });

    test('a name counts by its first line, trimmed', () {
      expect(
        order({
          'routine:1': '  Zebra',
          'routine:2': 'Mango\nAardvark',
          'routine:3': '\n Kiwi ',
        }),
        ['routine:3', 'routine:2', 'routine:1'],
      );
    });

    test('by code units, not a language: an umlaut after z', () {
      expect(
        order({'routine:1': 'Ärzte', 'routine:2': 'zoo', 'routine:3': 'Arzt'}),
        ['routine:3', 'routine:2', 'routine:1'],
      );
    });
  });
}
