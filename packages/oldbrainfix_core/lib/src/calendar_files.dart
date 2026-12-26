/// Reading a calendar file (iCalendar, RFC 5545; obf-1407, ADR 0006): the
/// events of an attached `.ics` as they would become Reminders and
/// Routines, each that would not with the reason, and their import. The
/// other way round of `ics.dart`; the desktop core reads the same file
/// into the same (`calendar_files.rs`).
///
/// A time in UTC is read as this Device's wall clock shows it. A time
/// without a zone, and one in a named zone (TZID), is taken as it stands:
/// the core has no table of time zones, so the zone's name goes with the
/// event ([CalendarFileEvent.zone]) for the screen to say.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'imports.dart';
import 'notes.dart';
import 'places.dart';
import 'profiles.dart';
import 'relations.dart';
import 'routines.dart';
import 'schedule.dart';
import 'shared_areas.dart';
import 'store.dart';
import 'text_boxes.dart';
import 'text_format.dart';

/// Why an event of a calendar file is not imported.
enum CalendarSkip {
  /// It was called off.
  cancelled,

  /// It has no start, or none that reads.
  noStart,

  /// It has no title.
  noTitle,

  /// It repeats in a way the app has no rule for: a rule that does not
  /// read or does not fall on the event's own start, dates left out or
  /// added, or one date moved out of a series.
  repetition,

  /// It is over: its one time, or the last of its series.
  past,

  /// Its Reminder or Routine is here already, or the file has it twice.
  already,
}

/// One event of a calendar file as it reads.
class CalendarFileEvent {
  /// The file's own id of the event; empty for one without.
  final String uid;

  /// Its title on one line; empty for one without.
  final String title;

  /// What its Note holds: the title, the place and the description, each
  /// on lines of its own; a description that starts with the title, as
  /// the app's own files have it, does not repeat it.
  final String text;

  /// The day it starts, with its time or all day; null for none that
  /// reads.
  final Occurrence? start;

  /// The zone its start names (TZID), whose time is taken as it stands;
  /// null for none.
  final String? zone;

  /// Its repetition; null for one time only, and for one the app has no
  /// rule for.
  final Recurrence? rule;

  /// Why it is not imported; null when it is.
  final CalendarSkip? skip;

  const CalendarFileEvent({
    required this.uid,
    required this.title,
    required this.text,
    this.start,
    this.zone,
    this.rule,
    this.skip,
  });

  /// When it happens; null for one without a [start].
  Schedule? get schedule => switch (start) {
    null => null,
    final start => Schedule(start: start.day, times: [?start.time], rule: rule),
  };

  CalendarFileEvent _skipped(CalendarSkip why) => CalendarFileEvent(
    uid: uid,
    title: title,
    text: text,
    start: start,
    zone: zone,
    rule: rule,
    skip: why,
  );

  /// What tells it apart in the file: its [uid], or what it says for one
  /// without. A [uid] is trimmed, so none starts with a line break.
  String get _key => uid.isNotEmpty
      ? uid
      : '\n${start?.key ?? ''}\n${rule?.format() ?? ''}\n$title';
}

/// Calendar files attached to Notes: what they hold, and its import.
class CalendarFiles {
  final Store store;

  CalendarFiles(this.store);

  /// Whether a file [name] of [mediaType] is a calendar file: its name
  /// ends in `.ics`, or it came as `text/calendar`.
  static bool isCalendarFile(String name, String mediaType) =>
      _upper(name).endsWith('.ICS') ||
      _upper(mediaType.split(';').first.trim()) == 'TEXT/CALENDAR';

  /// The events of the calendar file [bytes] in its order, each with the
  /// reason when it is not imported, as [importInto] would now take them;
  /// null when it is no calendar file.
  List<CalendarFileEvent>? read(
    Uint8List bytes, {
    required WallClock wallClock,
  }) {
    final plan = _plan(bytes, store.clock().toUtc(), wallClock);
    return plan == null ? null : [for (final (event, _) in plan) event];
  }

