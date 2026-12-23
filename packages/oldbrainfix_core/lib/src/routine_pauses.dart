/// Pausing a Routine (obf-1378, ADR 0091): the person's own, on their
/// settings, and the plans have no Occurrence in it.
library;

import 'alarms.dart';
import 'device_settings.dart';
import 'entry.dart';
import 'person_settings.dart';
import 'profiles.dart';
import 'routines.dart';
import 'schedule.dart';
import 'store.dart';

/// Where a pause lies in the log (obf-1378, ADR 0091): on the person's
/// settings ([PersonSettingKeys.entity]), one field per Routine, so it
/// goes to the user's own Devices only and only what they wrote counts.
abstract final class RoutinePauseKeys {
  /// The field of the Routine [routineId]'s pauses. Each entry of it
  /// starts a pause at its date, [on] until Unpause or a Day as written
  /// (`2027-01-11`), the first day it runs again, or ends the one before
  /// it at its date: [off] as Unpause writes it, and any other value.
  static String pause(String routineId) => '$prefix$routineId';

  static const prefix = 'pause@';

  /// Paused until Unpause.
  static const on = 'on';

  /// What Unpause writes.
  static const off = 'off';
}

/// One pause of a Routine, on the log's dates: from [from], when the entry
/// that paused it was dated, to the midnight [backOn] begins with, or to
/// [ended], when the next entry of its field was dated, whichever comes
/// first; on while both are null.
class RoutinePause {
  final DateTime from;

  /// The first day it runs again; null until Unpause.
  final Day? backOn;

  /// When the next entry ended it; null while none did.
  final DateTime? ended;

  const RoutinePause({required this.from, this.backOn, this.ended});

  /// When it ends on [wallClock]: at the midnight [backOn] begins with, or
  /// at [ended] when that came first; null while it lasts until Unpause.
  DateTime? until(WallClock wallClock) {
    final end = ended;
    final day = backOn;
    if (day == null) return end;
    final back = instantOf(day, ClockTime(0, 0), wallClock);
    return end != null && end.isBefore(back) ? end : back;
  }

  /// Whether [instant] lies in it on [wallClock], its start included.
  bool holds(DateTime instant, WallClock wallClock) {
    final at = instant.toUtc();
    if (at.isBefore(from)) return false;
    final end = until(wallClock);
    return end == null || at.isBefore(end);
  }

  @override
  String toString() =>
      'paused from ${from.toIso8601String()}'
      '${backOn == null ? '' : ', back on $backOn'}'
      '${ended == null ? '' : ', ended ${ended?.toIso8601String()}'}';
}

/// The person's pauses (obf-1378, CONTEXT.md, Pause), by Routine: an
/// Occurrence that starts in one of its Routine's is not there for the
/// plans. It neither rings, Re-nags nor warns ahead, is not on the
/// Agenda, never Missed and left out of the Adherence; one that began
/// before the pause stays as it is. Each Device ends a pause at the
/// midnight its back-on day begins with on its own wall clock.
class RoutinePauses {
  /// Each Routine's pauses, the oldest first, by Routine id.
  final Map<String, List<RoutinePause>> byRoutine;

  const RoutinePauses([this.byRoutine = const {}]);

  /// No pause at all.
  static const none = RoutinePauses();

  /// The pauses of [routine]; none for a Reminder, which is never
  /// paused, also when it was a Routine when it was.
  List<RoutinePause> of(Routine routine) =>
      routine.isReminder ? const [] : byRoutine[routine.id] ?? const [];

  /// The pause of [routine] [instant] lies in on [wallClock]; null when
  /// none.
  RoutinePause? holding(
    Routine routine,
    DateTime instant,
    WallClock wallClock,
  ) {
    for (final pause in of(routine)) {
      if (pause.holds(instant, wallClock)) return pause;
    }
    return null;
  }

  /// Whether what of [routine] starts at [start] lies in one of its
  /// pauses on [wallClock], so the plans leave it out.
  bool holds(Routine routine, DateTime start, WallClock wallClock) =>
      holding(routine, start, wallClock) != null;

  /// Whether [occurrence] of [routine] starts in one of its pauses on
  /// [wallClock], an all-day one at [allDayFrom] as the alarm plan has it.
  bool holdsOccurrence(
    Routine routine,
    Occurrence occurrence,
    WallClock wallClock,
    ClockTime allDayFrom,
  ) {
    if (of(routine).isEmpty) return false;
    final start = startOf(occurrence, allDayFrom);
    return holds(
      routine,
      instantOf(start.day, start.time, wallClock),
      wallClock,
    );
  }

  /// The first [count] Occurrences of [schedule] on [from] or after it,
  /// within [Schedule.lookAheadYears], those that start in a pause of
  /// [routine] on [wallClock] left out, Done or not, an all-day one's at
  /// [allDayFrom] (obf-1378): none after the start of a pause until
  /// Unpause. [schedule] is the Routine's own or an edit of it, as the
  /// Routine editor previews; one that happens once is a Reminder's,
  /// which is never paused.
  List<Occurrence> nextOf(
    Routine routine,
    Schedule schedule,
    Day from,
    int count,
    WallClock wallClock,
    ClockTime allDayFrom,
  ) {
    final pauses = of(routine);
    if (schedule.once || pauses.isEmpty) return schedule.next(from, count);
    // A pause until Unpause holds all that starts after the day it began.
    Day? to;
    for (final pause in pauses) {
      if (pause.until(wallClock) != null) continue;
      final day = Day.today(pause.from, wallClock);
      if (to == null || day < to) to = day;
    }
    return schedule.nextKept(
      from,
      count,
      (occurrence) =>
          !holdsOccurrence(routine, occurrence, wallClock, allDayFrom),
      to: to,
    );
  }
}

