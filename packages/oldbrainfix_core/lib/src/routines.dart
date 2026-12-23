import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';

import 'checklists.dart';
import 'device_settings.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'person_settings.dart';
import 'profiles.dart';
import 'routine_pauses.dart';
import 'schedule.dart';
import 'sessions.dart';
import 'shared_areas.dart';
import 'store.dart';
import 'sync.dart';

/// Field keys of a Routine.
abstract final class RoutineKeys {
  static const type = r'$type';
  static const typeRoutine = 'routine';

  /// The Note the Routine was spawned from (ADR 0005).
  static const note = 'note';

  /// The [Schedule.start] day, `YYYY-MM-DD`.
  static const start = 'start';

  /// The [Schedule.times] as `HH:MM` joined by commas; empty for all day.
  static const times = 'times';

  /// The [Schedule.rule] as an RRULE value; absent for a Reminder.
  static const rule = 'rule';

  /// The version of the schedule's structure: which schedule fields the
  /// Routine holds and what they mean (ADR 0034). Version 1 holds
  /// [start], [times] and [rule]; it is the default and never written,
  /// so it is absent. A later version that writes another writes it out.
  static const scheduleVersion = 'scheduleVersion';

  /// The field marking [occurrence] Done: its value is when it was
  /// checked off, null when it was unchecked again. Keyed by the
  /// wall-clock Occurrence, so two Devices checking off the same one
  /// meet in one field.
  static String done(Occurrence occurrence) => '$donePrefix${occurrence.key}';

  static const donePrefix = 'done@';

  /// The field marking [occurrence] skipped (CONTEXT.md, Skip): its value
  /// is when it was skipped, followed by a space and [tomorrowMark] when
  /// Not today ▸ Tomorrow added a one-time Occurrence the day after at
  /// the same time; null when it was unskipped again. Keyed by the
  /// wall-clock Occurrence, as [done] is, so a Skip and a Tomorrow of the
  /// same Occurrence on two Devices go by latest wins. The moved
  /// Occurrence is never written: it follows from the key (ADR 0006).
  static String skip(Occurrence occurrence) => '$skipPrefix${occurrence.key}';

  static const skipPrefix = 'skip@';

  /// The word after the moment in a [skip] value written by Tomorrow.
  static const tomorrowMark = 'tomorrow';

  /// The Routine's own Re-nag interval in minutes, part of its Ring
  /// (obf-1257); absent for this Device's default.
  static const renag = 'renag';

  /// After how many ignored Re-nags the Routine's Occurrences escalate
  /// to a full-screen alarm, part of its Ring (obf-1257); absent when
  /// Escalation is off.
  static const escalation = 'escalation';

  /// What the Routine rings with on every Device: a shipped sound by its
  /// name, one of [shippedSounds] (obf-1256, ADR 0086), or a sound of
  /// one's own, [ownSoundPrefix] and the hash of its bytes (obf-1258);
  /// absent or null when each Device rings its own.
  static const sound = 'sound';

  /// What [sound] starts with when it names a sound of one's own, 64
  /// lowercase hex digits after it: the SHA-256 of its bytes (obf-1258).
  static const ownSoundPrefix = 'own:';

  /// The field holding a sound of one's own, its hash after the prefix
  /// (obf-1258, ADR 0086): what the Device that made it wrote down, as
  /// [OwnSound.value]. Its bytes are the blob [ownSoundKind] of that
  /// hash; null lets them go (ADR 0020).
  static String soundFile(String hash) => '$soundFilePrefix$hash';

  static const soundFilePrefix = 'sound:';

  /// The version of the Ring's structure: which Ring fields the Routine
  /// holds and what they mean (ADR 0034). Version 1 holds [sound],
  /// [renag] and [escalation] (obf-1257), and the sounds of one's own of
  /// [soundFile] (obf-1258); it is the default and never written, so it
  /// is absent.
  static const ringVersion = 'ringVersion';

  /// When the Routine was moved to the trash; absent while it is not
  /// there.
  static const trashed = 'trashed';

  /// The Note the Routine went to the trash with, and comes back with;
  /// absent when it was trashed on its own.
  static const trashedWith = 'trashedWith';

  /// On a Routine made for a Person's birthday (obf-1243, ADR 0076):
  /// the birthday it follows, as `person:birthday` holds it. A new
  /// birthday moves the Routines of its Note that hold one and are not in
  /// the trash; absent on every other Routine.
  static const birthday = 'birthday';

  /// The fields that make up the schedule.
  static const scheduleFields = [start, times, rule, scheduleVersion];
}

/// The sounds that ship with Old Brain Fix, gentle to urgent, by the
/// names a Routine's Ring stores ([RoutineKeys.sound], obf-1256): `chime`
/// is the app's own alarm sound, the others are synthesized beside it by
/// `tool/alarm_sound.py`.
const shippedSounds = ['chime', 'bell', 'marimba', 'pulse', 'rising', 'urgent'];

/// The kind of blob a sound of one's own is kept as, `sound/<hash>`
/// (obf-1258, ADR 0086): AAC in `.m4a`, synced, backed up and let go as a
/// Note's photo is.
const ownSoundKind = 'sound';

/// How long a sound of one's own lasts at most, in milliseconds: it must
/// be under it (obf-1258).
const ownSoundMaxMs = 30000;

/// The most bytes a sound of one's own may weigh (obf-1258): 4 MiB, far
/// more than 30 seconds of AAC take.
const ownSoundMaxBytes = 4 << 20;

/// The hash a sound of one's own [sound] names, as a Routine's
/// [RoutineKeys.sound] or a [PlannedAlarm.sound] holds it:
/// [RoutineKeys.ownSoundPrefix] and 64 lowercase hex digits (obf-1258).
/// Null for anything else, a shipped sound and a malformed one included.
String? ownSoundOf(String? sound) {
  const prefix = RoutineKeys.ownSoundPrefix;
  if (sound == null ||
      sound.length != prefix.length + 64 ||
      !sound.startsWith(prefix)) {
    return null;
  }
  final hash = sound.substring(prefix.length);
  final hex = hash.codeUnits.every(
    (c) => (c >= 0x30 && c <= 0x39) || (c >= 0x61 && c <= 0x66),
  );
  return hex ? hash : null;
}

/// Whether [bytes] are an ISO media file, as an `.m4a` is: `ftyp` at
/// byte 4 (obf-1258).
bool isIsoMedia(Uint8List bytes) =>
    bytes.length >= 8 &&
    bytes[4] == 0x66 &&
    bytes[5] == 0x74 &&
    bytes[6] == 0x79 &&
    bytes[7] == 0x70;

/// A sound of one's own a Routine rings with (CONTEXT.md, Ring; obf-1258,
/// ADR 0086): a file picked or a recording made, under 30 seconds, its
/// bytes the blob [ownSoundKind] of [hash]. [name] and [ms] are what the
/// Device that made it wrote in its field ([RoutineKeys.soundFile]).
/// Another person's Device may have written that, so it is read as data
/// only, as an [Attachment]'s is: a name without folders or control
/// characters, a length that is a whole number.
class OwnSound {
  /// The SHA-256 of its bytes, 64 lowercase hex digits.
  final String hash;

  /// The name of the file it was picked as ([cleanName]); null for a
  /// recording, and when none reads.
  final String? name;

  /// How long it lasts in whole milliseconds; null when that does not
  /// read.
  final int? ms;

  const OwnSound({required this.hash, this.name, this.ms});

  /// The sound of one's own [hash] from the [value] of its field, null
  /// when there is none: whatever does not read is left null, never an
  /// error.
  factory OwnSound.read(String hash, String? value) {
    Object? json;
    try {
      json = value == null ? null : jsonDecode(value);
    } on FormatException {
      json = null;
    }
    final object = json is Map<String, Object?>
        ? json
        : const <String, Object?>{};
    final name = switch (object['name']) {
      final String n => cleanName(n),
      _ => '',
    };
    return OwnSound(
      hash: hash,
      name: name.isEmpty ? null : name,
      ms: switch (object['ms']) {
        final int n when n >= 0 && n <= _maxMs => n,
        _ => null,
      },
    );
  }

