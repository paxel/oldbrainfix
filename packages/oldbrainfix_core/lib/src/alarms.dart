/// The alarm plan (ADR 0004): which alarms should exist on this Device,
/// as a pure function of the Routines, now, the wall clock and this
/// Device's snoozes. The platform's alarm layer only arms what it is
/// handed.
library;

import 'dart:convert';

import 'changes_nudges.dart';
import 'device_settings.dart';
import 'notes.dart';
import 'nudges.dart';
import 'person_settings.dart';
import 'routine_pauses.dart';
import 'routines.dart';
import 'schedule.dart';
import 'shared_areas.dart';
import 'store.dart';

/// How many days ahead the plan looks. The platform keeps the whole
/// plan and arms one alarm after the other, so alarms keep coming for
/// this long even when the app is never opened.
const alarmHorizonDays = 30;

/// At most this many alarms per Routine, so a Routine due every few
/// minutes cannot crowd out the others.
const alarmsPerRoutine = 128;

/// At most this many alarms in all, the soonest first.
const alarmLimit = 2000;

/// After how many ignored Re-nags Escalation starts when it is turned on
/// for a Routine.
const defaultEscalation = 3;

/// The instant [day] at [time] is on [wallClock]. A time the clock shows
/// twice (when daylight saving ends) fires once, at the first; a time it
/// skips (when daylight saving starts) fires at the next valid instant,
/// the moment the clock jumps past it.
DateTime instantOf(Day day, ClockTime time, WallClock wallClock) {
  final target = DateTime.utc(
    day.year,
    day.month,
    day.day,
    time.hour,
    time.minute,
  );
  DateTime wallOf(DateTime utc) {
    final wall = wallClock(utc.toUtc());
    return DateTime.utc(
      wall.year,
      wall.month,
      wall.day,
      wall.hour,
      wall.minute,
      wall.second,
      wall.millisecond,
    );
  }

  Duration offsetAt(DateTime utc) => wallOf(utc).difference(utc);
  // The offsets a day before and a day after: equal on most days, the
  // two sides of a switch on the day of one.
  const day1 = Duration(days: 1);
  final before = offsetAt(target.subtract(day1));
  final after = offsetAt(target.add(day1));
  final hits = {
    for (final offset in [before, after]) target.subtract(offset),
  }.where((t) => wallOf(t) == target).toList()..sort();
  if (hits.isNotEmpty) return hits.first;
  // Skipped: find where the clock jumps, between the instant that still
  // shows an earlier time and the one that already shows a later one.
  var lo = target.subtract(after).millisecondsSinceEpoch;
  var hi = target.subtract(before).millisecondsSinceEpoch;
  if (lo >= hi) return DateTime.fromMillisecondsSinceEpoch(hi, isUtc: true);
  while (hi - lo > 1) {
    final mid = lo + (hi - lo) ~/ 2;
    final shown = wallOf(DateTime.fromMillisecondsSinceEpoch(mid, isUtc: true));
    if (shown.isBefore(target)) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return DateTime.fromMillisecondsSinceEpoch(hi, isUtc: true);
}

/// A moment on the wall clock.
typedef WallMoment = ({Day day, ClockTime time});

/// When [occurrence] starts: at its time, an all-day one at
/// [allDayFrom], this Device's [DeviceSettings.allDayFrom].
WallMoment startOf(Occurrence occurrence, ClockTime allDayFrom) =>
    (day: occurrence.day, time: occurrence.time ?? allDayFrom);

/// When [occurrence] counts as Missed unless it is Done (CONTEXT.md):
/// when [next], the Occurrence after it, starts (an all-day one at the
/// start of its day, so it never nags through the night); at midnight
/// after its day when there is no next one, as for a Reminder.
WallMoment missedFrom(Occurrence occurrence, Occurrence? next) => next == null
    ? (day: occurrence.day.addDays(1), time: ClockTime(0, 0))
    : (day: next.day, time: next.time ?? ClockTime(0, 0));

/// One Occurrence of a Routine placed in time: when it starts and when
/// it counts as Missed.
class _Timed {
  final Occurrence occurrence;
  final DateTime start;
  final WallMoment ends;
  final DateTime endsAt;

  _Timed(this.occurrence, this.start, this.ends, this.endsAt);
}

/// The Occurrences of [routine] from [from] to [to] that were asked for
/// (due at or after [Routine.scheduledAt]), placed on [wallClock]; those
/// Tomorrow added among them, each counting as the next one of the one
/// before it.
List<_Timed> _timed(
  Routine routine,
  Day from,
  Day to,
  WallClock wallClock,
  ClockTime allDayFrom,
) {
  final occurrences = routine.between(from, to);
  final after = routine.firstFrom(to.addDays(1));
  final since = routine.scheduledAt;
  final timed = <_Timed>[];
  for (var i = 0; i < occurrences.length; i++) {
    final next = i + 1 < occurrences.length ? occurrences[i + 1] : after;
    final t = _place(occurrences[i], next, wallClock, allDayFrom);
    if (since == null || !t.start.isBefore(since)) timed.add(t);
  }
  return timed;
}

_Timed _place(
  Occurrence occurrence,
  Occurrence? next,
  WallClock wallClock,
  ClockTime allDayFrom,
) {
  final start = startOf(occurrence, allDayFrom);
  final ends = missedFrom(occurrence, next);
  return _Timed(
    occurrence,
    instantOf(start.day, start.time, wallClock),
    ends,
    instantOf(ends.day, ends.time, wallClock),
  );
}

/// A stretch of time from [from] up to, not including, [until].
typedef QuietStretch = ({DateTime from, DateTime until});

/// The person's quiet days (obf-1044, CONTEXT.md, Quiet day): each Day
/// made quiet, with when End was tapped on it, or null while it lasts to
/// midnight. On a quiet day nothing notifies: what starts on it rings,
/// Re-nags and warns ahead nowhere, and what is still undone at its
/// midnight counts as skipped. Each Device ends it at midnight on its own
/// wall clock.
class QuietDays {
  /// End of each quiet Day: the moment End was tapped, or null.
  final Map<Day, DateTime?> ends;

  const QuietDays([this.ends = const {}]);

  /// No quiet day at all.
  static const none = QuietDays();

  /// The quiet stretch of [day] on [wallClock]: from the start of the day
  /// to midnight after it, or to End when that came first; null when
  /// [day] is not quiet or End came before it began.
  QuietStretch? stretchOf(Day day, WallClock wallClock) {
    if (!ends.containsKey(day)) return null;
    final from = instantOf(day, ClockTime(0, 0), wallClock);
    final midnight = instantOf(day.addDays(1), ClockTime(0, 0), wallClock);
    final end = ends[day]?.toUtc();
    final until = end != null && end.isBefore(midnight) ? end : midnight;
    return until.isAfter(from) ? (from: from, until: until) : null;
  }

  /// The quiet stretch [instant] lies in on [wallClock]; null when none.
  QuietStretch? holding(DateTime instant, WallClock wallClock) {
    final stretch = stretchOf(Day.today(instant, wallClock), wallClock);
    if (stretch == null) return null;
    final at = instant.toUtc();
    return !at.isBefore(stretch.from) && at.isBefore(stretch.until)
        ? stretch
        : null;
  }

  /// When what starts at [start] counts as skipped unless it is Done: at
  /// midnight after its quiet day, on [wallClock]; null when [start] lies
  /// in no quiet stretch, so it rings as ever.
  DateTime? settlesAt(DateTime start, WallClock wallClock) =>
      holding(start, wallClock) == null
      ? null
      : instantOf(
          Day.today(start, wallClock).addDays(1),
          ClockTime(0, 0),
          wallClock,
        );
}

/// What [PlannedAlarm.sound] starts with when it names a shipped sound,
/// the name after it (obf-1256).
const shippedSoundPrefix = 'shipped:';

/// The shipped sound [planned], a [PlannedAlarm.sound], names: one of
/// [shippedSounds]; null when it names none, or a name not known here.
String? shippedSoundOf(String? planned) {
  if (planned == null || !planned.startsWith(shippedSoundPrefix)) return null;
  final name = planned.substring(shippedSoundPrefix.length);
  return shippedSounds.contains(name) ? name : null;
}

/// What a [PlannedAlarm] rings in place of a sound of one's own whose
/// bytes are not here (obf-1258): the app's own chime, as where the file
/// cannot play.
const ownSoundMissing = '${shippedSoundPrefix}chime';

/// Why an alarm fires.
enum AlarmKind {
  /// An Occurrence is due.
  occurrence,

  /// An Occurrence snoozed from its notification is due again.
  snooze,
}

/// One alarm that should exist. While its Occurrence is not Done it
/// fires at [at] and then Re-nags every [renag], up to [endsAt], when
/// the Occurrence counts as Missed. With [escalation] on, every firing
/// from [escalatesAt] on is a full-screen alarm with sound. A firing in
/// [quiet] shows without sound ([silentAt]); every other one, but an
/// escalated one, rings with [sound].
class PlannedAlarm {
  final AlarmKind kind;
  final String routineId;
  final Occurrence occurrence;

  /// When it fires first, in UTC; past for an Occurrence still Re-nagging.
  final DateTime at;

  /// The wall-clock moment an Occurrence alarm fires at, so the platform
  /// re-arms it at the same local time after a time-zone change; null
  /// for a snooze, which waits a fixed time.
  final WallMoment? wall;

  /// How often it fires again while ignored.
  final Duration renag;

  /// After how many ignored Re-nags it becomes a full-screen alarm; null
  /// when its Routine does not escalate.
  final int? escalation;

  /// When the Occurrence counts as Missed and the alarm stops, on the
  /// wall clock and as the instant [endsAt].
  final WallMoment ends;
  final DateTime endsAt;

  /// The Quiet Hours its firings show without sound or vibration in
  /// (obf-1045); null when they are off or its Routine escalates, which
  /// rings with sound from its first ring.
  final QuietHours? quiet;

  /// The name the Note the Routine links back to is shown by
  /// ([Note.shownName], obf-1049), its covered text as dots (obf-1190),
  /// as a lock screen shows it; null when it is gone.
  final String? text;

  /// What that Note is titled as while [text] is empty ([Note.wordless]).
  final Wordless wordless;

  /// The name of the file it goes by as [Wordless.file]
  /// ([Note.wordlessName]); empty otherwise.
  final String wordlessName;

  /// The sound it rings with, as this Device names it: the one its sound
  /// picker chose ([DeviceSettings.alarmSound]); null for the app's own
  /// sound (obf-1255). For a Routine with a Ring of its own, the shipped
  /// sound it names, [shippedSoundPrefix] and its name (obf-1256), or its
  /// sound of one's own, [RoutineKeys.ownSoundPrefix] and its hash
  /// ([ownSoundOf], obf-1258). An escalated firing keeps the system's
  /// alarm sound.
  final String? sound;

  const PlannedAlarm({
    required this.kind,
    required this.routineId,
    required this.occurrence,
    required this.at,
    required this.wall,
    required this.renag,
    this.escalation,
    required this.ends,
    required this.endsAt,
    this.quiet,
    required this.text,
    this.wordless = Wordless.photo,
    this.wordlessName = '',
    this.sound,
  });

  /// The same alarm ringing [sound] instead.
  PlannedAlarm _ringing(String sound) => PlannedAlarm(
    kind: kind,
    routineId: routineId,
    occurrence: occurrence,
    at: at,
    wall: wall,
    renag: renag,
    escalation: escalation,
    ends: ends,
    endsAt: endsAt,
    quiet: quiet,
    text: text,
    wordless: wordless,
    wordlessName: wordlessName,
    sound: sound,
  );

  /// Names the alarm for good: one per kind and Occurrence.
  String get id => '${kind.name}:${snoozeKey(routineId, occurrence)}';

  /// When it fires first after [after]: at [at], or at a Re-nag; null
  /// when it has stopped by then. The platform's alarm layer follows the
  /// same rule.
  DateTime? firesAfter(DateTime after) {
    if (at.isAfter(after)) return at.isBefore(endsAt) ? at : null;
    final step = renag.inMilliseconds;
    final passed = after.difference(at).inMilliseconds;
    final next = at.add(Duration(milliseconds: (passed ~/ step + 1) * step));
    return next.isBefore(endsAt) ? next : null;
  }

  /// When it first fires as a full-screen alarm: the firing after the
  /// first one and [escalation] Re-nags went ignored, counted from [at],
  /// so a snooze starts the count anew. Null when it does not escalate
  /// or stops before. The platform's alarm layer follows the same rule.
  DateTime? get escalatesAt {
    final after = escalation;
    if (after == null) return null;
    final first = at.add(renag * (after + 1));
    return first.isBefore(endsAt) ? first : null;
  }

  /// Whether it fires at [firing] without sound or vibration: [firing]
  /// lies in [quiet] on [wallClock]. The platform's alarm layer follows
  /// the same rule.
  bool silentAt(DateTime firing, WallClock wallClock) =>
      quiet?.holds(firing, wallClock) ?? false;

  @override
  String toString() =>
      '$id at ${at.toIso8601String()} every ${renag.inMinutes} min '
      'until ${endsAt.toIso8601String()}'
      '${escalation == null ? '' : ' escalating after $escalation'}'
      '${quiet == null ? '' : ' silent in $quiet'}'
      '${sound == null ? '' : ' ringing $sound'}';
}

/// The key a snooze of [occurrence] of the Routine [routineId] is kept
/// under.
String snoozeKey(String routineId, Occurrence occurrence) =>
    '$routineId@${occurrence.key}';

/// The alarms that should exist at [now]: for each Routine its
/// Occurrences that are not Done, not skipped and not yet Missed, from
/// [alarmHorizonDays] back to as far ahead, at most [alarmsPerRoutine],
/// the soonest first and at most [alarmLimit]. An Occurrence already
/// rung stays while it Re-nags. A snoozed one rings at its snooze
/// instead and Re-nags from there; a snooze reaching past when the
/// Occurrence counts as Missed is dropped. Each Re-nags at its Routine's
/// interval, else at [renag], and escalates as its Routine says. An
/// all-day Occurrence rings from [allDayFrom] (#201), or once [quiet]
/// ends when they hold that time, and has no alarm when they last
/// until it counts as Missed. Every other firing in [quiet] shows
/// without sound, but for a Routine that escalates (obf-1045).
/// [snoozes] are this Device's (ADR 0008), keyed by [snoozeKey]. An
/// Occurrence that starts on one of the [quietDays] has no alarm, and
/// one that began before the quiet stretch [now] lies in Re-nags again
/// from its end, at the first Re-nag after it (obf-1044). One that starts
/// in one of the [pauses] of its Routine has no alarm (obf-1378). Each
/// rings with its Routine's shipped sound ([Routine.sound], obf-1256) or
/// sound of one's own as stored (obf-1258), else with [sound], this
/// Device's, null for the app's own (obf-1255).
List<PlannedAlarm> alarmPlan({
  required List<(Routine, Note?)> routines,
  required Map<String, DateTime> snoozes,
  required DateTime now,
  required WallClock wallClock,
  Duration renag = DeviceSettings.defaultRenag,
  ClockTime? allDayFrom,
  QuietHours? quiet,
  QuietDays quietDays = QuietDays.none,
  RoutinePauses pauses = RoutinePauses.none,
  String? sound,
}) {
  final from = allDayFrom ?? DeviceSettings.defaultAllDayFrom;
  final today = Day.today(now, wallClock);
  final quietNow = quietDays.holding(now, wallClock);
  final alarms = <PlannedAlarm>[];
  for (final (routine, note) in routines) {
    var planned = 0;
    final timed = _timed(
      routine,
      today.addDays(-alarmHorizonDays),
      today.addDays(alarmHorizonDays),
      wallClock,
      from,
    );
    for (final t in timed) {
      if (planned >= alarmsPerRoutine) break;
      final occurrence = t.occurrence;
      if (routine.doneAt(occurrence) != null) continue;
      if (routine.skippedAt(occurrence) != null) continue;
      if (!t.endsAt.isAfter(now)) continue;
      final snoozed = snoozes[snoozeKey(routine.id, occurrence)]?.toUtc();
      if (snoozed != null && !snoozed.isBefore(t.endsAt)) continue;
      // A quiet day rings nothing of its own (obf-1044), nor does a pause
      // (obf-1378).
      if (quietDays.holding(t.start, wallClock) != null) continue;
      if (pauses.holds(routine, t.start, wallClock)) continue;
      var start = t.start;
      WallMoment? wall = startOf(occurrence, from);
      if (snoozed == null && occurrence.time == null && quiet != null) {
        // Quiet Hours win over the all-day time, not over a timed one.
        start = quiet.defer(t.start, wallClock);
        if (!start.isBefore(t.endsAt)) continue;
        if (start != t.start) {
          wall = (day: Day.of(wallClock(start)), time: quiet.end);
        }
      }
      final every = routine.renag ?? renag;
      var at = snoozed ?? start;
      if (snoozed != null) wall = null;
      if (quietNow != null && at.isBefore(quietNow.until)) {
        // Begun before today's quiet stretch: it waits the stretch out
        // and Re-nags again from the first Re-nag after it.
        final step = every.inMilliseconds;
        if (step <= 0) continue;
        final waited = quietNow.until.difference(at).inMilliseconds;
        at = at.add(Duration(milliseconds: (waited + step - 1) ~/ step * step));
        if (!at.isBefore(t.endsAt)) continue;
        if (wall != null) {
          final shown = wallClock(at);
          wall = (
            day: Day.of(shown),
            time: ClockTime(shown.hour, shown.minute),
          );
        }
      }
      alarms.add(
        PlannedAlarm(
          kind: snoozed == null ? AlarmKind.occurrence : AlarmKind.snooze,
          routineId: routine.id,
          occurrence: occurrence,
          at: at,
          wall: wall,
          renag: every,
          escalation: routine.escalation,
          ends: t.ends,
          endsAt: t.endsAt,
          // Escalation is the only way through Quiet Hours.
          quiet: routine.escalation == null ? quiet : null,
          text: note?.shownName,
          wordless: note?.wordless ?? Wordless.photo,
          wordlessName: note?.wordlessName ?? '',
          sound: switch (routine.sound) {
            final own? when ownSoundOf(own) != null => own,
            final name? => '$shippedSoundPrefix$name',
            null => sound,
          },
        ),
      );
      planned++;
    }
  }
  alarms.sort((a, b) {
    final byTime = a.at.compareTo(b.at);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  });
  return alarms.length > alarmLimit ? alarms.sublist(0, alarmLimit) : alarms;
}

/// One Heads-up that should exist (obf-1046): a single notification
/// [minutes] before [occurrence] of the Routine [routineId] starts, at
/// [at], with no Re-nag and nothing to check off. A Heads-up in [quiet]
/// shows without sound ([silentAt]).
class PlannedHeadsUp {
  final String routineId;
  final Occurrence occurrence;

  /// How long before the Occurrence's start it warns, in minutes.
  final int minutes;

  /// When it fires, in UTC.
  final DateTime at;

  /// The wall-clock moment it fires at, so the platform re-arms it at the
  /// same local time after a time-zone change.
  final WallMoment wall;

  /// When the Occurrence starts on the wall clock ([startOf]).
  final WallMoment start;

  /// This Device's Quiet Hours when they are on; null when they are off.
  /// A Heads-up never escalates, so its Routine's Escalation changes
  /// nothing.
  final QuietHours? quiet;

  /// The name the Note the Routine links back to is shown by
  /// ([Note.shownName], obf-1049), its covered text as dots (obf-1190),
  /// as a lock screen shows it; null when it is gone.
  final String? text;

  /// What that Note is titled as while [text] is empty ([Note.wordless]).
  final Wordless wordless;

  /// The name of the file it goes by as [Wordless.file]
  /// ([Note.wordlessName]); empty otherwise.
  final String wordlessName;

  const PlannedHeadsUp({
    required this.routineId,
    required this.occurrence,
    required this.minutes,
    required this.at,
    required this.wall,
    required this.start,
    this.quiet,
    required this.text,
    this.wordless = Wordless.photo,
    this.wordlessName = '',
  });

  /// Names the Heads-up for good: one per offset and Occurrence.
  String get id => 'headsUp:$minutes:${snoozeKey(routineId, occurrence)}';

  /// Whether it fires without sound or vibration: [at] lies in [quiet] on
  /// [wallClock]. The platform's alarm layer follows the same rule.
  bool silentAt(WallClock wallClock) => quiet?.holds(at, wallClock) ?? false;

  @override
  String toString() =>
      '$id at ${at.toIso8601String()}'
      '${quiet == null ? '' : ' silent in $quiet'}';
}

/// When something placed in time fires.
typedef _Firing = ({DateTime at, WallMoment wall});

/// [minutes] before [day] at [time] on the calendar, daylight saving
/// left out, so a day before 10:00 is 10:00 the day before, placed on
/// [wallClock].
_Firing _timedBefore(
  Day day,
  ClockTime time,
  int minutes,
  WallClock wallClock,
) {
  final shifted = DateTime.utc(
    day.year,
    day.month,
    day.day,
    time.hour,
    time.minute,
  ).subtract(Duration(minutes: minutes));
  final WallMoment wall = (
    day: Day.of(shifted),
    time: ClockTime(shifted.hour, shifted.minute),
  );
  return (at: instantOf(wall.day, wall.time, wallClock), wall: wall);
}

/// When something all-day rings on [day]: at [allDayFrom], or once
/// [quiet] ends when they hold that time, as the first ring of an all-day
/// Occurrence in [alarmPlan] (#201). The Heads-ups of an all-day
/// Occurrence ring so on their day (obf-1046).
_Firing _allDayRing(
  Day day,
  ClockTime allDayFrom,
  QuietHours? quiet,
  WallClock wallClock,
) {
  final at = instantOf(day, allDayFrom, wallClock);
  if (quiet != null) {
    final deferred = quiet.defer(at, wallClock);
    if (deferred != at) {
      return (
        at: deferred,
        wall: (day: Day.of(wallClock(deferred)), time: quiet.end),
      );
    }
  }
  return (at: at, wall: (day: day, time: allDayFrom));
}

/// The Heads-ups that should exist at [now] (obf-1046): for each Routine
/// its offsets ([Routines.headsUps]) before each Occurrence the alarm
/// plan looks at that is neither Done nor skipped nor snoozed, so Done,
/// Skip or a snooze before a Heads-up cancels it. A timed Occurrence's
/// Heads-up is its wall-clock start that many minutes earlier on the
/// calendar; an all-day one takes whole days only, rung on that day as
/// its all-day ring would ring ([allDayFrom], or once [quiet] ends). Each
/// lies after [now] and before its Occurrence rings; at most
/// [alarmsPerRoutine] per Routine, the soonest first and at most
/// [alarmLimit]. In [quiet] they show without sound, whether the Routine
/// escalates or not. [snoozes] are this Device's (ADR 0008), keyed by
/// [snoozeKey]. None warns of an Occurrence that starts on one of the
/// [quietDays], nor fires on one (obf-1044), nor of one that starts in
/// one of the [pauses] of its Routine (obf-1378).
List<PlannedHeadsUp> headsUpPlan({
  required List<(Routine, Note?, List<int>)> routines,
  required Map<String, DateTime> snoozes,
  required DateTime now,
  required WallClock wallClock,
  ClockTime? allDayFrom,
  QuietHours? quiet,
  QuietDays quietDays = QuietDays.none,
  RoutinePauses pauses = RoutinePauses.none,
}) {
  final from = allDayFrom ?? DeviceSettings.defaultAllDayFrom;
  final today = Day.today(now, wallClock);
  final headsUps = <PlannedHeadsUp>[];
  for (final (routine, note, minutes) in routines) {
    if (minutes.isEmpty) continue;
    var planned = 0;
    final timed = _timed(
      routine,
      today.addDays(-alarmHorizonDays),
      today.addDays(alarmHorizonDays),
      wallClock,
      from,
    );
    for (final t in timed) {
      if (planned >= alarmsPerRoutine) break;
      final occurrence = t.occurrence;
      if (routine.doneAt(occurrence) != null) continue;
      if (routine.skippedAt(occurrence) != null) continue;
      if (snoozes.containsKey(snoozeKey(routine.id, occurrence))) continue;
      if (quietDays.holding(t.start, wallClock) != null) continue;
      if (pauses.holds(routine, t.start, wallClock)) continue;
      final rings = occurrence.time == null
          ? _allDayRing(occurrence.day, from, quiet, wallClock).at
          : t.start;
      for (final offset in minutes) {
        if (planned >= alarmsPerRoutine) break;
        final time = occurrence.time;
        // An all-day one takes whole days only.
        if (time == null && offset % 1440 != 0) continue;
        final (:at, :wall) = time == null
            ? _allDayRing(
                occurrence.day.addDays(-(offset ~/ 1440)),
                from,
                quiet,
                wallClock,
              )
            : _timedBefore(occurrence.day, time, offset, wallClock);
        if (!at.isAfter(now) || !at.isBefore(rings)) continue;
        if (quietDays.holding(at, wallClock) != null) continue;
        headsUps.add(
          PlannedHeadsUp(
            routineId: routine.id,
            occurrence: occurrence,
            minutes: offset,
            at: at,
            wall: wall,
            start: startOf(occurrence, from),
            quiet: quiet,
            text: note?.shownName,
            wordless: note?.wordless ?? Wordless.photo,
            wordlessName: note?.wordlessName ?? '',
          ),
        );
        planned++;
      }
    }
  }
  headsUps.sort((a, b) {
    final byTime = a.at.compareTo(b.at);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  });
  return headsUps.length > alarmLimit
      ? headsUps.sublist(0, alarmLimit)
      : headsUps;
}

/// One Missed Occurrence and when it became Missed.
typedef MissedOccurrence = ({Occurrence occurrence, DateTime missedAt});

/// What one Routine Missed, the latest first.
class MissedRoutine {
  final Routine routine;

  /// The Note it links back to; null when it is gone.
  final Note? note;
  final List<MissedOccurrence> missed;

  const MissedRoutine({
    required this.routine,
    required this.note,
    required this.missed,
  });

  /// How often it was Missed.
  int get count => missed.length;
}

/// The Missed Summary (CONTEXT.md): what was Missed since the user last
/// tapped "seen", by Routine, the one Missed latest first.
class MissedSummary {
  final List<MissedRoutine> routines;

  /// When the next Occurrence neither Done nor skipped becomes Missed, so
  /// a screen
  /// showing the summary knows when to look again; null when none will.
  final DateTime? nextChange;

  const MissedSummary({required this.routines, required this.nextChange});

  bool get isEmpty => routines.isEmpty;

  /// How many Occurrences were Missed in all.
  int get count => routines.fold(0, (sum, r) => sum + r.count);
}

/// The Missed Summary at [now]: every Occurrence neither Done nor skipped
/// that became Missed after [seen] (or within [alarmHorizonDays] when never seen, and
/// never further back than that), by Routine. One that starts on one of
/// the [quietDays] is never Missed: left undone, it counts as skipped
/// (obf-1044). One that starts in one of the [pauses] of its Routine is
/// not there (obf-1378).
MissedSummary missedSummary({
  required List<(Routine, Note?)> routines,
  required DateTime? seen,
  required DateTime now,
  required WallClock wallClock,
  ClockTime? allDayFrom,
  QuietDays quietDays = QuietDays.none,
  RoutinePauses pauses = RoutinePauses.none,
}) {
  final today = Day.today(now, wallClock);
  final from = today.addDays(-alarmHorizonDays);
  final allDay = allDayFrom ?? DeviceSettings.defaultAllDayFrom;
  final result = <MissedRoutine>[];
  DateTime? nextChange;
  for (final (routine, note) in routines) {
    final missed = <MissedOccurrence>[];
    for (final t in _timed(routine, from, today, wallClock, allDay)) {
      if (routine.doneAt(t.occurrence) != null) continue;
      // A skip is a decision, not a lapse (CONTEXT.md, Skip).
      if (routine.skippedAt(t.occurrence) != null) continue;
      if (quietDays.holding(t.start, wallClock) != null) continue;
      if (pauses.holds(routine, t.start, wallClock)) continue;
      if (t.endsAt.isAfter(now)) {
        if (nextChange == null || t.endsAt.isBefore(nextChange)) {
          nextChange = t.endsAt;
        }
        continue;
      }
      if (seen != null && !t.endsAt.isAfter(seen)) continue;
      missed.add((occurrence: t.occurrence, missedAt: t.endsAt));
    }
    if (missed.isEmpty) continue;
    result.add(
      MissedRoutine(
        routine: routine,
        note: note,
        missed: missed.reversed.toList(),
      ),
    );
  }
  result.sort((a, b) {
    final byTime = b.missed.first.missedAt.compareTo(a.missed.first.missedAt);
    return byTime != 0 ? byTime : a.routine.id.compareTo(b.routine.id);
  });
  return MissedSummary(routines: result, nextChange: nextChange);
}

/// An Occurrence that asks to be checked off: due now, or [missed].
typedef OpenOccurrence = ({
  Routine routine,
  Occurrence occurrence,
  bool missed,
});

/// For each of [routines], in their order, the Occurrence that asks to be
/// checked off at [now] (#215): the one due now, started and not yet
/// Missed, else the latest Missed one, whether the Missed Summary was
/// "seen" or not, within [alarmHorizonDays]; none when neither is open.
/// What is Done, from its check-off, its entries or its Lines, asks for
/// nothing, nor does what is skipped. One that starts on one of the
/// [quietDays] asks while it is due on its day, and is never Missed
/// (obf-1044). One that starts in one of the [pauses] of its Routine asks
/// for nothing (obf-1378).
List<OpenOccurrence> openOccurrences({
  required List<Routine> routines,
  required DateTime now,
  required WallClock wallClock,
  ClockTime? allDayFrom,
  QuietDays quietDays = QuietDays.none,
  RoutinePauses pauses = RoutinePauses.none,
}) {
  final today = Day.today(now, wallClock);
  final from = today.addDays(-alarmHorizonDays);
  final allDay = allDayFrom ?? DeviceSettings.defaultAllDayFrom;
  final result = <OpenOccurrence>[];
  for (final routine in routines) {
    _Timed? due;
    _Timed? missed;
    for (final t in _timed(routine, from, today, wallClock, allDay)) {
      if (routine.doneAt(t.occurrence) != null) continue;
      if (routine.skippedAt(t.occurrence) != null) continue;
      if (t.start.isAfter(now)) continue;
      if (pauses.holds(routine, t.start, wallClock)) continue;
      if (quietDays.settlesAt(t.start, wallClock) case final settles?) {
        // Left undone on a quiet day, it is skipped, not Missed.
        if (!t.endsAt.isAfter(now) || !settles.isAfter(now)) continue;
      }
      if (t.endsAt.isAfter(now)) {
        due = t;
      } else {
        missed = t;
      }
    }
    if (due ?? missed case final open?) {
      result.add((
        routine: routine,
        occurrence: open.occurrence,
        missed: due == null,
      ));
    }
  }
  return result;
}

/// This Device's alarms: its snoozes, the plan over the store, and what
/// the notification's Done and Snooze leave to be applied.
class Alarms {
  static const _snoozes = 'snoozes';
  static const _nudgeSnooze = 'nudgeSnooze';

  final Store store;

  Alarms(this.store);

  /// This Device's snoozes, by [snoozeKey]; never synced (ADR 0008).
  Map<String, DateTime> get snoozes {
    final text = store.localSetting(_snoozes);
    if (text == null) return {};
    try {
      final raw = jsonDecode(text);
      if (raw is! Map) return {};
      return {
        for (final MapEntry(:key, :value) in raw.entries)
          if (value is String) '$key': ?DateTime.tryParse(value),
      };
    } on FormatException {
      return {};
    }
  }

  /// The alarm plan at the store's now, on [wallClock], over [routines]
  /// when the caller has read [Routines.all] already (#228). None in a
  /// Legacy space (obf-1202): its Routines and Reminders do not ring. A
  /// sound of one's own whose bytes are not here (yet) rings the app's
  /// own chime, [ownSoundMissing] (obf-1258).
  List<PlannedAlarm> plan(WallClock wallClock, {List<Routine>? routines}) {
    if (store.isLegacySpace) return const [];
    final read = Routines(store);
    final plan = alarmPlan(
      routines: [for (final r in routines ?? read.all()) (r, read.note(r))],
      snoozes: snoozes,
      now: store.clock(),
      wallClock: wallClock,
      renag: store.renagInterval,
      allDayFrom: store.allDayFrom,
      quiet: store.quietHoursOn ? store.quietHours : null,
      quietDays: store.quietDays,
      pauses: read.pauses,
      sound: store.alarmSound,
    );
    return [
      for (final a in plan)
        if (ownSoundOf(a.sound) case final hash?
            when !store.hasBlob(ownSoundKind, hash))
          a._ringing(ownSoundMissing)
        else
          a,
    ];
  }

  /// The Heads-ups at the store's now, on [wallClock] (obf-1046): of each
  /// Routine the offsets the user's own Devices set ([Routines.headsUps]),
  /// with this Device's snoozes, all-day time and Quiet Hours; over
  /// [routines] when the caller has read [Routines.all] already. None
  /// in a Legacy space (obf-1202).
  List<PlannedHeadsUp> headsUps(
    WallClock wallClock, {
    List<Routine>? routines,
  }) {
    if (store.isLegacySpace) return const [];
    final read = Routines(store);
    return headsUpPlan(
      routines: [
        for (final r in routines ?? read.all())
          (r, read.note(r), read.headsUps(r.id)),
      ],
      snoozes: snoozes,
      now: store.clock(),
      wallClock: wallClock,
      allDayFrom: store.allDayFrom,
      quiet: store.quietHoursOn ? store.quietHours : null,
      quietDays: store.quietDays,
      pauses: read.pauses,
    );
  }

  /// The Nudge at the store's now over the Unsorted Notes, with this
  /// Device's snooze, repeat interval and Quiet Hours; null when nothing
  /// is Unsorted. Of the Occurrences of [plan], Quiet Hours hold back
  /// only the first ring of an all-day one; in them the rest ring
  /// without sound. On a quiet day it waits for the day's end
  /// (obf-1044). None in a Legacy space (obf-1202).
  PlannedNudge? nudge(WallClock wallClock) => store.isLegacySpace
      ? null
      : nudgePlan(
          unsorted: Notes(store).nudgeAnchors(),
          snooze: nudgeSnooze,
          now: store.clock(),
          wallClock: wallClock,
          repeat: store.nudgeRepeat,
          quiet: store.quietHoursOn ? store.quietHours : null,
          quietUntil: store.quietUntil(wallClock),
        );

  /// The Changes Nudge at the store's now (#109): the people changes
  /// travel with by bundles who lack some ([ChangesNudges.waitingForChanges]),
  /// with the Nudge's repeat interval and Quiet Hours; null when nobody
  /// waits. On a quiet day it waits for the day's end (obf-1044). None
  /// in a Legacy space (obf-1202).
  PlannedChangesNudge? changesNudge(WallClock wallClock) => store.isLegacySpace
      ? null
      : changesNudgePlan(
          waiting: store.waitingForChanges(),
          now: store.clock(),
          wallClock: wallClock,
          repeat: store.nudgeRepeat,
          quiet: store.quietHoursOn ? store.quietHours : null,
          quietUntil: store.quietUntil(wallClock),
        );

  /// This Device's latest snooze of the Nudge; never synced (ADR 0008).
  NudgeSnooze? get nudgeSnooze {
    final parts = (store.localSetting(_nudgeSnooze) ?? '').split(' ');
    final from = DateTime.tryParse(parts.first);
    final to = parts.length == 2 ? DateTime.tryParse(parts.last) : null;
    return from == null || to == null
        ? null
        : (at: from.toUtc(), until: to.toUtc());
  }

  /// Applies a snooze of the Nudge tapped at [at]: the Notes Unsorted
  /// then wait until [until].
  void applyNudgeSnooze(DateTime at, DateTime until) => store.setLocalSetting(
    _nudgeSnooze,
    '${at.toUtc().toIso8601String()} ${until.toUtc().toIso8601String()}',
  );

  /// The Missed Summary at the store's now, since this Device last
  /// marked it "seen".
  MissedSummary missed(WallClock wallClock) {
    final routines = Routines(store);
    return missedSummary(
      routines: [for (final r in routines.all()) (r, routines.note(r))],
      seen: store.missedSeen,
      now: store.clock(),
      wallClock: wallClock,
      allDayFrom: store.allDayFrom,
      quietDays: store.quietDays,
      pauses: routines.pauses,
    );
  }

  /// What the Note [noteId] asks to check off at the store's now
  /// ([openOccurrences]): of each of its Routines and Reminders the
  /// Occurrence due, else the latest Missed one.
  List<OpenOccurrence> openOf(String noteId, WallClock wallClock) {
    final routines = Routines(store);
    return openOccurrences(
      routines: routines.ofNote(noteId),
      now: store.clock(),
      wallClock: wallClock,
      allDayFrom: store.allDayFrom,
      quietDays: store.quietDays,
      pauses: routines.pauses,
    );
  }

  /// The user tapped "seen": the Missed Summary starts over from now.
  void markSeen() => store.missedSeen = store.clock();

  /// The Occurrences Done or skipped from yesterday to tomorrow on
  /// [wallClock], by Routine id, and those starting on a quiet day
  /// (obf-1044) or in a pause of their Routine (obf-1378): their
  /// notifications, if still showing, can go. Over [routines] when the
  /// caller has read [Routines.all] already (#228).
  List<(String, Occurrence)> recentlyDone(
    WallClock wallClock, {
    List<Routine>? routines,
  }) {
    final today = Day.today(store.clock(), wallClock);
    final quietDays = store.quietDays;
    final pauses = Routines(store).pauses;
    final allDay = store.allDayFrom;
    bool quieted(Occurrence occurrence) {
      final start = startOf(occurrence, allDay);
      final at = instantOf(start.day, start.time, wallClock);
      return quietDays.holding(at, wallClock) != null;
    }

    return [
      for (final routine in routines ?? Routines(store).all())
        for (final occurrence in routine.between(
          today.addDays(-1),
          today.addDays(1),
        ))
          if (routine.doneAt(occurrence) != null ||
              routine.skippedAt(occurrence) != null ||
              quieted(occurrence) ||
              pauses.holdsOccurrence(routine, occurrence, wallClock, allDay))
            (routine.id, occurrence),
    ];
  }

  /// Applies a Done tapped on a notification at [at]: [occurrenceKey] of
  /// the Routine [routineId] is checked off as of then. Returns whether
  /// it changed anything; a Routine trashed or rescheduled meanwhile, or
  /// an Occurrence already Done, is left as it is.
  bool applyDone(String routineId, String occurrenceKey, DateTime at) {
    final occurrence = Occurrence.tryParse(occurrenceKey);
    final routine = Routines(store).byId(routineId);
    if (occurrence == null || routine == null || routine.isTrashed) {
      return false;
    }
    if (routine.doneAt(occurrence) != null) return false;
    try {
      Routines(store).checkOff(routineId, occurrence, at: at);
      return true;
    } on ArgumentError {
      return false;
    }
  }

  /// Applies a Skip tapped on a notification at [at] ([Routines.skip]):
  /// [occurrenceKey] of the Routine [routineId] is skipped as of then.
  /// Returns whether it changed anything; a Routine trashed or
  /// rescheduled meanwhile, or an Occurrence already Done or skipped, is
  /// left as it is.
  bool applySkip(String routineId, String occurrenceKey, DateTime at) =>
      _applyNotToday(routineId, occurrenceKey, at, tomorrow: false);

  /// Applies a Tomorrow tapped on a notification at [at]
  /// ([Routines.tomorrow]), as [applySkip] does.
  bool applyTomorrow(String routineId, String occurrenceKey, DateTime at) =>
      _applyNotToday(routineId, occurrenceKey, at, tomorrow: true);

  bool _applyNotToday(
    String routineId,
    String occurrenceKey,
    DateTime at, {
    required bool tomorrow,
  }) {
    final occurrence = Occurrence.tryParse(occurrenceKey);
    final routines = Routines(store);
    final routine = routines.byId(routineId);
    if (occurrence == null || routine == null || routine.isTrashed) {
      return false;
    }
    if (routine.doneAt(occurrence) != null ||
        routine.skippedAt(occurrence) != null ||
        !routine.has(occurrence) ||
        !store.mayCheckOff(routineId)) {
      return false;
    }
    if (tomorrow) {
      routines.tomorrow(routineId, occurrence, at: at);
    } else {
      routines.skip(routineId, occurrence, at: at);
    }
    return true;
  }

  /// Applies a Snooze tapped on a notification: [occurrenceKey] of the
  /// Routine [routineId] fires again at [until] and Re-nags from there.
  /// Snoozes over for longer than the plan looks back are dropped on
  /// the way.
  void applySnooze(String routineId, String occurrenceKey, DateTime until) {
    final occurrence = Occurrence.tryParse(occurrenceKey);
    if (occurrence == null) return;
    final oldest = store.clock().subtract(
      const Duration(days: alarmHorizonDays + 1),
    );
    final kept = {
      for (final MapEntry(:key, :value) in snoozes.entries)
        if (value.isAfter(oldest)) key: value,
      snoozeKey(routineId, occurrence): until,
    };
    store.setLocalSetting(
      _snoozes,
      jsonEncode({
        for (final MapEntry(:key, :value) in kept.entries)
          key: value.toUtc().toIso8601String(),
      }),
    );
  }
}
