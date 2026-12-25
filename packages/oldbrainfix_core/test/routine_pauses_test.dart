import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'alarms_test.dart' show at, europe;
import 'people_test.dart' show device;
import 'shared_areas_test.dart' show exchange, ticking;

void main() {
  group('A pause (obf-1378)', () {
    late DateTime now;
    late Store store;
    late Notes notes;
    late Routines routines;
    late Alarms alarms;

    setUp(() {
      // 13:00 on Monday, 5 January 2026, in Europe (winter time, +1).
      now = DateTime.utc(2026, 1, 5, 12);
      store = Store.inMemory(clock: () => now);
      notes = Notes(store);
      routines = Routines(store);
      alarms = Alarms(store);
    });
    tearDown(() => store.close());

    /// Every day from 1 January 2026 at 08:00 and 20:00.
    Routine pills() => routines.spawn(
      notes.capture('pills').id,
      Schedule(
        start: Day(2026, 1, 1),
        times: [at(8), at(20)],
        rule: Recurrence.parse('FREQ=DAILY'),
      ),
    );

    /// Every Tuesday from 6 January 2026, all day.
    Routine bins() => routines.spawn(
      notes.capture('bins').id,
      Schedule(start: Day(2026, 1, 6), rule: Recurrence.parse('FREQ=WEEKLY')),
    );

    List<String> rung(String id) => [
      for (final a in alarms.plan(europe))
        if (a.routineId == id) a.occurrence.key,
    ];

    List<String> missed(String id) => [
      for (final m in alarms.missed(europe).routines)
        if (m.routine.id == id)
          for (final o in m.missed) o.occurrence.key,
    ];

    List<String> history(String id) => [
      for (final e in routines.history(routines.byId(id)!, europe).entries)
        '${e.occurrence.key} ${e.status.name}',
    ];

    List<String> keysOf(List<AgendaRow> rows) => [
      for (final row in rows) row.occurrence.key,
    ];

    group('kept', () {
      test('holds until Unpause; the same again writes nothing', () {
        final id = pills().id;
        expect(routines.pauseOf(id, europe), isNull);
        routines.pause(id, europe);
        final held = routines.pauseOf(id, europe)!;
        expect(held.from, now);
        expect(held.backOn, isNull);
        expect(
          store.current(PersonSettingKeys.entity, RoutinePauseKeys.pause(id)),
          RoutinePauseKeys.on,
        );
        var written = store.allEntries().length;
        routines.pause(id, europe);
        expect(store.allEntries().length, written);

        // A month later it still holds; Unpause ends it at once.
        now = DateTime.utc(2026, 2, 5, 12);
        expect(routines.pauseOf(id, europe), isNotNull);
        routines.unpause(id, europe);
        expect(routines.pauseOf(id, europe), isNull);
        expect(
          store.current(PersonSettingKeys.entity, RoutinePauseKeys.pause(id)),
          RoutinePauseKeys.off,
        );
        written = store.allEntries().length;
        routines.unpause(id, europe);
        expect(store.allEntries().length, written);
      });

      test('until a day, it ends at the midnight that day begins with', () {
        final id = pills().id;
        routines.pause(id, europe, backOn: Day(2026, 1, 9));
        expect(routines.pauseOf(id, europe)?.backOn, Day(2026, 1, 9));
        // 23:59 on Thursday in Europe, then midnight.
        now = DateTime.utc(2026, 1, 8, 22, 59);
        expect(routines.pauseOf(id, europe), isNotNull);
        now = DateTime.utc(2026, 1, 8, 23);
        expect(routines.pauseOf(id, europe), isNull);
        expect(rung(id).first, '2026-01-09T08:00');
      });

      test('a Reminder, one in the trash and a day not after today are '
          'refused', () {
        final dentist = routines.spawn(
          notes.capture('dentist').id,
          Schedule(start: Day(2026, 1, 7), times: [at(10)]),
        );
        expect(() => routines.pause(dentist.id, europe), throwsArgumentError);
        // Written all the same, as a modified app would: it rings.
        store.append(
          PersonSettingKeys.entity,
          RoutinePauseKeys.pause(dentist.id),
          RoutinePauseKeys.on,
        );
        expect(routines.pauseOf(dentist.id, europe), isNull);
        expect(rung(dentist.id), ['2026-01-07T10:00']);

        final id = pills().id;
        for (final day in [Day(2026, 1, 4), Day(2026, 1, 5)]) {
          expect(
            () => routines.pause(id, europe, backOn: day),
            throwsArgumentError,
          );
        }
        routines.pause(id, europe, backOn: Day(2026, 1, 6));
        final bins = pills().id;
        routines.trash(bins);
        expect(() => routines.pause(bins, europe), throwsArgumentError);
        expect(
          () => routines.pause('routine:none', europe),
          throwsArgumentError,
        );
      });

      test('a value no app writes ends a pause and starts none', () {
        final id = pills().id;
        void raw(String value) => store.append(
          PersonSettingKeys.entity,
          RoutinePauseKeys.pause(id),
          value,
        );
        for (final value in [
          '2027-1-9',
          'yes',
          '2027-02-30',
          '2026-01-09T00:00:00.000Z',
        ]) {
          raw(value);
          expect(routines.pauseOf(id, europe), isNull, reason: value);
        }
        raw(RoutinePauseKeys.on);
        now = DateTime.utc(2026, 1, 6, 12);
        raw('Rude');
        expect(routines.pauseOf(id, europe), isNull);
        final kept = routines.pauses.byRoutine[id]!.single;
        expect(kept.ended, now);
      });
    });

    group('the plans', () {
      test('leave out what starts in it and keep what began before', () {
        final id = pills().id;
        routines.setHeadsUps(id, [60]);
        // Tuesday 09:00, back on Friday.
        now = DateTime.utc(2026, 1, 6, 8);
        routines.pause(id, europe, backOn: Day(2026, 1, 9));
        // This morning's began before: it Re-nags on; the next rings
        // Friday.
        expect(rung(id).take(2).toList(), [
          '2026-01-06T08:00',
          '2026-01-09T08:00',
        ]);
        expect(
          alarms.headsUps(europe).first.occurrence.key,
          '2026-01-09T08:00',
        );
        final agenda = routines.agenda(europe);
        expect(keysOf(agenda.todayRows), ['2026-01-06T08:00']);
        expect(agenda.tomorrowRows, isEmpty);
        // Its notifications showing may close.
        expect(
          alarms.recentlyDone(europe),
          contains((id, Occurrence(Day(2026, 1, 7), at(8)))),
        );

        // Friday 13:00: only what began before the pause was Missed.
        now = DateTime.utc(2026, 1, 9, 12);
        expect(missed(id), ['2026-01-06T08:00', '2026-01-05T20:00']);
        expect(
          [
            for (final o in alarms.openOf(routines.byId(id)!.noteId, europe))
              '${o.occurrence.key} ${o.missed}',
          ],
          ['2026-01-09T08:00 false'],
        );
        expect(history(id), [
          '2026-01-05T20:00 missed',
          '2026-01-06T08:00 missed',
          '2026-01-09T08:00 open',
          '2026-01-09T20:00 coming',
        ]);
        final week = routines.history(routines.byId(id)!, europe).thisWeek;
        expect((week.done, week.missed, week.skipped), (0, 2, 0));
        expect(keysOf(routines.agenda(europe).todayRows), [
          '2026-01-09T08:00',
          '2026-01-09T20:00',
        ]);
      });

      test('what is Done in it stays Done', () {
        final id = pills().id;
        routines.markDone(id, Occurrence(Day(2026, 1, 6), at(8)));
        routines.pause(id, europe, backOn: Day(2026, 1, 8));
        now = DateTime.utc(2026, 1, 6, 12);
        expect(history(id), contains('2026-01-06T08:00 done'));
        expect(
          history(id).where((e) => e.startsWith('2026-01-06T20:00')),
          isEmpty,
        );
        expect(keysOf(routines.agenda(europe).todayRows), ['2026-01-06T08:00']);
      });

      test('Unpause and a later pause keep what an earlier one left out', () {
        final id = pills().id;
        now = DateTime.utc(2026, 1, 6, 8);
        routines.pause(id, europe);
        // Thursday 13:00: Unpause.
        now = DateTime.utc(2026, 1, 8, 12);
        routines.unpause(id, europe);
        now = DateTime.utc(2026, 1, 9, 12);
        const left = [
          '2026-01-08T20:00',
          '2026-01-06T08:00',
          '2026-01-05T20:00',
        ];
        expect(missed(id), left);
        // Paused again, until Unpause: the first pause still leaves out
        // what started in it.
        routines.pause(id, europe);
        expect(routines.pauses.byRoutine[id], hasLength(2));
        expect(missed(id), left);
      });

      test('the month calendar leaves out what starts in it unless it is '
          'Done', () {
        final id = bins().id;
        routines.markDone(id, Occurrence(Day(2026, 1, 13)));
        routines.pause(id, europe, backOn: Day(2026, 1, 20));
        expect(
          [
            for (final MapEntry(:key, :value)
                in routines.monthMarks(2026, 1, europe).entries)
              for (final row in value)
                if (row.routine.id == id) '$key',
          ],
          ['2026-01-13', '2026-01-20', '2026-01-27'],
        );
      });

      test('the next Occurrences start after it, and none follow a pause '
          'until Unpause', () {
        final id = pills().id;
        List<String> next() => [
          for (final o in routines.nextRunning(
            routines.byId(id)!,
            Day(2026, 1, 5),
            3,
            europe,
          ))
            o.key,
        ];
        expect(next(), [
          '2026-01-05T08:00',
          '2026-01-05T20:00',
          '2026-01-06T08:00',
        ]);
        routines.pause(id, europe, backOn: Day(2026, 1, 9));
        // This morning's began before it.
        expect(next(), [
          '2026-01-05T08:00',
          '2026-01-09T08:00',
          '2026-01-09T20:00',
        ]);
        routines.pause(id, europe);
        expect(next(), ['2026-01-05T08:00']);
      });

      test('what Tomorrow added counts among the next Occurrences, and is '
          'left out in it too', () {
        final id = bins().id;
        routines
          ..tomorrow(id, Occurrence(Day(2026, 1, 6)))
          ..tomorrow(id, Occurrence(Day(2026, 1, 13)))
          ..pause(id, europe, backOn: Day(2026, 1, 8));
        expect(
          [
            for (final o in routines.nextRunning(
              routines.byId(id)!,
              Day(2026, 1, 5),
              3,
              europe,
            ))
              o.key,
          ],
          ['2026-01-13', '2026-01-14', '2026-01-20'],
        );
      });

      test('an edit previews without what starts in it; one into a '
          'Reminder is not paused', () {
        final routine = pills();
        routines.pause(routine.id, europe, backOn: Day(2026, 1, 9));
        final pauses = routines.pauses;
        List<String> preview(Schedule schedule) => [
          for (final o in pauses.nextOf(
            routine,
            schedule,
            Day(2026, 1, 6),
            3,
            europe,
            store.allDayFrom,
          ))
            o.key,
        ];
        expect(
          preview(
            Schedule(
              start: Day(2026, 1, 1),
              times: [at(9)],
              rule: Recurrence.parse('FREQ=DAILY'),
            ),
          ),
          ['2026-01-09T09:00', '2026-01-10T09:00', '2026-01-11T09:00'],
        );
        expect(preview(Schedule(start: Day(2026, 1, 7), times: [at(9)])), [
          '2026-01-07T09:00',
        ]);
      });
    });

    test('an AI Task never writes one', () {
      final id = pills().id;
      final task = store.openAiTask();
      for (final value in [
        RoutinePauseKeys.on,
        RoutinePauseKeys.off,
        '2026-01-09',
      ]) {
        expect(
          () => store.drafting(
            task,
            () => store.append(
              PersonSettingKeys.entity,
              RoutinePauseKeys.pause(id),
              value,
            ),
          ),
          throwsA(isA<AiDraftRefused>()),
          reason: value,
        );
      }
      expect(store.aiReview(task), isEmpty);
      expect(routines.pauseOf(id, europe), isNull);
    });

    test('Ask reads it, only while it holds', () {
      final id = pills().id;
      Map<String, Object?> listed() {
        final out = store.askTool('list_routines', const {}, europe);
        final listed = jsonDecode(out.text) as List<Object?>;
        return (listed.single as Map).cast<String, Object?>();
      }

      expect(listed().containsKey('paused'), isFalse);
      expect(listed().containsKey('backOn'), isFalse);
      routines.pause(id, europe, backOn: Day(2026, 1, 9));
      expect(listed()['paused'], isTrue);
      expect(listed()['backOn'], '2026-01-09');
      routines.pause(id, europe);
      expect(listed()['paused'], isTrue);
      expect(listed().containsKey('backOn'), isFalse);
    });
  });

  group('A pause between Devices (obf-1378)', () {
    late DateTime Function() clock;
    late Store ann;
    late Routine bins;
    late String area;

    setUp(() {
      clock = ticking();
      ann = device(clock, 'Ann');
      area = ann.share(Places(ann).addArea('Household').id);
      bins = Routines(ann).spawn(
        Notes(ann).capture('Bins out', place: area).id,
        Schedule(
          start: Day.today(clock(), europe),
          times: [at(20)],
          rule: Recurrence.parse('FREQ=DAILY'),
        ),
      );
    });

    test("what another person's Device wrote counts for nothing", () {
      final ben = device(clock, 'Ben');
      exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
      // As a modified app would: Ben slips a pause of Ann's Routine into
      // her log.
      final forged = ben.append(
        PersonSettingKeys.entity,
        RoutinePauseKeys.pause(bins.id),
        RoutinePauseKeys.on,
      );
      ann.applyEntries([forged], verifiedDevice: ben.deviceId);
      expect(Routines(ann).pauses.byRoutine, isEmpty);
      expect(Routines(ann).pauseOf(bins.id, europe), isNull);
    });

    test('in a Shared Area it is this person\'s alone', () {
      final ben = device(clock, 'Ben');
      exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
      Routines(ann).pause(bins.id, europe);
      expect(Alarms(ann).plan(europe), isEmpty);
      exchange(ben, ann);
      expect(ben.loggedHistory(PersonSettingKeys.entity), isEmpty);
      expect(Routines(ben).pauseOf(bins.id, europe), isNull);
      expect(
        Alarms(ben).plan(europe).where((a) => a.routineId == bins.id),
        isNotEmpty,
      );
    });
  });
}