  /// The largest length read: what a double holds exactly, so both cores
  /// read the same.
  static const _maxMs = 1 << 53;

  /// The value of its field: JSON, keys sorted, [name] and [ms] only
  /// when there are.
  String get value => jsonEncode({'ms': ?ms, 'name': ?name});

  @override
  bool operator ==(Object other) =>
      other is OwnSound &&
      other.hash == hash &&
      other.name == name &&
      other.ms == ms;

  @override
  int get hashCode => Object.hash(hash, name, ms);

  @override
  String toString() => 'OwnSound($hash, $name, $ms)';
}

/// A Routine's Ring as a Pack or a Sent Item carries it to another
/// person (obf-1259, ADR 0043, 0015): its sound, its Re-nag interval and
/// its Escalation, a sound of one's own with its bytes. In the file it is
/// the Routine's `ring`, keys sorted: `escalation` and `renag` whole
/// numbers from 1, `sound` a shipped name or [RoutineKeys.ownSoundPrefix]
/// and its hash, and with that `own`, `{"bytes":…,"ms":…,"name":…}`. A
/// part the Ring does not have is not written, and a Routine without any
/// carries no `ring`, so its file is as before. The Ring's version is
/// `v`, 1 when absent and never written (ADR 0034); a later one is read
/// as [later] and nothing of it is taken.
class RingCopy {
  /// The sound by the name the Routine stores ([RoutineKeys.sound]);
  /// null for none.
  final String? sound;

  /// The Re-nag interval in minutes; null for none.
  final int? renag;

  /// After how many ignored Re-nags it escalates; null when off.
  final int? escalation;

  /// The sound of one's own [sound] names, with the name and length its
  /// field holds; null for any other sound.
  final OwnSound? own;

  /// The bytes of [own] when they are at hand: read from the file, or
  /// for a Sent Item from this Device; a Pack's are read when it is
  /// written.
  final Uint8List? bytes;

  /// How many bytes [own] has; 0 without it.
  final int size;

  /// Whether it is of a later version this one does not know: nothing of
  /// it is taken, and nothing here changes for it.
  final bool later;

  const RingCopy({
    this.sound,
    this.renag,
    this.escalation,
    this.own,
    this.bytes,
    this.size = 0,
    this.later = false,
  });

  /// The Ring of [routine] as it travels, null when it has no part. A
  /// sound of one's own goes only with its bytes, [bytes] or [size] of
  /// them read later; without them the Ring goes without its sound. A
  /// Ring of a later version goes as it rings here ([Routine.ringNewer]):
  /// its Re-nag and Escalation, no sound.
  static RingCopy? of(Routine routine, {Uint8List? bytes, int? size}) {
    final own = routine.ownSound;
    final held = own == null ? null : (bytes?.length ?? size);
    final sound = own != null && held == null ? null : routine.sound;
    final ring = RingCopy(
      sound: sound,
      renag: routine.renag?.inMinutes,
      escalation: routine.escalation,
      own: sound == null ? null : own,
      bytes: sound == null ? null : bytes,
      size: sound == null ? 0 : held ?? 0,
    );
    return ring.sound == null && ring.renag == null && ring.escalation == null
        ? null
        : ring;
  }

  /// The parts a Routine holds in its log, by their fields, as the log
  /// holds them: null for a part it does not have.
  Map<String, String?> get parts => {
    RoutineKeys.sound: sound,
    RoutineKeys.renag: renag?.toString(),
    RoutineKeys.escalation: escalation?.toString(),
  };

  /// As the file holds it, keys sorted; with [withBytes] the bytes of a
  /// sound of one's own, [bytes] or read by [bytesOf], else without them
  /// (to count a Pack's size). A Ring of a later version holds nothing
  /// this version can write: an empty object.
  Map<String, Object?> toJson({
    bool withBytes = true,
    Uint8List? Function(String hash)? bytesOf,
  }) => {
    'escalation': ?escalation,
    if (own case final own?)
      'own': {
        if (withBytes)
          'bytes': base64.encode(
            bytes ??
                bytesOf?.call(own.hash) ??
                (throw StateError('no bytes of sound ${own.hash}')),
          ),
        'ms': ?own.ms,
        'name': ?own.name,
      },
    'renag': ?renag,
    'sound': ?sound,
  };

  /// The Ring [json] holds; null when it is damaged: no object, a Re-nag
  /// or Escalation that is no whole number from 1, a sound that is no
  /// string, a sound of one's own without bytes, or with bytes that are
  /// more than [ownSoundMaxBytes], no ISO media file or not the hash it
  /// names, or as long as [ownSoundMaxMs] or longer, or `own` beside any
  /// other sound. A `v` other than the whole number 1 is a later version,
  /// and so is a sound that is none of [shippedSounds] and no sound of
  /// one's own, as a Routine reads one ([Routine.ringNewer]).
  static RingCopy? fromJson(Object? json) {
    if (json is! Map) return null;
    if (json.containsKey('v') && !(json['v'] is int && json['v'] == 1)) {
      return const RingCopy(later: true);
    }
    (int?,)? count(String key) => switch (json[key]) {
      null when !json.containsKey(key) => (null,),
      final int n when n >= 1 => (n,),
      _ => null,
    };
    final renag = count('renag');
    final escalation = count('escalation');
    if (renag == null || escalation == null) return null;
    final sound = json['sound'];
    if (sound != null && sound is! String) return null;
    if (sound == null && json.containsKey('sound')) return null;
    final hash = ownSoundOf(sound as String?);
    final ownJson = json['own'];
    if ((hash == null) != (ownJson == null && !json.containsKey('own'))) {
      return null;
    }
    if (sound != null && hash == null && !shippedSounds.contains(sound)) {
      return const RingCopy(later: true);
    }
    OwnSound? own;
    Uint8List? bytes;
    if (hash != null) {
      if (ownJson case {'bytes': final String b}) {
        try {
          bytes = base64.decode(b);
        } on FormatException {
          return null;
        }
        if (bytes.length > ownSoundMaxBytes ||
            !isIsoMedia(bytes) ||
            sha256.convert(bytes).toString() != hash) {
          return null;
        }
        final ms = ownJson['ms'];
        final name = ownJson['name'];
        if ((ms != null || ownJson.containsKey('ms')) &&
            (ms is! int || ms < 0 || ms >= ownSoundMaxMs)) {
          return null;
        }
        if ((name != null || ownJson.containsKey('name')) && name is! String) {
          return null;
        }
        final kept = name is String ? cleanName(name) : '';
        own = OwnSound(
          hash: hash,
          name: kept.isEmpty ? null : kept,
          ms: ms as int?,
        );
      } else {
        return null;
      }
    }
    return RingCopy(
      sound: sound,
      renag: renag.$1,
      escalation: escalation.$1,
      own: own,
      bytes: bytes,
      size: bytes?.length ?? 0,
    );
  }
}

/// Gives the new Routine [id] the Ring [ring] as it came in a Pack or a
/// Sent Item (obf-1259), at [date]: the bytes of a sound of one's own
/// kept first when they are at hand, then its field, its sound, Re-nag
/// and Escalation, each only when it has it. A Ring of a later version
/// writes nothing.
void writeRingCopy(Store store, String id, RingCopy ring, {DateTime? date}) {
  if (ring.later) return;
  if (ring.own case final own?) {
    if (ring.bytes case final bytes?) store.putSound(bytes);
    store.append(id, RoutineKeys.soundFile(own.hash), own.value, date: date);
  }
  for (final MapEntry(key: field, :value) in ring.parts.entries) {
    if (value != null) store.append(id, field, value, date: date);
  }
}