  /// Imports the calendar file [bytes], attached to the Note [noteId]:
  /// each event [read] gives no reason against becomes a Note of its own,
  /// which holds what a Reminder has no place for (ADR 0005), with one
  /// Reminder or Routine, filed where [noteId] is and related to it, all
  /// in one batch. Returns the ids of the new Notes, in the file's order;
  /// none for a file that does not read. A merged Note stands for the one
  /// it went into. Refused, as [Routines.spawn], for a Note not in the
  /// lists and where this Device may not manage its Area.
  List<String> importInto(
    String noteId,
    Uint8List bytes, {
    required WallClock wallClock,
  }) {
    final notes = Notes(store);
    var holder = notes.byId(noteId);
    if (holder?.mergedInto case final into?) holder = notes.byId(into);
    if (holder == null || holder.isTrashed || holder.isMerged) {
      throw ArgumentError.value(noteId, 'noteId', 'not a Note in the lists');
    }
    if (!store.mayManage(store.areaOf(holder.id))) {
      throw StateError('not a Manager of the Area of $noteId');
    }
    final target = holder.id;
    final place = switch (holder.place) {
      final held? when Places(store).isPlace(held) => held,
      _ => null,
    };
    final now = store.clock().toUtc();
    final at = now.toIso8601String();
    final made = <String>[];
    final plan = _plan(bytes, now, wallClock) ?? const [];
    store.batch(() {
      for (final (event, hash) in plan) {
        final schedule = event.schedule;
        if (hash == null || schedule == null) continue;
        final note = 'note:ics-$hash';
        final routine = 'routine:ics-$hash';
        void write(String entity, String field, String value) =>
            store.append(entity, field, value, date: now);
        final boxed = TextBoxes.convert(event.text, newId: Store.newId);
        write(note, NoteKeys.type, NoteKeys.typeNote);
        write(note, NoteKeys.captured, at);
        write(
          note,
          NoteKeys.text,
          StoredText.of(TextFormats.plain, boxed).encode(),
        );
        if (place != null) write(note, NoteKeys.place, place);
        write(note, NoteKeys.spawned, at);
        write(
          note,
          '${RelationKeys.prefix}$hash',
          Relation.value(RelationKinds.related, target, ''),
        );
        write(routine, RoutineKeys.type, RoutineKeys.typeRoutine);
        write(routine, RoutineKeys.note, note);
        write(routine, RoutineKeys.start, '${schedule.start}');
        write(routine, RoutineKeys.times, schedule.times.join(','));
        if (schedule.rule case final rule?) {
          write(routine, RoutineKeys.rule, rule.format());
        }
        made.add(note);
      }
    });
    return made;
  }

  /// The events of [bytes], and with each one to import what its new ids
  /// end in; null when [bytes] are no calendar file.
  List<(CalendarFileEvent, String?)>? _plan(
    Uint8List bytes,
    DateTime now,
    WallClock wallClock,
  ) {
    final events = readCalendarEvents(bytes, now: now, wallClock: wallClock);
    if (events == null) return null;
    final own = <String, bool>{};
    final seen = <String>{};
    final aliases = store.ownProfileAliases;
    final person = store.ownProfile?.id ?? '';
    return [
      for (final event in events)
        if (event.skip != null)
          (event, null)
        else if (!seen.add(event._key) ||
            _isOwnRoutine(event.uid) ||
            aliases.any((id) => _freeIds(id, event._key, own) == null))
          (event._skipped(CalendarSkip.already), null)
        else
          switch (_freeIds(person, event._key, own)) {
            null => (event._skipped(CalendarSkip.already), null),
            final hash => (event, hash),
          },
    ];
  }

