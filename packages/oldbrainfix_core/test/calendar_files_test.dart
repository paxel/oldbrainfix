import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;
import 'shared_areas_test.dart' show exchange, ticking;

/// A Google export: a series in a named zone, an all-day event and one in
/// UTC that starts on the next day here.
const google = [
  'BEGIN:VCALENDAR',
  'PRODID:-//Google Inc//Google Calendar 70.9054//EN',
  'VERSION:2.0',
  'METHOD:PUBLISH',
  'BEGIN:VTIMEZONE',
  'TZID:Europe/Berlin',
  'BEGIN:DAYLIGHT',
  'DTSTART:19700329T020000',
  'RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=-1SU',
  'END:DAYLIGHT',
  'END:VTIMEZONE',
  'BEGIN:VEVENT',
  'DTSTART;TZID=Europe/Berlin:20260601T090000',
  'DTEND;TZID=Europe/Berlin:20260601T093000',
  'RRULE:FREQ=WEEKLY;BYDAY=MO;UNTIL=20261231T225959Z',
  'UID:standup@google.com',
  r'DESCRIPTION:Bring notes\;\nand C:\\coffee',
  r'LOCATION:Room 4\, second floor',
  'STATUS:CONFIRMED',
  'SUMMARY:Stand-up',
  'BEGIN:VALARM',
  'ACTION:DISPLAY',
  'DESCRIPTION:This is an event reminder',
  'SUMMARY:Alarm',
  'TRIGGER:-P0DT0H30M0S',
  'END:VALARM',
  'END:VEVENT',
  'BEGIN:VEVENT',
  'DTSTART;VALUE=DATE:20260714',
  'DTEND;VALUE=DATE:20260715',
  'UID:holiday@google.com',
  'SUMMARY:Holiday',
  'END:VEVENT',
  'BEGIN:VTODO',
  'SUMMARY:Not an event',
  'END:VTODO',
  'BEGIN:VEVENT',
  'DTSTART:20260610T233000Z',
  'UID:flight@google.com',
  'SUMMARY:Flight',
  'END:VEVENT',
  'END:VCALENDAR',
];

Uint8List file(List<String> lines, {String end = '\r\n'}) =>
    Uint8List.fromList(utf8.encode([for (final l in lines) '$l$end'].join()));

/// A calendar of one event of [lines].
Uint8List one(List<String> lines) => file([
  'BEGIN:VCALENDAR',
  'BEGIN:VEVENT',
  ...lines,
  'END:VEVENT',
  'END:VCALENDAR',
]);

/// An hour ahead of UTC the whole year.
DateTime wall(DateTime utc) => utc.add(const Duration(hours: 1));

/// Sunday, 10:00 on [wall].
final now = DateTime.utc(2026, 3, 1, 9);

List<CalendarFileEvent>? read(Uint8List bytes) =>
    readCalendarEvents(bytes, now: now, wallClock: wall);

CalendarFileEvent single(List<String> lines) =>
    (read(one(lines)) ?? const []).single;