/// Writes null to every field of a sound of one's own the Routine [id]
/// holds but the one of [keep], in the order of their names, so its
/// bytes go (ADR 0020), also one a concurrent edit on another Device
/// left behind; returns whether it wrote any.
bool letGoOwnSounds(Store store, String id, {String? keep, DateTime? date}) {
  final held = [
    for (final MapEntry(:key, :value) in store.currentFields(id).entries)
      if (key.startsWith(RoutineKeys.soundFilePrefix) &&
          value != null &&
          (keep == null || key != RoutineKeys.soundFile(keep)))
        key,
  ]..sort();
  for (final field in held) {
    store.append(id, field, null, date: date);
  }
  return held.isNotEmpty;
}

/// Where a person's own Heads-ups of a Routine lie (obf-1046, ADR
/// 0052): the entity `headsups:<routine id>`, outside every Area like an
/// Override, so it is sealed under the personal key, goes only to the
/// user's own Devices, and only what they wrote counts.
abstract final class HeadsUpKeys {
  /// The id prefix, before the Routine's id.
  static const prefix = 'headsups:';

  /// The entity holding the Heads-ups of the Routine [routineId].
  static String of(String routineId) => '$prefix$routineId';

  /// On that entity: the offsets before the Occurrence's start in whole
  /// minutes, as decimal numbers joined by `,`, ascending, without
  /// duplicates; absent or null for none.
  static const headsUps = 'headsUps';

  /// The largest offset: 30 days, as far as the alarm plan looks ahead.
  static const maxMinutes = 43200;

  /// The offsets [value] holds, ascending and each once: a part that is
  /// not a number from 1 to [maxMinutes] in plain digits, without a sign
  /// or a leading zero, is left out.
  static List<int> read(String? value) {
    if (value == null) return const [];
    final minutes = <int>{};
    for (final part in value.split(',')) {
      if (part.isEmpty || part.length > 5 || part.startsWith('0')) continue;
      if (!part.codeUnits.every((c) => c >= 0x30 && c <= 0x39)) continue;
      final n = int.parse(part);
      if (n <= maxMinutes) minutes.add(n);
    }
    return minutes.toList()..sort();
  }

  /// [minutes] as [headsUps] holds them: those from 1 to [maxMinutes],
  /// ascending and each once; null for none.
  static String? write(Iterable<int> minutes) {
    final kept = {
      for (final m in minutes)
        if (m >= 1 && m <= maxMinutes) m,
    }.toList()..sort();
    return kept.isEmpty ? null : kept.join(',');
  }

  /// The Heads-ups the Routine editor offers for a timed schedule, in
  /// minutes: 5, 10, 15 and 30 min, 1 h, 2 h, 1 day, 2 days and 1 week.
  static const timedChoices = [5, 10, 15, 30, 60, 120, 1440, 2880, 10080];

  /// Those for an all-day schedule, which takes whole days only: 1, 2
  /// and 3 days and 1 week.
  static const allDayChoices = [1440, 2880, 4320, 10080];

  /// The Heads-ups the editor offers for a schedule all-day or not;
  /// "Custom…" follows them (obf-1087).
  static List<int> choices({required bool allDay}) =>
      allDay ? allDayChoices : timedChoices;

  /// The units a custom Heads-up is given in: all four for a timed
  /// schedule, days and weeks for an all-day one (obf-1087).
  static List<HeadsUpUnit> units({required bool allDay}) =>
      allDay ? const [HeadsUpUnit.days, HeadsUpUnit.weeks] : HeadsUpUnit.values;

  /// A custom Heads-up of [count] [unit]s in minutes, as [headsUps]
  /// holds it (obf-1087); null when [count] is not from 1 to
  /// [HeadsUpUnit.most], or [unit] is not one of [units] for the
  /// schedule.
  static int? minutesOf(int count, HeadsUpUnit unit, {required bool allDay}) {
    if (!units(allDay: allDay).contains(unit)) return null;
    if (count < 1 || count > unit.most) return null;
    return count * unit.inMinutes;
  }
}

/// A unit a custom Heads-up is given in (obf-1087).
enum HeadsUpUnit {
  minutes(1),
  hours(60),
  days(1440),
  weeks(10080);

  const HeadsUpUnit(this.inMinutes);

  /// How many minutes one of it is.
  final int inMinutes;

  /// The most of it a Heads-up can be, so it lies no further ahead than
  /// [HeadsUpKeys.maxMinutes]: 43200 minutes, 720 hours, 30 days or 4
  /// weeks.
  int get most => HeadsUpKeys.maxMinutes ~/ inMinutes;
}

/// Something to be done on a schedule, spawned from a Note (CONTEXT.md).
/// A Reminder is a Routine whose schedule happens once (ADR 0005).
class Routine {
  /// Entity id, `routine:<id>`.
  final String id;

  /// The Note it was spawned from, as stored; see [Routines.note] for
  /// the Note it shows under after a Merge.
  final String noteId;
  final Schedule schedule;

  /// When each Done Occurrence was checked off, by [Occurrence.key].
  final Map<String, DateTime> done;

  /// How often an ignored Occurrence fires again; null for the Device's
  /// default.
  final Duration? renag;

  /// After how many ignored Re-nags an Occurrence becomes a full-screen
  /// alarm with sound (CONTEXT.md, Escalation); null when it is off.
  final int? escalation;

  /// The sound it rings with on every Device in place of the Device's
  /// own (CONTEXT.md, Ring), as stored: a shipped one by its name, one of
  /// [shippedSounds] (obf-1256), or a sound of one's own,
  /// [RoutineKeys.ownSoundPrefix] and its hash ([ownSound], obf-1258);
  /// null for none, and for a Ring of a later version ([ringNewer]).
  final String? sound;

  /// The sound of one's own it rings with when [sound] names one, as its
  /// field reads (obf-1258); null otherwise. Its name and length are null
  /// while that field is not here.
  final OwnSound? ownSound;

  /// Whether its Ring is of a structure this version does not know (ADR
  /// 0034): a [RoutineKeys.ringVersion] other than absent or `1`, or a
  /// [RoutineKeys.sound] that is none of [shippedSounds] and no
  /// well-formed sound of one's own ([ownSoundOf]). It rings with the
  /// Device's own sound here, its own Re-nag and Escalation as read, and
  /// nothing here changes any of the three (obf-1257).
  final bool ringNewer;

  /// When the schedule was last written or the Routine last left the
  /// trash: Occurrences due before then were never asked for, so they
  /// neither Re-nag nor count as Missed. Null when unknown, which bounds
  /// nothing.
  final DateTime? scheduledAt;

  /// When the Routine was moved to the trash, or null when it is not
  /// there.
  final DateTime? trashed;

  /// The Note it went to the trash with, or null when it went on its own
  /// or is not in the trash.
  final String? trashedWith;

  /// When each skipped Occurrence was skipped, by [Occurrence.key]: by
  /// Skip or by Tomorrow (CONTEXT.md, Not today).
  final Map<String, DateTime> skipped;

  /// The keys of the Occurrences of [skipped] that Tomorrow skipped.
  final Set<String> tomorrow;

  /// The one-time Occurrences Tomorrow added that the schedule does not
  /// have, in order ([movedOccurrences]).
  final List<Occurrence> moved;

  const Routine({
    required this.id,
    required this.noteId,
    required this.schedule,
    this.done = const {},
    this.skipped = const {},
    this.tomorrow = const {},
    this.moved = const [],
    this.renag,
    this.escalation,
    this.sound,
    this.ownSound,
    this.ringNewer = false,
    this.scheduledAt,
    this.trashed,
    this.trashedWith,
  });

  bool get isReminder => schedule.once;

  bool get isTrashed => trashed != null;

  /// When [occurrence] was checked off, or null while it is not Done.
  DateTime? doneAt(Occurrence occurrence) => done[occurrence.key];