  /// What the ids of the event [key] end in when the Profile [person]
  /// imports it now: the same on every own Device, so two that import a
  /// file before they meet write the same Notes, and no other person's.
  /// Null when it is here already: one of the user's own Devices wrote it
  /// and its Reminder is still in the lists. Ids once written that no
  /// longer are, in the trash or purged, and ids another person's Device
  /// wrote, which say nothing, are passed over for the next.
  String? _freeIds(String person, String key, Map<String, bool> own) {
    for (var n = 0; ; n++) {
      final hash = sha256
          .convert(utf8.encode('$n\n$person\n$key'))
          .toString()
          .substring(0, 32);
      final routine = 'routine:ics-$hash';
      final logged = store.loggedHistory(routine);
      if (logged.isEmpty && store.loggedHistory('note:ics-$hash').isEmpty) {
        return hash;
      }
      if (logged.any(
            (e) =>
                own.putIfAbsent(e.device, () => store.writtenByOwn(e.device)),
          ) &&
          _listed(routine)) {
        return null;
      }
    }
  }

  /// Whether [uid] is one the app itself wrote (`routineEvents`) for a
  /// Routine or Reminder in the lists here.
  bool _isOwnRoutine(String uid) {
    const end = '@oldbrainfix';
    if (!uid.startsWith('routine:') || !uid.endsWith(end)) return false;
    final id = uid.substring(0, uid.length - end.length);
    return _listed(id) || _listed(id.replaceFirst(RegExp(r'-\d{4}$'), ''));
  }

  /// Whether the Routine or Reminder [id] and its Note are here and not
  /// in the trash.
  bool _listed(String id) {
    final routine = Routines(store).byId(id);
    if (routine == null || routine.trashed != null) return false;
    final note = Notes(store).byId(routine.noteId);
    return note != null && !note.isTrashed;
  }
}

/// The events of the calendar file [bytes] in its order, read at [now]
/// on [wallClock], without what a store knows of them; null when it is no
/// calendar file. Every other component (VTIMEZONE, VTODO), what is
/// nested in an event (VALARM) and every property it does not know are
/// passed over, and so is an event the file ends in the middle of.
List<CalendarFileEvent>? readCalendarEvents(
  Uint8List bytes, {
  required DateTime now,
  required WallClock wallClock,
}) {
  final text = decodeTextFile(_unfolded(bytes));
  if (text == null) return null;
  var isCalendar = false;
  var cancelled = false;
  final found = <Map<String, _Property>>[];
  Map<String, _Property>? open;
  var nested = 0;
  for (final line in text.split('\n')) {
    final property = _Property.read(line);
    if (property == null) continue;
    final value = _upper(property.value.trim());
    switch (property.name) {
      case 'BEGIN' when value == 'VCALENDAR':
        isCalendar = true;
      case 'BEGIN' when value == 'VEVENT':
        open = {};
        nested = 0;
      case 'BEGIN' when open != null:
        nested++;
      case 'END' when open != null && value == 'VEVENT':
        found.add(open);
        open = null;
      case 'END' when nested > 0:
        nested--;
      case 'METHOD' when open == null && value == 'CANCEL':
        cancelled = true;
      case final name when open != null && nested == 0:
        // Two rules are one the app has none for.
        open[name == 'RRULE' && open.containsKey(name) ? 'EXRULE' : name] ??=
            property;
    }
  }
  if (!isCalendar) return null;
  final wall = wallClock(now.toUtc());
  final from = Occurrence(Day.of(wall), ClockTime(wall.hour, wall.minute));
  return [
    for (final event in found)
      _event(event, cancelled: cancelled, from: from, wallClock: wallClock),
  ];
}