void main() {
  group('reading', () {
    test('a Google export reads with its zone, its rule and its texts', () {
      final events = read(file(google))!;
      expect([for (final e in events) e.skip], [null, null, null]);
      final [standup, holiday, flight] = events;
      expect(standup.uid, 'standup@google.com');
      expect(standup.title, 'Stand-up');
      expect(
        standup.text,
        'Stand-up\nRoom 4, second floor\nBring notes;\nand C:\\coffee',
      );
      expect(standup.start!.key, '2026-06-01T09:00');
      expect(standup.zone, 'Europe/Berlin');
      expect(
        standup.rule!.format(),
        'FREQ=WEEKLY;UNTIL=20261231T235900;BYDAY=MO',
        reason: 'its end is in UTC',
      );
      expect(holiday.start!.key, '2026-07-14');
      expect(holiday.zone, isNull);
      expect(holiday.text, 'Holiday');
      expect(flight.start!.key, '2026-06-11T00:30');
    });

    test('an Outlook invitation reads with quoted parameters, tabs and a '
        'letter cut by a fold', () {
      final text = [
        'BEGIN:VCALENDAR',
        'METHOD:REQUEST',
        'BEGIN:VEVENT',
        'dtstart;tzid="(UTC+01:00) Berlin; Bern":20260602T140000',
        'SUMMARY;LANGUAGE=de-DE:Zahn\n\tarzt Dr. M',
        'UID:040000008200E0\n 0074C5B7101A82E008',
        'RRULE:FREQ=MONTHLY;INTERVAL=2;BYDAY=1TU;WKST=SU',
        'END:VEVENT',
        'END:VCALENDAR',
      ].join('\n');
      final bytes = utf8.encode(text);
      final cut = utf8.encode(text.substring(0, text.indexOf('Dr. M') + 5));
      final event = read(
        Uint8List.fromList([
          ...cut,
          0xc3,
          0x0a,
          0x20,
          0xbc,
          ...bytes.skip(cut.length),
        ]),
      )!.single;
      expect(event.title, 'Zahnarzt Dr. Mü');
      expect(event.uid, '040000008200E00074C5B7101A82E008');
      expect(event.zone, '(UTC+01:00) Berlin; Bern');
      expect(event.start!.key, '2026-06-02T14:00');
      expect(event.rule!.format(), 'FREQ=MONTHLY;INTERVAL=2;BYDAY=1TU;WKST=SU');
      expect(event.skip, isNull);
    });

    test('an event that is not imported says why', () {
      const start = 'DTSTART:20260601T090000';
      final cases = <(List<String>, CalendarSkip?)>[
        ([start, 'SUMMARY:x', 'STATUS:CANCELLED'], CalendarSkip.cancelled),
        (['SUMMARY:x'], CalendarSkip.noStart),
        (['DTSTART:20260231T090000', 'SUMMARY:x'], CalendarSkip.noStart),
        (['DTSTART:20260601T240000', 'SUMMARY:x'], CalendarSkip.noStart),
        (['DTSTART:tomorrow', 'SUMMARY:x'], CalendarSkip.noStart),
        ([start], CalendarSkip.noTitle),
        ([start, r'SUMMARY: \n '], CalendarSkip.noTitle),
        (
          [start, 'SUMMARY:x', 'RRULE:FREQ=MONTHLY;BYDAY=MO,TU;BYSETPOS=-1'],
          CalendarSkip.repetition,
        ),
        ([start, 'SUMMARY:x', 'RRULE:FREQ=HOURLY'], CalendarSkip.repetition),
        // The 1st is a Monday: the app would leave it out.
        (
          [start, 'SUMMARY:x', 'RRULE:FREQ=WEEKLY;BYDAY=TU'],
          CalendarSkip.repetition,
        ),
        // Monday and Tuesday in UTC are Tuesday and Wednesday here.
        (
          [
            'DTSTART:20260601T233000Z',
            'SUMMARY:x',
            'RRULE:FREQ=WEEKLY;BYDAY=MO,TU',
          ],
          CalendarSkip.repetition,
        ),
        (['DTSTART:20260601T233000Z', 'SUMMARY:x', 'RRULE:FREQ=DAILY'], null),
        (
          [
            'DTSTART:20260601T090000Z',
            'SUMMARY:x',
            'RRULE:FREQ=DAILY;BYHOUR=9,10',
          ],
          CalendarSkip.repetition,
        ),
        (
          [start, 'SUMMARY:x', 'RRULE:FREQ=DAILY', 'RRULE:FREQ=WEEKLY'],
          CalendarSkip.repetition,
        ),
        (
          [start, 'SUMMARY:x', 'RRULE:FREQ=DAILY', 'EXDATE:20260605T090000'],
          CalendarSkip.repetition,
        ),
        (
          [start, 'SUMMARY:x', 'RECURRENCE-ID:20260601T080000'],
          CalendarSkip.repetition,
        ),
        (['DTSTART:20260301T095900', 'SUMMARY:x'], CalendarSkip.past),
        (['DTSTART:20260301T100000', 'SUMMARY:x'], null),
        (['DTSTART:20260228', 'SUMMARY:x'], CalendarSkip.past),
        (['DTSTART:20260301', 'SUMMARY:x'], null),
        (
          [
            'DTSTART:20260101T090000',
            'SUMMARY:x',
            'RRULE:FREQ=DAILY;UNTIL=20260301T080000Z',
          ],
          CalendarSkip.past,
        ),
        (
          ['DTSTART:20260101T090000', 'SUMMARY:x', 'RRULE:FREQ=DAILY;COUNT=2'],
          CalendarSkip.past,
        ),
        (['DTSTART:20250101T090000', 'SUMMARY:x', 'RRULE:FREQ=DAILY'], null),
      ];
      for (final (lines, skip) in cases) {
        expect(single(lines).skip, skip, reason: '$lines');
      }
      final called = read(
        file([
          'BEGIN:VCALENDAR',
          'METHOD:CANCEL',
          'BEGIN:VEVENT',
          start,
          'SUMMARY:x',
          'END:VEVENT',
          'END:VCALENDAR',
        ]),
      )!;
      expect(called.single.skip, CalendarSkip.cancelled);
    });

    test('the end of a series past the last year stays as written', () {
      final event = single([
        'DTSTART:20260601T090000',
        'SUMMARY:x',
        'RRULE:FREQ=DAILY;UNTIL=99991231T235959Z',
      ]);
      expect(event.rule!.format(), 'FREQ=DAILY;UNTIL=99991231T235900');
    });

    test('what is no calendar file reads as none', () {
      expect(read(file(const ['Buy milk', 'BEGIN:VEVENT'])), isNull);
      expect(read(Uint8List(0)), isNull);
      expect(
        read(Uint8List.fromList([...file(google), 0])),
        isNull,
        reason: 'no text file holds a zero',
      );
      expect(read(file(const ['BEGIN:VCALENDAR', 'END:VCALENDAR'])), isEmpty);
      expect(
        read(file(const ['BEGIN:VCALENDAR', 'BEGIN:VEVENT', 'SUMMARY:Cut'])),
        isEmpty,
      );
    });

    test('what the app writes reads back', () {
      const text =
          'Pills; two, with\\water\n\n  after a good long breakfast, zwölf '
          'Tropfen für die müden Ohren';
      final schedules = [
        Schedule(start: Day(2026, 10, 24)),
        Schedule(start: Day(2026, 10, 24), times: [ClockTime(8, 0)]),
        Schedule(
          start: Day(2026, 10, 24),
          times: [ClockTime(8, 0), ClockTime(20, 30)],
          rule: Recurrence.parse('FREQ=DAILY;COUNT=5'),
        ),
        Schedule(
          start: Day(2026, 10, 24),
          rule: Recurrence.parse('FREQ=MONTHLY;BYDAY=-1FR;UNTIL=20270401'),
        ),
      ];
      for (final schedule in schedules) {
        final written = routineEvents(
          Routine(id: 'routine:r1', noteId: 'note:n1', schedule: schedule),
          text,
        );
        final back = read(
          Uint8List.fromList(utf8.encode(writeIcs(written, stamp: now))),
        )!;
        expect(back.length, written.length);
        for (final (i, e) in back.indexed) {
          expect(e.uid, written[i].uid);
          expect(e.title, 'Pills; two, with\\water');
          expect(e.text, text);
          expect(e.start, written[i].start);
          expect(e.rule?.format(), written[i].rule);
          expect(e.skip, isNull);
        }
      }
    });

    test('a calendar file is told by its ending or its media type', () {
      const other = 'application/octet-stream';
      expect(CalendarFiles.isCalendarFile('Trip.ICS', other), isTrue);
      expect(
        CalendarFiles.isCalendarFile('invite', 'Text/Calendar; method=REQUEST'),
        isTrue,
      );
      expect(CalendarFiles.isCalendarFile('ics', other), isFalse);
      expect(CalendarFiles.isCalendarFile('trip.ics.pdf', other), isFalse);
      expect(CalendarFiles.isCalendarFile('trip.txt', 'text/plain'), isFalse);
    });
  });

  group('importing', () {
    late DateTime Function() clock;
    late Store ann;

    setUp(() {
      clock = ticking();
      ann = device(clock, 'Ann');
    });

    List<String> import(Store store, String note, Uint8List bytes) =>
        CalendarFiles(store).importInto(note, bytes, wallClock: wall);

    List<CalendarSkip?> skips(Store store, Uint8List bytes) => [
      for (final e in CalendarFiles(store).read(bytes, wallClock: wall)!)
        e.skip,
    ];

    /// What the ids of the event [uid] end in when [store]'s person
    /// imports it the first time.
    String idsOf(Store store, String uid) => sha256
        .convert(utf8.encode('0\n${store.ownProfile?.id ?? ''}\n$uid'))
        .toString()
        .substring(0, 32);

    test('each event becomes a Note with its Reminder, filed and related to '
        'the Note of the file', () {
      final area = Places(ann).addArea('Work').id;
      final holder = Notes(ann).capture('Calendar', place: area).id;
      final made = import(ann, holder, file(google));
      expect(made, [
        for (final uid in ['standup', 'holiday', 'flight'])
          'note:ics-${idsOf(ann, '$uid@google.com')}',
      ]);
      final notes = Notes(ann);
      expect(
        [for (final id in made) notes.byId(id)!.text],
        [
          'Stand-up\nRoom 4, second floor\nBring notes;\nand C:\\coffee',
          'Holiday',
          'Flight',
        ],
      );
      final routines = [for (final id in made) Routines(ann).ofNote(id).single];
      expect([for (final r in routines) r.schedule.once], [false, true, true]);
      expect(
        routines.first.schedule.rule!.format(),
        'FREQ=WEEKLY;UNTIL=20261231T235900;BYDAY=MO',
      );
      expect('${routines.last.schedule.start}', '2026-06-11');
      expect(routines.last.schedule.times, [ClockTime(0, 30)]);
      for (final id in made) {
        expect(notes.byId(id)!.place, area);
        final related = Relations(ann).of(id).single;
        expect(related.other.id, holder);
        expect(related.relation.kind, RelationKinds.related);
      }
    });

    test('from an Unsorted Note, none of them is Unsorted', () {
      final holder = Notes(ann).capture('Calendar').id;
      expect(import(ann, holder, file(google)), hasLength(3));
      expect([for (final n in Notes(ann).unsorted()) n.id], [holder]);
    });

    test('the same file again adds nothing, from another Note neither', () {
      final notes = Notes(ann);
      final holder = notes.capture('Calendar').id;
      import(ann, holder, file(google));
      final before = ann.allEntries().length;
      expect(import(ann, holder, file(google)), isEmpty);
      final other = notes.capture('Again').id;
      final after = ann.allEntries().length;
      expect(import(ann, other, file(google)), isEmpty);
      expect(ann.allEntries().length, after);
      expect(before, lessThan(after));
      expect(skips(ann, file(google)), List.filled(3, CalendarSkip.already));
    });

    test('one whose Note went to the trash is imported again', () {
      final holder = Notes(ann).capture('Calendar').id;
      final first = import(ann, holder, file(google));
      Routines(ann).trashNote(first[1]);
      expect(skips(ann, file(google)), [
        CalendarSkip.already,
        null,
        CalendarSkip.already,
      ]);
      final again = import(ann, holder, file(google)).single;
      expect(again, isNot(first[1]));
      expect(Notes(ann).byId(again)!.text, 'Holiday');
      expect(import(ann, holder, file(google)), isEmpty);
    });

    test('an event twice in the file and one without an id come once', () {
      final bytes = file(const [
        'BEGIN:VCALENDAR',
        'BEGIN:VEVENT',
        'UID:a',
        'DTSTART:20260601T090000',
        'SUMMARY:First',
        'END:VEVENT',
        'BEGIN:VEVENT',
        'UID:a',
        'DTSTART:20260602T090000',
        'SUMMARY:Second',
        'END:VEVENT',
        'BEGIN:VEVENT',
        'DTSTART:20260601T090000',
        'SUMMARY:No id',
        'END:VEVENT',
        'BEGIN:VEVENT',
        'DTSTART:20260602T090000',
        'SUMMARY:No id',
        'END:VEVENT',
        'END:VCALENDAR',
      ]);
      expect(skips(ann, bytes), [null, CalendarSkip.already, null, null]);
      final holder = Notes(ann).capture('Calendar').id;
      expect(import(ann, holder, bytes), hasLength(3));
      expect(import(ann, holder, bytes), isEmpty);
    });

    test("the app's own export finds its Routines here", () {
      final routines = Routines(ann);
      final pills = routines.create(
        'Pills',
        Schedule(
          start: Day(2026, 6, 1),
          times: [ClockTime(8, 0), ClockTime(20, 0)],
          rule: Recurrence.parse('FREQ=DAILY'),
        ),
      );
      final party = routines.create('Party', Schedule(start: Day(2026, 6, 2)));
      final bytes = Uint8List.fromList(
        utf8.encode(
          routinesIcs(
            [pills, party],
            (r) => Notes(ann).byId(r.noteId)!.text,
            stamp: now,
          ),
        ),
      );
      expect(skips(ann, bytes), List.filled(3, CalendarSkip.already));
      routines.trash(party.id);
      expect(skips(ann, bytes), [
        CalendarSkip.already,
        CalendarSkip.already,
        null,
      ]);
      final ben = device(clock, 'Ben');
      expect(skips(ben, bytes), [null, null, null]);
    });

    test("a Reminder another person's Device wrote under the ids counts "
        'for nothing', () {
      final ids = idsOf(ann, 'holiday@google.com');
      final area = ann.share(Places(ann).addArea('Household').id);
      final ben = device(clock, 'Ben');
      exchange(ben, ann, inviting: Invite(area, role: AreaRole.manager));
      final note = 'note:ics-$ids';
      final routine = 'routine:ics-$ids';
      ben.batch(() {
        ben
          ..append(note, NoteKeys.type, NoteKeys.typeNote)
          ..append(note, NoteKeys.captured, now.toIso8601String())
          ..append(note, NoteKeys.text, 'Planted')
          ..append(note, NoteKeys.place, area)
          ..append(routine, RoutineKeys.type, RoutineKeys.typeRoutine)
          ..append(routine, RoutineKeys.note, note)
          ..append(routine, RoutineKeys.start, '2030-01-01')
          ..append(routine, RoutineKeys.times, '');
      });
      exchange(ben, ann);
      expect(
        Routines(ann).byId(routine),
        isNotNull,
        reason: "Ben's Reminder is in Ann's lists",
      );
      expect(skips(ann, file(google)), [null, null, null]);
      final holder = Notes(ann).capture('Calendar').id;
      final made = import(ann, holder, file(google));
      expect(made, hasLength(3));
      expect(made[1], isNot(note));
      expect(Notes(ann).byId(made[1])!.text, 'Holiday');
      expect(Notes(ann).byId(note)!.text, 'Planted');
    });

    test('refused for a Note in the trash and one that is none', () {
      final holder = Notes(ann).capture('Calendar').id;
      Notes(ann).trash(holder);
      expect(
        () => import(ann, holder, file(google)),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => import(ann, 'note:none', file(google)),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('refused for a Member of the Shared Area of the Note', () {
      final ben = device(clock, 'Ben');
      final area = ann.share(Places(ann).addArea('Household').id);
      final holder = Notes(ann).capture('Calendar', place: area).id;
      exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
      final before = ben.allEntries().length;
      expect(() => import(ben, holder, file(google)), throwsStateError);
      expect(ben.allEntries().length, before);
      expect(import(ann, holder, file(google)), hasLength(3));
    });

    test('from a merged Note it goes to the one it was merged into', () {
      final area = Places(ann).addArea('Work').id;
      final into = Notes(ann).capture('Trip', place: area).id;
      final holder = Notes(ann).capture('Calendar', place: area).id;
      Notes(ann).merge(holder, into);
      final made = import(ann, holder, file(google));
      expect(Relations(ann).of(made.first).single.other.id, into);
    });

    test('what is no calendar file imports nothing', () {
      final holder = Notes(ann).capture('Calendar').id;
      final before = ann.allEntries().length;
      expect(import(ann, holder, file(const ['Buy milk'])), isEmpty);
      expect(ann.allEntries().length, before);
    });
  });
}