  /// When [occurrence] was skipped, or null while it is not. One that is
  /// Done as well counts as Done.
  DateTime? skippedAt(Occurrence occurrence) => skipped[occurrence.key];

  /// Whether [occurrence] is one Tomorrow added, a day after the one it
  /// skipped.
  bool isMoved(Occurrence occurrence) => moved.contains(occurrence);

  /// Whether [occurrence] is one of the Routine's: of its schedule, or
  /// added by Tomorrow.
  bool has(Occurrence occurrence) =>
      schedule.has(occurrence) || moved.contains(occurrence);

  /// The Routine's Occurrences from [from] to [to], both days included,
  /// those Tomorrow added among them, in order.
  List<Occurrence> between(Day from, Day to) =>
      occurrencesBetween(schedule, moved, from, to);

  /// The Routine's Occurrences on [day], all-day first, then by time.
  List<Occurrence> on(Day day) => between(day, day);

  /// The Routine's first Occurrence on [from] or after it, within the
  /// schedule's look-ahead; null when there is none.
  Occurrence? firstFrom(Day from) => firstOccurrenceFrom(schedule, moved, from);
}

/// The one-time Occurrences that Tomorrow on the Occurrences [tomorrow]
/// names added to [schedule], in order: each the day after the one it
/// skipped, at the same time, as long as that one is an Occurrence of
/// [schedule] or one added before it, and not one [schedule] has itself.
/// Keys that name no Occurrence are left out.
List<Occurrence> movedOccurrences(
  Schedule schedule,
  Iterable<String> tomorrow,
) {
  final origins = [
    for (final key in tomorrow)
      if (Occurrence.tryParse(key) case final o? when o.key == key) o,
  ]..sort();
  final moved = <Occurrence>[];
  for (final origin in origins) {
    if (!schedule.has(origin) && !moved.contains(origin)) continue;
    final target = Occurrence(origin.day.addDays(1), origin.time);
    if (!schedule.has(target) && !moved.contains(target)) moved.add(target);
  }
  return moved;
}

/// The Occurrences of [schedule] from [from] to [to] with those of
/// [moved] in that span, in order.
List<Occurrence> occurrencesBetween(
  Schedule schedule,
  List<Occurrence> moved,
  Day from,
  Day to,
) {
  final occurrences = schedule.between(from, to);
  final added = [
    for (final o in moved)
      if (!(o.day < from) && o.day <= to) o,
  ];
  if (added.isEmpty) return occurrences;
  return [...occurrences, ...added]..sort();
}

/// The first Occurrence of [schedule] or of [moved] on [from] or after
/// it; null when there is none.
Occurrence? firstOccurrenceFrom(
  Schedule schedule,
  List<Occurrence> moved,
  Day from,
) {
  var first = schedule.next(from, 1).firstOrNull;
  for (final o in moved) {
    if (o.day < from) continue;
    if (first == null || o.compareTo(first) < 0) first = o;
    break;
  }
  return first;
}

/// A Routine or Reminder whose schedule this version cannot read: one of
/// a later structure, or with a part it does not know (ADR 0034). It is
/// kept as it is, fires nothing here and nothing here changes it; the
/// apps show that a newer version of the app is needed for it.
class NewerRoutine {
  /// Entity id, `routine:<id>`.
  final String id;

  /// The Note it was spawned from, as stored.
  final String noteId;

  const NewerRoutine({required this.id, required this.noteId});
}

/// [routines] in alphabetical order of their names, as the list of all
/// Routines and Reminders shows them; [nameOf] gives the title the app
/// shows for one. A name counts by its first line, trimmed, in lower
/// case, compared by UTF-16 code units; equal names go by id, so the
/// order is the same every time and on every Device.
List<Routine> routinesByName(
  Iterable<Routine> routines,
  String Function(Routine routine) nameOf,
) {
  final keyed = [for (final r in routines) (r, _nameKey(nameOf(r)))];
  keyed.sort((a, b) {
    final byName = a.$2.compareTo(b.$2);
    return byName != 0 ? byName : a.$1.id.compareTo(b.$1.id);
  });
  return [for (final (routine, _) in keyed) routine];
}

String _nameKey(String name) =>
    name.trim().split(RegExp(r'\r?\n')).first.trim().toLowerCase();

/// One row of the Agenda: an Occurrence of a Routine, with the Note it
/// comes from and whether it is Done.
class AgendaRow {
  final Routine routine;
  final Occurrence occurrence;

  /// The Note the Routine links back to, or null when it is gone.
  final Note? note;

  const AgendaRow({
    required this.routine,
    required this.occurrence,
    required this.note,
  });

  DateTime? get done => routine.doneAt(occurrence);

  /// When it was skipped; null while it is not (CONTEXT.md, Skip).
  DateTime? get skipped => routine.skippedAt(occurrence);

  /// Whether Tomorrow added it, a day after the one it skipped.
  bool get moved => routine.isMoved(occurrence);
}

/// The home screen's content (CONTEXT.md): today's Occurrences, all-day
/// first and then by time, tomorrow's the same way, and those of the
/// days after when asked for.
class Agenda {
  final Day today;
  final List<AgendaRow> todayRows;
  final List<AgendaRow> tomorrowRows;

  /// The rows of each day after tomorrow, one list per day, in order.
  final List<List<AgendaRow>> laterRows;

  const Agenda({
    required this.today,
    required this.todayRows,
    required this.tomorrowRows,
    this.laterRows = const [],
  });

  Day get tomorrow => today.addDays(1);

  /// The day of `laterRows[index]`.
  Day later(int index) => today.addDays(2 + index);
}

/// Spawning, changing and checking off Routines and Reminders.
class Routines {
  final Store store;

  Routines(this.store);

  /// Spawns a Routine (or a Reminder, when [schedule] happens once) from
  /// the Note [noteId]. The Note leaves Unsorted; it can spawn several.
  /// [within] writes more of it in the same batch, given its id.
  Routine spawn(
    String noteId,
    Schedule schedule, {
    void Function(String id)? within,
  }) {
    final note = Notes(store).byId(noteId);
    if (note == null || note.isTrashed || note.isMerged) {
      throw ArgumentError.value(noteId, 'noteId', 'not a Note in the lists');
    }
    if (!store.mayManage(store.areaOf(noteId))) {
      throw StateError('not a Manager of the Area of $noteId');
    }
    final id = 'routine:${Store.newId()}';
    store.batch(() {
      store.append(id, RoutineKeys.type, RoutineKeys.typeRoutine);
      store.append(id, RoutineKeys.note, noteId);
      _writeSchedule(id, schedule);
      if (!note.spawned) {
        store.append(
          noteId,
          NoteKeys.spawned,
          store.clock().toUtc().toIso8601String(),
        );
      }
      within?.call(id);
    });
    return byId(id) ??
        (throw StateError('$id does not read back after it was written'));
  }

  /// Creates a Routine without a Note at hand: its Note, holding [text],
  /// is captured behind the scenes and is not Unsorted (ADR 0005).
  Routine create(String text, Schedule schedule) =>
      spawn(Notes(store).capture(_text(text)).id, schedule);

  /// Gives the Routine [id] a new schedule. What was Done stays Done.
  /// The same schedule again writes nothing, so it keeps what was Missed.
  void reschedule(String id, Schedule schedule) {
    _require(id);
    store.batch(() => _writeSchedule(id, schedule));
  }

  /// Gives the Routine [id] its own Re-nag interval, part of its Ring,
  /// or back the Device's default with null. The same again writes
  /// nothing; any other is refused while its Ring is of a later version
  /// ([Routine.ringNewer], obf-1257).
  void setRenag(String id, Duration? renag) {
    final routine = _require(id);
    if (routine.renag == renag) return;
    _refuseNewerRing(routine);
    if (renag != null && renag.inMinutes < 1) {
      throw ArgumentError.value(renag, 'renag', 'at least a minute');
    }
    store.append(id, RoutineKeys.renag, renag?.inMinutes.toString());
  }

