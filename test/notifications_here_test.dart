import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/agenda_reader.dart';
import 'package:oldbrainfix/src/notifications_here.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

void main() {
  late Store store;
  var now = DateTime(2026, 10, 20, 6);
  DateTime wall(DateTime utc) => utc.toLocal();

  setUp(() {
    now = DateTime(2026, 10, 20, 6);
    store = Store.inMemory(clock: () => now);
  });
  tearDown(() => store.close());

  List<Day> missedDays() => [
    for (final routine in readAgenda(
      store,
      wall,
      UnitSystem.metric,
    ).missed.routines)
      for (final m in routine.missed) m.occurrence.day,
  ];

  group('Notifications on this phone (obf-1261)', () {
    test('leave out of the Missed Summary what became Missed while they '
        'were off, and keep what came before and after', () {
      Routines(store).create(
        'pills',
        Schedule(
          start: Day(2026, 10, 20),
          times: [ClockTime(8, 0)],
          rule: Recurrence.parse('FREQ=DAILY'),
        ),
      );
      now = DateTime(2026, 10, 21, 12);
      setNotificationsHere(store, false);
      expect(store.alertsOn, isFalse);
      now = DateTime(2026, 10, 23, 12);
      setNotificationsHere(store, true);
      expect(store.alertsOn, isTrue);
      now = DateTime(2026, 10, 24, 9);
      // The 21st's and the 22nd's became Missed while they were off.
      expect(missedDays(), [Day(2026, 10, 23), Day(2026, 10, 20)]);
      expect(
        store.allEntries().where((e) => e.field.startsWith('alerts')),
        isEmpty,
        reason: 'kept on this Device, never logged',
      );
    });

    test('leave out what becomes Missed while they are off', () {
      Routines(store).create(
        'pills',
        Schedule(
          start: Day(2026, 10, 20),
          times: [ClockTime(8, 0)],
          rule: Recurrence.parse('FREQ=DAILY'),
        ),
      );
      now = DateTime(2026, 10, 22, 12);
      setNotificationsHere(store, false);
      now = DateTime(2026, 10, 24, 9);
      expect(missedDays(), [Day(2026, 10, 21), Day(2026, 10, 20)]);
    });

    test('switching to what they are changes nothing', () {
      setNotificationsHere(store, true);
      expect(store.localSetting('alertsOffSpans'), isNull);
      expect(store.localSetting('alertsOff'), isNull);
    });
  });
}