/// Pausing and unpausing Routines for this person (obf-1378).
extension RoutinePausing on Routines {
  /// The person's pauses, as the user's own Devices wrote them: of each
  /// Routine's field every entry, in the log's order, starts a pause at
  /// its date or ends the one before it there. What another person's
  /// Device wrote counts for nothing; a value no app writes ends a pause
  /// and starts none.
  RoutinePauses get pauses => store.workedOut(RoutinePauses, () {
    final own = <String, bool>{};
    final byField = <String, List<Entry>>{};
    for (final e in store.loggedHistory(PersonSettingKeys.entity)) {
      if (!e.field.startsWith(RoutinePauseKeys.prefix)) continue;
      if (!own.putIfAbsent(e.device, () => store.writtenByOwn(e.device))) {
        continue;
      }
      (byField[e.field] ??= []).add(e);
    }
    final byRoutine = <String, List<RoutinePause>>{};
    for (final MapEntry(key: field, value: entries) in byField.entries) {
      entries.sort(Store.latestWins);
      final found = <RoutinePause>[];
      ({DateTime from, Day? backOn})? open;
      for (final e in entries) {
        final at = e.date.toUtc();
        if (open != null && at.isAfter(open.from)) {
          found.add(
            RoutinePause(from: open.from, backOn: open.backOn, ended: at),
          );
        }
        open = switch (e.value) {
          RoutinePauseKeys.on => (from: at, backOn: null),
          final text? => switch (Day.tryParse(text)) {
            final day? when '$day' == text => (from: at, backOn: day),
            _ => null,
          },
          null => null,
        };
      }
      if (open != null) {
        found.add(RoutinePause(from: open.from, backOn: open.backOn));
      }
      if (found.isEmpty) continue;
      byRoutine[field.substring(RoutinePauseKeys.prefix.length)] = found;
    }
    return RoutinePauses(byRoutine);
  });

  /// The pause the Routine [id] is in at the store's now, on [wallClock],
  /// for its line ("Back on 11 Jan", "Paused"); null when it runs.
  RoutinePause? pauseOf(String id, WallClock wallClock) {
    final routine = byId(id);
    if (routine == null) return null;
    return pauses.holding(routine, store.clock(), wallClock);
  }

  /// Pauses the Routine [id] for this person alone, from now until the
  /// midnight [backOn] begins with on each of their Devices, or until
  /// [unpause] when it is null. While it is paused already this sets
  /// when it comes back; the same again writes nothing. Throws
  /// [ArgumentError] for an id that is no Routine or one in the trash,
  /// for a Reminder, and for a [backOn] not after today on [wallClock].
  void pause(String id, WallClock wallClock, {Day? backOn}) {
    final routine = byId(id);
    if (routine == null || routine.isTrashed) {
      throw ArgumentError.value(id, 'id', 'not a Routine');
    }
    if (routine.isReminder) {
      throw ArgumentError.value(id, 'id', 'a Reminder, which is never paused');
    }
    final now = store.clock();
    if (backOn != null && !(backOn > Day.today(now, wallClock))) {
      throw ArgumentError.value(backOn, 'backOn', 'not after today');
    }
    final held = pauses.holding(routine, now, wallClock);
    if (held != null && held.ended == null && held.backOn == backOn) return;
    store.append(
      PersonSettingKeys.entity,
      RoutinePauseKeys.pause(id),
      backOn == null ? RoutinePauseKeys.on : '$backOn',
    );
  }

  /// The first [count] Occurrences of [routine] on [from] or after it,
  /// those Tomorrow added among them, as [RoutinePauses.nextOf] leaves
  /// them with the person's pauses on [wallClock] at this Device's
  /// all-day time (obf-1378): what a Session's card tells its next run
  /// from. Done and skipped ones stay.
  List<Occurrence> nextRunning(
    Routine routine,
    Day from,
    int count,
    WallClock wallClock,
  ) {
    final pauses = this.pauses;
    final allDay = pauses.of(routine).isEmpty
        ? DeviceSettings.defaultAllDayFrom
        : store.allDayFrom;
    final kept = [
      ...pauses.nextOf(
        routine,
        routine.schedule,
        from,
        count,
        wallClock,
        allDay,
      ),
      for (final occurrence in routine.moved)
        if (!(occurrence.day < from) &&
            !pauses.holdsOccurrence(routine, occurrence, wallClock, allDay))
          occurrence,
    ]..sort();
    return kept.take(count).toList();
  }

  /// Unpause: the pause the Routine [id] is in ends now, on all of this
  /// person's Devices; what starts from now on is there again, and what
  /// started in the pause stays left out. Nothing while it is not paused.
  void unpause(String id, WallClock wallClock) {
    final routine = byId(id);
    if (routine == null) return;
    if (pauses.holding(routine, store.clock(), wallClock) == null) return;
    store.append(
      PersonSettingKeys.entity,
      RoutinePauseKeys.pause(id),
      RoutinePauseKeys.off,
    );
  }
}