  /// Turns Escalation on for the Routine [id], part of its Ring, after
  /// [after] ignored Re-nags, or off with null. The same again writes
  /// nothing; any other is refused while its Ring is of a later version
  /// ([Routine.ringNewer], obf-1257).
  void setEscalation(String id, int? after) {
    final routine = _require(id);
    if (routine.escalation == after) return;
    _refuseNewerRing(routine);
    if (after != null && after < 1) {
      throw ArgumentError.value(after, 'after', 'at least one Re-nag');
    }
    store.append(id, RoutineKeys.escalation, after?.toString());
  }

  /// Gives the Routine [id] the shipped sound [sound] to ring with on
  /// every Device, one of [shippedSounds], or with null back each
  /// Device's own (obf-1256). The same again writes nothing; any other is
  /// refused while its Ring is of a later version ([Routine.ringNewer]),
  /// and a name that is no shipped sound is refused. A sound of one's own
  /// it rang with is let go ([setOwnSound], obf-1258).
  void setSound(String id, String? sound) {
    final routine = _require(id);
    if (routine.sound == sound) return;
    _refuseNewerRing(routine);
    if (sound != null && !shippedSounds.contains(sound)) {
      throw ArgumentError.value(sound, 'sound', 'not a shipped sound');
    }
    final letGo = store.batch(() {
      store.append(id, RoutineKeys.sound, sound);
      // A draft of an AI Task lets nothing go (obf-1288): the user's own
      // sound stays until the change is accepted.
      if (store.drafter != null) return false;
      return _letGoOwnSounds(id);
    });
    if (letGo) store.dropRemovedBlobs();
  }

  /// Gives the Routine [id] a sound of one's own to ring with on every
  /// Device (obf-1258, ADR 0086): [bytes], AAC in `.m4a`, kept as the blob
  /// [ownSoundKind] of their hash, [ms] long, picked as the file [name]
  /// or recorded without one. Refused when it lasts [ownSoundMaxMs] or
  /// longer, weighs more than [ownSoundMaxBytes] or is no ISO media file
  /// ([isIsoMedia]), and while the Ring is of a later version
  /// ([Routine.ringNewer]). The sound it rings with already writes
  /// nothing; every other sound of one's own the Routine held is let go.
  void setOwnSound(
    String id,
    Uint8List bytes, {
    String? name,
    required int ms,
  }) {
    final routine = _require(id);
    if (ms < 0 || ms >= ownSoundMaxMs) {
      throw ArgumentError.value(ms, 'ms', 'not under 30 seconds');
    }
    if (bytes.length > ownSoundMaxBytes) {
      throw ArgumentError.value(bytes.length, 'bytes', 'more than 4 MiB');
    }
    if (!isIsoMedia(bytes)) {
      throw ArgumentError.value(bytes.length, 'bytes', 'no ISO media file');
    }
    final hash = sha256.convert(bytes).toString();
    final sound = '${RoutineKeys.ownSoundPrefix}$hash';
    if (routine.sound == sound) return;
    _refuseNewerRing(routine);
    final kept = name == null ? '' : cleanName(name);
    store.putSound(bytes);
    final letGo = store.batch(() {
      store.append(
        id,
        RoutineKeys.soundFile(hash),
        OwnSound(hash: hash, name: kept.isEmpty ? null : kept, ms: ms).value,
      );
      store.append(id, RoutineKeys.sound, sound);
      return _letGoOwnSounds(id, keep: hash);
    });
    if (letGo) store.dropRemovedBlobs();
  }

  /// Writes null to every field of a sound of one's own the Routine [id]
  /// holds but the one of [keep], in the order of their names, so its
  /// bytes go (ADR 0020), also one a concurrent edit on another Device
  /// left behind; returns whether it wrote any.
  bool _letGoOwnSounds(String id, {String? keep}) =>
      letGoOwnSounds(store, id, keep: keep);

  /// Refuses a change to the Ring of [routine] while it is of a later
  /// version ([Routine.ringNewer]): nothing here changes it.
  static void _refuseNewerRing(Routine routine) {
    if (routine.ringNewer) {
      throw StateError(
        'the Ring of ${routine.id} is of a structure not known here',
      );
    }
  }

  /// The Heads-ups of the Routine [routineId] for this person (obf-1046):
  /// the offsets before an Occurrence's start in whole minutes,
  /// ascending, as one of the user's own Devices set them last. What
  /// another person's Device wrote counts for nothing, so in a Shared
  /// Area each person has their own.
  List<int> headsUps(String routineId) => HeadsUpKeys.read(
    store.currentByOwn(HeadsUpKeys.of(routineId), HeadsUpKeys.headsUps),
  );

  /// Sets the Heads-ups of the Routine [routineId] for this person alone
  /// (obf-1046), kept like an Override: on the user's own Devices only,
  /// whatever their role in its Area. Offsets outside 1 to
  /// [HeadsUpKeys.maxMinutes] are left out; none clears them; the same
  /// again writes nothing. Throws an [ArgumentError] for an id that is no
  /// Routine.
  void setHeadsUps(String routineId, List<int> minutes) {
    if (byId(routineId) == null) {
      throw ArgumentError.value(routineId, 'routineId', 'not a Routine');
    }
    final value = HeadsUpKeys.write(minutes);
    if (value == HeadsUpKeys.write(headsUps(routineId))) return;
    store.append(HeadsUpKeys.of(routineId), HeadsUpKeys.headsUps, value);
  }

  /// Moves the Routine [id] to the trash: it leaves the Agenda, fires
  /// no more and is never Missed, and can be restored until
  /// [Notes.trashKeep] has passed. Its Note stays, and stays out of
  /// Unsorted.
  void trash(String id) {
    _require(id);
    store.append(id, RoutineKeys.trashed, _now());
  }

  /// Brings the Routine [id] back from the trash. Its schedule goes on
  /// where it always was (ADR 0006); what fell due while it was in the
  /// trash is not Missed.
  void restore(String id) {
    final routine = byId(id);
    if (routine == null || !routine.isTrashed) {
      throw ArgumentError.value(id, 'id', 'not a Routine in the trash');
    }
    store.batch(() => _untrash(routine));
  }

  /// Moves the Note [noteId] to the trash with the Routines and
  /// Reminders it spawned, those of the Notes merged into it included:
  /// they come back with it ([restoreNote]). A Note never leaves a
  /// Routine behind (#262); one is kept only by moving it off the Note
  /// first.
  void trashNote(String noteId) {
    final routines = ofNote(noteId);
    store.batch(() {
      Notes(store).trash(noteId);
      // The same moment as the Note's, so both are purged together.
      final at = store.current(noteId, NoteKeys.trashed) ?? _now();
      for (final routine in routines) {
        store.append(routine.id, RoutineKeys.trashed, at);
        store.append(routine.id, RoutineKeys.trashedWith, noteId);
      }
    });
  }

  /// Moves the listed [notes] to the trash, in their order, each as
  /// [trashNote] moves it and with what [trashNote] takes along: the
  /// Routines and Reminders are read once for all of them, not once per
  /// Note, and a Note's trash moment is the one just written, not read
  /// back (obf-1093). Each Note is a transaction of its own, so another
  /// connection to the database, such as the app's while this runs
  /// beside it, waits at most for one Note; [progress] hears how many
  /// are in, before the first and after each.
  void trashNotes(
    List<Note> notes, {
    void Function(int trashed, int of)? progress,
  }) {
    trashNotesStopping(notes, progress: progress);
  }