/// The event of the [properties], judged at the moment [from].
CalendarFileEvent _event(
  Map<String, _Property> properties, {
  required bool cancelled,
  required Occurrence from,
  required WallClock wallClock,
}) {
  String textOf(String name) =>
      _unescaped(properties[name]?.value ?? '').trim();
  final title = textOf('SUMMARY').replaceAll('\n', ' ');
  final place = textOf('LOCATION');
  final description = textOf('DESCRIPTION').split('\n');
  final rest =
      (description.first.trim() == title ? description.skip(1) : description)
          .join('\n');
  final start = _Moment.read(properties['DTSTART'], wallClock);
  final raw = properties['RRULE']?.value;
  final rule = start == null || raw == null
      ? null
      : _rule(raw, start, wallClock);
  final at = start?.at;
  CalendarSkip? why() {
    if (cancelled ||
        _upper(properties['STATUS']?.value.trim() ?? '') == 'CANCELLED') {
      return CalendarSkip.cancelled;
    }
    if (at == null) return CalendarSkip.noStart;
    if (title.isEmpty) return CalendarSkip.noTitle;
    if (raw == null && _over(at, from)) return CalendarSkip.past;
    if ((raw != null && rule == null) ||
        const [
          'RECURRENCE-ID',
          'RDATE',
          'EXDATE',
          'EXRULE',
        ].any(properties.containsKey)) {
      return CalendarSkip.repetition;
    }
    if (rule != null) {
      final schedule = Schedule(start: at.day, times: [?at.time], rule: rule);
      // One more than a day has, as today's may all be over.
      final next = schedule.next(
        from.day > at.day ? from.day : at.day,
        schedule.dayTimes.length + 1,
      );
      if (next.every((o) => _over(o, from))) return CalendarSkip.past;
    }
    return null;
  }

  return CalendarFileEvent(
    uid: textOf('UID'),
    title: title,
    text: [
      title,
      if (place.isNotEmpty) place,
      if (rest.trim().isNotEmpty) rest,
    ].join('\n'),
    start: at,
    zone: start?.zone,
    rule: rule,
    skip: why(),
  );
}

/// Whether [occurrence] is over at [from]: its day, or its time.
bool _over(Occurrence occurrence, Occurrence from) => occurrence.time == null
    ? occurrence.day < from.day
    : occurrence.compareTo(from) < 0;

/// The rule [raw] of an event from [start] on as the app has it; null
/// when it has none that says the same.
Recurrence? _rule(String raw, _Moment start, WallClock wallClock) {
  final read = Recurrence.tryParse(raw);
  if (read == null) return null;
  // Its days are those of UTC: named ones are others on this clock.
  if (start.otherDay &&
      (read.byDay.isNotEmpty ||
          read.byMonthDay.isNotEmpty ||
          read.byMonth.isNotEmpty ||
          read.frequency == Frequency.monthly ||
          read.frequency == Frequency.yearly)) {
    return null;
  }
  // Its times are those of UTC as well.
  if (start.utc && read.times != null) return null;
  final time = start.at.time;
  var until = read.until;
  if (until != null && time == null) {
    until = (day: until.day, time: null);
  } else if (until?.time case final end?
      when until != null && _endsInUtc(raw)) {
    final wall = _wall(until.day, end, wallClock);
    if (wall != null) until = (day: wall.day, time: wall.time);
  }
  final rule = Recurrence(
    frequency: read.frequency,
    interval: read.interval,
    byDay: read.byDay,
    byMonthDay: read.byMonthDay,
    byMonth: read.byMonth,
    byHour: read.byHour,
    byMinute: read.byMinute,
    count: read.count,
    until: until,
    weekStart: read.weekStart,
  );
  // A calendar shows the start whatever the rule says; the app only where
  // the rule falls on it.
  final schedule = Schedule(start: start.at.day, times: [?time], rule: rule);
  return schedule.has(start.at) ? rule : null;
}

/// Whether the UNTIL of the rule [raw] is a time in UTC.
bool _endsInUtc(String raw) =>
    _upper(raw.trim())
        .split(';')
        .any((part) => part.startsWith('UNTIL=') && part.endsWith('Z'));