  /// As [trashNotes], asking [stop] before each Note (obf-1078): once it
  /// says so, the Notes in the trash stay there, the others where they
  /// are, and it answers false; true once all are in.
  bool trashNotesStopping(
    List<Note> notes, {
    void Function(int trashed, int of)? progress,
    bool Function()? stop,
  }) {
    final byNote = <String, List<Routine>>{};
    for (final routine in all()) {
      if (note(routine) case final note?) {
        (byNote[note.id] ??= []).add(routine);
      }
    }
    progress?.call(0, notes.length);
    for (final (i, note) in notes.indexed) {
      if (stop?.call() ?? false) return false;
      store.batch(() {
        final at = _now();
        store.append(note.id, NoteKeys.trashed, at);
        for (final routine in byNote[note.id] ?? const <Routine>[]) {
          store.append(routine.id, RoutineKeys.trashed, at);
          store.append(routine.id, RoutineKeys.trashedWith, note.id);
        }
      });
      progress?.call(i + 1, notes.length);
    }
    return true;
  }

  /// Deletes the Section of the Note [noteId] merged into another
  /// (obf-1349): its Merge undone ([Notes.undoMerge]), a list's Lines
  /// going back with it, then it goes to the trash as [trashNote] moves a
  /// Note, all in one batch. Restored, it is a Note of its own. Refused
  /// unless [Notes.mayUndoMerge].
  void trashMergedNote(String noteId) {
    final notes = Notes(store);
    if (!notes.mayUndoMerge(noteId)) {
      throw StateError('the Section $noteId may not be deleted here');
    }
    store.batch(() {
      notes.undoMerge(noteId);
      trashNote(noteId);
    });
  }

  /// Takes back [trashMergedNote] (obf-1349): the Note [noteId] out of the
  /// trash with what went there with it and merged into [intoId] again,
  /// in one batch. Nothing is written where a sync, the Trash or another
  /// step got there first: the Note not in the trash, not this Device's
  /// to change, or no longer fit to merge into [intoId].
  void restoreMergedNote(String noteId, String intoId) {
    final notes = Notes(store);
    final note = notes.byId(noteId);
    if (note == null || !note.isTrashed || note.isMerged) return;
    if (!store.mayChange(noteId)) return;
    store.batch(() {
      restoreNote(noteId);
      if (notes.mayMergeInto(noteId, intoId)) notes.merge(noteId, intoId);
    });
  }

  /// Brings the Note [noteId] back from the trash, with the Routines and
  /// Reminders that went there with it.
  void restoreNote(String noteId) {
    store.batch(() {
      Notes(store).restore(noteId);
      for (final id in store.entitiesOfType(RoutineKeys.typeRoutine)) {
        final routine = byId(id);
        if (routine != null && routine.trashedWith == noteId) {
          _untrash(routine);
        }
      }
    });
  }

  /// When the trashed [routine] is purged; null when it is not in the
  /// trash.
  DateTime? purgeAt(Routine routine) => routine.trashed?.add(Notes.trashKeep);

  /// The Routines and Reminders trashed on their own that can still be
  /// restored, most recently deleted first. Those trashed with their
  /// Note come back with it and are not listed.
  List<Routine> trashed() {
    final now = store.clock().toUtc();
    final routines = [
      for (final id in store.entitiesOfType(RoutineKeys.typeRoutine))
        if (byId(id) case final routine? when routine.trashedWith == null)
          if (purgeAt(routine) case final at? when now.isBefore(at)) routine,
    ];
    routines.sort(
      (a, b) => (b.trashed ?? DateTime(0)).compareTo(a.trashed ?? DateTime(0)),
    );
    return routines;
  }

  /// Purges every Routine and Reminder that has been in the trash for
  /// [Notes.trashKeep]; those trashed with a Note go with it, on the same
  /// day. The log keeps their entries; nothing shows them again.
  void purgeTrash() {
    final now = store.clock().toUtc();
    store.batch(() {
      for (final id in purgeable(due: now)) {
        store.append(id, RoutineKeys.type, null);
      }
    });
  }

  /// The Routines and Reminders in the trash a purge removes, by id: with
  /// [due], those that have been there for [Notes.trashKeep] by then;
  /// without, every one, as "Empty the trash now" removes them
  /// (obf-1095).
  @internal
  List<String> purgeable({DateTime? due}) => [
    for (final id in store.entitiesOfType(RoutineKeys.typeRoutine))
      if (byId(id) case final routine?)
        if (purgeAt(routine) case final at?
            when due == null || !due.isBefore(at))
          // In the trash in the log, as for a Note ([Notes.purgeable]).
          if (store.logged(id, RoutineKeys.trashed) != null)
            // Only where this Device may change it (ADR 0013).
            if (store.mayChangeRoutine(id)) id,
  ];

  /// Checks off [occurrence] of the Routine [id] as Done, at [at] or the
  /// store's now: [at] is when it was tapped on a notification, applied
  /// later. Early or late, the schedule stays as it is (ADR 0006).
  void markDone(String id, Occurrence occurrence, {DateTime? at}) {
    final routine = _require(id);
    if (!routine.has(occurrence)) {
      throw ArgumentError.value(occurrence, 'occurrence', 'not due then');
    }
    store.append(
      id,
      RoutineKeys.done(occurrence),
      (at ?? store.clock()).toUtc().toIso8601String(),
    );
  }

  /// Skips [occurrence] of the Routine [id] (CONTEXT.md, Skip), at [at]
  /// or the store's now: it is neither Done nor Missed, rings no more and
  /// leaves the Adherence. The schedule stays as it is (ADR 0006).
  /// Refused for an Occurrence already Done, and where this Device may
  /// not check off.
  void skip(String id, Occurrence occurrence, {DateTime? at}) =>
      _writeSkip(id, occurrence, at, tomorrow: false);

  /// Not today ▸ Tomorrow: skips [occurrence] of the Routine [id] as
  /// [skip] does, and adds a one-time Occurrence of the Routine the day
  /// after it at the same time. The schedule stays as it is (ADR 0006);
  /// when it has that Occurrence already, nothing is added.
  void tomorrow(String id, Occurrence occurrence, {DateTime? at}) =>
      _writeSkip(id, occurrence, at, tomorrow: true);

  /// Takes back the Skip or Tomorrow of [occurrence] of the Routine [id]:
  /// it is due again as before, and an Occurrence Tomorrow added for it
  /// is gone; what was Done on that one stays Done.
  void unskip(String id, Occurrence occurrence) {
    final routine = _require(id);
    _requireCheckOff(id);
    if (routine.skippedAt(occurrence) == null) return;
    store.append(id, RoutineKeys.skip(occurrence), null);
  }

  void _writeSkip(
    String id,
    Occurrence occurrence,
    DateTime? at, {
    required bool tomorrow,
  }) {
    final routine = _require(id);
    if (!routine.has(occurrence)) {
      throw ArgumentError.value(occurrence, 'occurrence', 'not due then');
    }
    _requireCheckOff(id);
    if (routine.doneAt(occurrence) != null) {
      throw StateError('$occurrence of $id is Done');
    }
    final when = (at ?? store.clock()).toUtc().toIso8601String();
    store.append(
      id,
      RoutineKeys.skip(occurrence),
      tomorrow ? '$when ${RoutineKeys.tomorrowMark}' : when,
    );
  }

  void _requireCheckOff(String id) {
    if (!store.mayCheckOff(id)) {
      throw StateError('no role in the Shared Area of $id');
    }
  }

  /// What a [RoutineKeys.skip] value [value] says: when the Occurrence
  /// was skipped and whether by Tomorrow; null when it says nothing this
  /// version reads. A word after the moment other than
  /// [RoutineKeys.tomorrowMark] is a later version's: a skip, moving
  /// nothing here.
  static ({DateTime at, bool tomorrow})? skipOf(String value) {
    final space = value.indexOf(' ');
    final text = space < 0 ? value : value.substring(0, space);
    if (!_instant.hasMatch(text)) return null;
    final at = DateTime.tryParse(text);
    // A moment the calendar has, as the Rust core reads it.
    if (at == null ||
        at.toIso8601String().substring(0, 19) != text.substring(0, 19)) {
      return null;
    }
    return (
      at: at,
      tomorrow:
          space >= 0 && value.substring(space + 1) == RoutineKeys.tomorrowMark,
    );
  }

  static final _instant = RegExp(
    r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,6})?Z$',
  );

  /// Checks off [occurrence] of the Routine [id] as [markDone] does, the
  /// way the user's Done does it everywhere (#211): with "Move a Note to
  /// the Trash when its one-time Reminder is done" on
  /// ([PersonSettings.trashesDoneReminder]), a Reminder that is the only
  /// Routine or Reminder of a plain Note this Device may change moves the
  /// Note to the trash with it, as "Done and move to trash" does (#215).
  /// Returns whether it did. Unchecking it later leaves the Note there;
  /// it comes back from the trash.
  bool checkOff(String id, Occurrence occurrence, {DateTime? at}) =>
      store.batch(() {
        markDone(id, occurrence, at: at);
        final note = _trashedWhenDone(_require(id));
        if (note == null) return false;
        trashNote(note.id);
        return true;
      });

  /// The Note Done on [routine] moves to the trash ([checkOff]); null
  /// when none does.
  Note? _trashedWhenDone(Routine routine) {
    if (!store.trashesDoneReminder || !routine.isReminder) return null;
    final note = this.note(routine);
    if (note == null || note.isTrashed || note.isMerged) return null;
    if (NoteKinds(store).of(note.id) != NoteKind.plain) return null;
    if (!store.mayChange(note.id)) return null;
    final linked = ofNote(note.id);
    if (linked.length != 1 || linked.single.id != routine.id) return null;
    return note;
  }

  /// Unchecks [occurrence] of the Routine [id] again.
  void unmarkDone(String id, Occurrence occurrence) {
    _require(id);
    store.append(id, RoutineKeys.done(occurrence), null);
  }

  /// The Routine [id], trashed or not, or null when there is none.
  Routine? byId(String id) {
    final fields = store.currentFields(id);
    if (fields[RoutineKeys.type] != RoutineKeys.typeRoutine) return null;
    final noteId = fields[RoutineKeys.note];
    final schedule = scheduleOf(fields);
    if (noteId == null || schedule == null) return null;
    final renag = int.tryParse(fields[RoutineKeys.renag] ?? '');
    final escalation = int.tryParse(fields[RoutineKeys.escalation] ?? '');
    final ringNewer = ringIsNewer(fields);
    final sound = ringNewer ? null : fields[RoutineKeys.sound];
    final ownHash = ownSoundOf(sound);
    final trashed = fields[RoutineKeys.trashed];
    final skipped = <String, DateTime>{};
    final tomorrow = <String>{};
    for (final MapEntry(:key, :value) in fields.entries) {
      if (!key.startsWith(RoutineKeys.skipPrefix) || value == null) continue;
      final occurrence = key.substring(RoutineKeys.skipPrefix.length);
      final skip = skipOf(value);
      if (skip == null || Occurrence.tryParse(occurrence)?.key != occurrence) {
        continue;
      }
      skipped[occurrence] = skip.at;
      if (skip.tomorrow) tomorrow.add(occurrence);
    }
    DateTime? scheduledAt;
    final history = store.history(id);
    for (final entry in history) {
      // Leaving the trash bounds what was asked for like a new schedule.
      if (!RoutineKeys.scheduleFields.contains(entry.field) &&
          entry.field != RoutineKeys.trashed) {
        continue;
      }
      if (scheduledAt == null || entry.date.isAfter(scheduledAt)) {
        scheduledAt = entry.date;
      }
    }
    return Routine(
      id: id,
      noteId: noteId,
      schedule: schedule,
      renag: renag == null || renag < 1 ? null : Duration(minutes: renag),
      escalation: escalation == null || escalation < 1 ? null : escalation,
      sound: sound,
      ownSound: ownHash == null
          ? null
          : OwnSound.read(ownHash, fields[RoutineKeys.soundFile(ownHash)]),
      ringNewer: ringNewer,
      scheduledAt: scheduledAt,
      trashed: trashed == null ? null : DateTime.parse(trashed),
      trashedWith: trashed == null ? null : fields[RoutineKeys.trashedWith],
      skipped: skipped,
      tomorrow: tomorrow,
      moved: movedOccurrences(schedule, tomorrow),
      done: {
        // An Occurrence of a Routine that ran a Session is Done too once
        // every pick has an entry (ADR 0029), whether the Note is still a
        // Session or not (ADR 0039); a check-off, written below, keeps
        // its moment.
        if (fields.keys.any((k) => k.startsWith(SessionKeys.pickPrefix)))
          ...SessionMarks.of(store, id).doneFromEntries(store),
        // Spawned from a Checklist, once every Line is checked for it
        // (ADR 0030).
        if (fields.keys.any((k) => k.startsWith(ChecklistKeys.checkPrefix)))
          ...LineChecks.read(
            store,
            id,
            history,
          ).done(store, {noteId, ?Notes(store).byId(noteId)?.mergedInto}),
        for (final MapEntry(:key, :value) in fields.entries)
          if (key.startsWith(RoutineKeys.donePrefix) && value != null)
            key.substring(RoutineKeys.donePrefix.length): DateTime.parse(value),
      },
    );
  }

  /// The schedule the Routine [fields] hold, or null when they hold none
  /// or one this version cannot read ([scheduleIsNewer]).
  static Schedule? scheduleOf(Map<String, String?> fields) {
    if (!_knownScheduleVersion(fields)) return null;
    final start = Day.tryParse(fields[RoutineKeys.start] ?? '');
    if (start == null) return null;
    final ruleText = fields[RoutineKeys.rule];
    final rule = ruleText == null ? null : Recurrence.tryParse(ruleText);
    if (ruleText != null && rule == null) return null;
    final timesText = fields[RoutineKeys.times] ?? '';
    final times = <ClockTime>[];
    // Empty for all day; a time this version cannot read is a part it
    // does not know, not one to leave out.
    if (timesText.isNotEmpty) {
      for (final text in timesText.split(',')) {
        final time = ClockTime.tryParse(text);
        if (time == null) return null;
        times.add(time);
      }
    }
    try {
      return Schedule(start: start, times: times, rule: rule);
    } on ArgumentError {
      return null;
    }
  }

  /// Whether the Routine [fields] hold a schedule this version cannot
  /// read (ADR 0034): of a later structure, its [RoutineKeys.scheduleVersion]
  /// anything but absent or `1`, or with a start, times or rule it does
  /// not know. Fields without a start or a version hold no schedule.
  static bool scheduleIsNewer(Map<String, String?> fields) =>
      scheduleOf(fields) == null &&
      (!_knownScheduleVersion(fields) || fields[RoutineKeys.start] != null);

  /// Whether the Ring the Routine [fields] hold is of a structure this
  /// version does not know (ADR 0034, obf-1256): its
  /// [RoutineKeys.ringVersion] anything but absent or `1`, or its
  /// [RoutineKeys.sound] there and none of [shippedSounds], an empty one
  /// included, nor a well-formed sound of one's own ([ownSoundOf],
  /// obf-1258).
  static bool ringIsNewer(Map<String, String?> fields) {
    final version = fields[RoutineKeys.ringVersion];
    if (version != null && version != '1') return true;
    final sound = fields[RoutineKeys.sound];
    return sound != null &&
        !shippedSounds.contains(sound) &&
        ownSoundOf(sound) == null;
  }

  static bool _knownScheduleVersion(Map<String, String?> fields) =>
      switch (fields[RoutineKeys.scheduleVersion]) {
        null || '1' => true,
        _ => false,
      };

  /// The Routine [id] when its schedule needs a newer version of the app
  /// ([scheduleIsNewer]), trashed or not; else null.
  NewerRoutine? newerById(String id) {
    final fields = store.currentFields(id);
    if (fields[RoutineKeys.type] != RoutineKeys.typeRoutine) return null;
    final noteId = fields[RoutineKeys.note];
    if (noteId == null || !scheduleIsNewer(fields)) return null;
    return NewerRoutine(id: id, noteId: noteId);
  }

  /// Every Routine and Reminder not in the trash whose schedule needs a
  /// newer version of the app, by id: [all] leaves them out.
  List<NewerRoutine> newer() => [
    for (final id in store.entitiesOfType(RoutineKeys.typeRoutine)..sort())
      if (newerById(id) case final routine?
          when store.current(id, RoutineKeys.trashed) == null)
        routine,
  ];

  /// The Routines and Reminders of [newer] the Note [noteId] spawned,
  /// those of the Notes merged into it included.
  List<NewerRoutine> newerOfNote(String noteId) => [
    for (final routine in newer())
      if (noteOfNewer(routine)?.id == noteId) routine,
  ];

  /// The Note [routine] shows under, as [note] finds it for a Routine.
  Note? noteOfNewer(NewerRoutine routine) {
    final notes = Notes(store);
    final note = notes.byId(routine.noteId);
    final into = note?.mergedInto;
    return into == null ? note : notes.byId(into);
  }

  /// Every Routine and Reminder not in the trash, read once and kept
  /// until the log changes (obf-1162): every list, search and the Note
  /// editor ask for them, and each read replays every Routine's log.
  /// The list is shared by every caller, so nobody changes it.
  List<Routine> all() => store.workedOut(
    _AllRoutines,
    () => List<Routine>.unmodifiable([
      for (final id in store.entitiesOfType(RoutineKeys.typeRoutine))
        if (byId(id) case final routine? when !routine.isTrashed) routine,
    ]),
  );

  /// The Note [routine] links back to: the Note it was spawned from, or
  /// the one that Note was merged into; it may be in the trash. Null when
  /// it is gone for good.
  Note? note(Routine routine) {
    final notes = Notes(store);
    final note = notes.byId(routine.noteId);
    final into = note?.mergedInto;
    return into == null ? note : notes.byId(into);
  }

  /// The Routines and Reminders the Note [noteId] spawned, those of the
  /// Notes merged into it included, without those in the trash.
  List<Routine> ofNote(String noteId) => [
    for (final routine in all())
      if (note(routine)?.id == noteId) routine,
  ];

  /// The Agenda at the store's now, with days as [wallClock] shows them,
  /// over [days] days from today; never fewer than today and tomorrow.
  /// An Occurrence that starts in a pause of its Routine is not on it
  /// unless it is Done (obf-1378).
  Agenda agenda(WallClock wallClock, {int days = 2}) {
    final today = Day.today(store.clock(), wallClock);
    final routines = [for (final r in all()) (r, note(r))];
    final pauses = this.pauses;
    final allDay = pauses.byRoutine.isEmpty
        ? DeviceSettings.defaultAllDayFrom
        : store.allDayFrom;
    List<AgendaRow> rowsOn(Day day) => [
      for (final (routine, note) in routines)
        for (final occurrence in routine.on(day))
          if (routine.doneAt(occurrence) != null ||
              !pauses.holdsOccurrence(routine, occurrence, wallClock, allDay))
            AgendaRow(routine: routine, occurrence: occurrence, note: note),
    ]..sort(_agendaOrder);

    return Agenda(
      today: today,
      todayRows: rowsOn(today),
      tomorrowRows: rowsOn(today.addDays(1)),
      laterRows: [for (var i = 2; i < days; i++) rowsOn(today.addDays(i))],
    );
  }

  /// What lies on each day of [month] in [year] for the month calendar:
  /// the Occurrences of the Routines and Reminders not due more than once
  /// a week ([Schedule.moreThanWeekly]), those Tomorrow added among them,
  /// by day, each day's in the Agenda's order. A day with nothing on it
  /// is left out, and as on the Agenda an Occurrence that starts in a
  /// pause of its Routine on [wallClock] unless it is Done (obf-1378).
  /// Each Routine's Occurrences are read once for the month.
  Map<Day, List<AgendaRow>> monthMarks(
    int year,
    int month,
    WallClock wallClock,
  ) {
    final first = Day(year, month, 1);
    final last = Day(year, month + 1, 1).addDays(-1);
    final pauses = this.pauses;
    final allDay = pauses.byRoutine.isEmpty
        ? DeviceSettings.defaultAllDayFrom
        : store.allDayFrom;
    final byDay = <Day, List<AgendaRow>>{};
    for (final routine in all()) {
      if (routine.schedule.moreThanWeekly) continue;
      final occurrences = routine.between(first, last);
      if (occurrences.isEmpty) continue;
      final note = this.note(routine);
      for (final occurrence in occurrences) {
        if (routine.doneAt(occurrence) == null &&
            pauses.holdsOccurrence(routine, occurrence, wallClock, allDay)) {
          continue;
        }
        (byDay[occurrence.day] ??= []).add(
          AgendaRow(routine: routine, occurrence: occurrence, note: note),
        );
      }
    }
    for (final rows in byDay.values) {
      rows.sort(_agendaOrder);
    }
    return Map.fromEntries(
      byDay.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
    );
  }

  /// What the cards tick today (#215), by the id of the Note each
  /// Routine and Reminder shows under, with days as [wallClock] shows
  /// them: of each with an Occurrence today, in the order of today's
  /// Agenda, its first one today neither Done nor skipped, else its last
  /// one today. Read once for all the cards of a list.
  Map<String, List<AgendaRow>> todayByNote(WallClock wallClock) {
    final byRoutine = <String, AgendaRow>{};
    for (final row in agenda(wallClock).todayRows) {
      final held = byRoutine[row.routine.id];
      if (held == null || held.done != null || held.skipped != null) {
        byRoutine[row.routine.id] = row;
      }
    }
    final byNote = <String, List<AgendaRow>>{};
    for (final row in byRoutine.values) {
      if (row.note case final note?) (byNote[note.id] ??= []).add(row);
    }
    return byNote;
  }

  /// Writes the fields of [schedule] that differ from what is there.
  void _writeSchedule(String id, Schedule schedule) {
    final current = store.currentFields(id);
    void write(String field, String? value) {
      if (current.containsKey(field) && current[field] == value) return;
      store.append(id, field, value);
    }

    write(RoutineKeys.start, schedule.start.toString());
    write(RoutineKeys.times, schedule.times.join(','));
    write(RoutineKeys.rule, schedule.rule?.format());
  }

  // The writes behind restore, for use inside one batch.
  void _untrash(Routine routine) {
    store.append(routine.id, RoutineKeys.trashed, null);
    if (routine.trashedWith != null) {
      store.append(routine.id, RoutineKeys.trashedWith, null);
    }
  }

  String _now() => store.clock().toUtc().toIso8601String();

  /// The Routine [id], which must not be in the trash.
  Routine _require(String id) {
    final routine = byId(id);
    if (routine == null || routine.isTrashed) {
      throw ArgumentError.value(id, 'id', 'not a Routine');
    }
    return routine;
  }

  static String _text(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(text, 'text', 'must not be empty');
    }
    return trimmed;
  }
}

/// The order of a day's rows on the Agenda: by Occurrence, all-day
/// first, then by the Note's text, then by the Routine's id.
int _agendaOrder(AgendaRow a, AgendaRow b) {
  final byTime = a.occurrence.compareTo(b.occurrence);
  if (byTime != 0) return byTime;
  final byText = (a.note?.text ?? '').compareTo(b.note?.text ?? '');
  if (byText != 0) return byText;
  return a.routine.id.compareTo(b.routine.id);
}

/// The key [Routines.all] keeps its list under ([Store.workedOut]).
abstract final class _AllRoutines {}