/// [time] on [day] in UTC as [wallClock] shows it; null past the years a
/// day is written with.
Occurrence? _wall(Day day, ClockTime time, WallClock wallClock) {
  final wall = wallClock(
    DateTime.utc(day.year, day.month, day.day, time.hour, time.minute),
  );
  return wall.year < 1 || wall.year > 9999
      ? null
      : Occurrence(Day.of(wall), ClockTime(wall.hour, wall.minute));
}

/// The start of an event.
class _Moment {
  final Occurrence at;
  final String? zone;

  /// Whether the file has it in UTC, and whether this clock shows it on
  /// another day than UTC does.
  final bool utc;
  final bool otherDay;

  const _Moment(this.at, {this.zone, this.utc = false, this.otherDay = false});

  static final _form = RegExp(
    r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})\d{2}(Z)?)?$',
  );

  static _Moment? read(_Property? property, WallClock wallClock) {
    if (property == null) return null;
    final match = _form.firstMatch(_upper(property.value.trim()));
    if (match == null) return null;
    final day = Day.tryParse('${match[1]}-${match[2]}-${match[3]}');
    if (day == null) return null;
    if (match[4] == null) return _Moment(Occurrence(day));
    final time = ClockTime.tryParse('${match[4]}:${match[5]}');
    if (time == null) return null;
    if (match[6] == null) {
      final zone = property.zone;
      return _Moment(
        Occurrence(day, time),
        zone: zone == null || zone.isEmpty ? null : zone,
      );
    }
    final at = _wall(day, time, wallClock);
    return at == null ? null : _Moment(at, utc: true, otherDay: at.day != day);
  }
}

/// One line of a calendar file: its name in upper case, the zone among
/// its parameters, and its value as written.
class _Property {
  final String name;
  final String? zone;
  final String value;

  const _Property(this.name, this.zone, this.value);

  /// The property of the unfolded [line]; null for a line that is none.
  /// A `;` or `:` in a quoted parameter belongs to it.
  static _Property? read(String line) {
    final head = <String>[];
    var from = 0;
    var quoted = false;
    for (var i = 0; i < line.length; i++) {
      final c = line[i];
      if (c == '"') {
        quoted = !quoted;
      } else if (!quoted && (c == ';' || c == ':')) {
        head.add(line.substring(from, i));
        from = i + 1;
        if (c == ':') {
          String? zone;
          for (final parameter in head.skip(1)) {
            if (_upper(parameter).startsWith('TZID=')) {
              zone ??= parameter.substring(5).replaceAll('"', '').trim();
            }
          }
          return _Property(
            _upper(head.first.trim()),
            zone,
            line.substring(from),
          );
        }
      }
    }
    return null;
  }
}

/// [bytes] with their folded lines joined (RFC 5545, 3.1): a line break
/// with a space or a tab after it is none. Done on the bytes, as a fold
/// may cut a letter in two.
Uint8List _unfolded(Uint8List bytes) {
  final out = BytesBuilder(copy: false);
  for (var i = 0; i < bytes.length; i++) {
    final c = bytes[i];
    if (c == 0x0a || c == 0x0d) {
      final next = c == 0x0d && i + 1 < bytes.length && bytes[i + 1] == 0x0a
          ? i + 2
          : i + 1;
      if (next < bytes.length && (bytes[next] == 0x20 || bytes[next] == 0x09)) {
        i = next;
        continue;
      }
    }
    out.addByte(c);
  }
  return out.toBytes();
}

/// The TEXT [value] without its escapes (RFC 5545, 3.3.11); a backslash
/// before anything else stands for itself.
String _unescaped(String value) => value.replaceAllMapped(
  RegExp(r'\\([\\;,nN])'),
  (m) => switch (m[1]) {
    'n' || 'N' => '\n',
    final c => c ?? '',
  },
);

/// [text] with its ASCII letters in upper case.
String _upper(String text) => String.fromCharCodes([
  for (final c in text.codeUnits) c >= 0x61 && c <= 0x7a ? c - 0x20 : c,
]);
