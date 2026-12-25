/// AXT files (obf-1144, ADR 0056): Notes, with their Reminders and
/// Routines, as records of the open standard AXT for small apps to
/// exchange typed records, written and read through the library
/// `axt_protocol`. A Note goes as an AXT `Note`, a Note with a Reminder
/// or Routine as a `Task`; a `Note`, a `Task` and an `Appointment` that
/// come in become Notes, a `Person` a Person, and every other type a
/// Plain Note of its fields by their names and icons (obf-1033,
/// obf-1290, ADR 0085), each with the Relations of its record: a record
/// linked to another record of its sender becomes a part of that
/// record's Note (obf-1289, ADR 0073), and a numeric `Measurement` so
/// linked an entry of a Tally that is (obf-1290). The desktop core reads and writes the same records
/// (`axt.rs`); the file's bytes differ, as the library draws its sync
/// marker and the low bits of each version at random.
/// Apps nearby exchange the same records over a live connection
/// (`axt_nearby.dart`). A Profile goes as a record of Old Brain Fix's own
/// type, in a file or between two phones nearby (`axt_profile.dart`).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:axt_protocol/axt_protocol.dart';
import 'package:axt_protocol/examples.dart' as ax;
import 'package:crypto/crypto.dart';

import 'axt_key.dart';
import 'axt_state.dart';
import 'axt_types.dart';
import 'entry.dart';
import 'logins.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'person_notes.dart';
import 'places.dart';
import 'profiles.dart';
import 'relations.dart';
import 'routines.dart';
import 'schedule.dart';
import 'shared_areas.dart';
import 'signing.dart';
import 'store.dart';
import 'tallies.dart';
import 'tally_units.dart';
import 'text_format.dart';
import 'text_tags.dart';

part 'axt_nearby.dart';
part 'axt_profile.dart';

/// The full names of the AXT types Old Brain Fix writes or maps.
abstract final class AxtTypes {
  static const note = 'axt.example.v1.Note';
  static const task = 'axt.example.v1.Task';
  static const appointment = 'axt.example.v1.Appointment';
  static const person = 'axt.example.v1.Person';
  static const pet = 'axt.example.v1.Pet';
  static const measurement = 'axt.example.v1.Measurement';

  /// Old Brain Fix's own type of a Profile card (obf-1332, ADR 0088): a
  /// record of it is never a Note; its card goes to the card reader.
  static const profileCard = 'oldbrainfix.v1.ProfileCard';

  /// The types a record of becomes a Note of their own kind; a record of
  /// any other type becomes a Plain Note of its fields (ADR 0085).
  static const taken = {note, task, appointment, person};

  /// The types whose Note an update gives the record's Reminder or
  /// Routine, or none.
  static const _scheduled = {note, task, appointment};
}

abstract final class AxtKeys {
  /// On a Note taken from an AXT file: `{"id":…,"sender":…,"type":…,
  /// "version":…}`, the record's id as its sender wrote it, the sender's
  /// key as hexadecimal text, the record's type and the version taken
  /// ([AxtFrom]). Only what the user's own Devices wrote counts.
  static const from = 'axtFrom';
}

/// A file that is no AXT file this app can read: no Avro container, a
/// signature that does not hold, a header of another format.
class NotAnAxtFile implements Exception {
  const NotAnAxtFile();

  @override
  String toString() => 'NotAnAxtFile';
}

/// Where a Note taken from an AXT file came from: the record [id] as its
/// [sender] wrote it, the sender's key as hexadecimal text, the record's
/// [type] and the [version] taken.
class AxtFrom {
  final String sender;
  final String id;
  final String type;
  final int version;

  const AxtFrom({
    required this.sender,
    required this.id,
    required this.type,
    required this.version,
  });

  /// The same record at [version].
  AxtFrom _at(int version) =>
      AxtFrom(sender: sender, id: id, type: type, version: version);

  /// Keys sorted, no spaces, the same bytes from both cores.
  String encode() => jsonEncode({
    'id': id,
    'sender': sender,
    'type': type,
    'version': version,
  });

  /// What [raw] holds, or null when it is none.
  static AxtFrom? parse(String? raw) {
    if (raw == null) return null;
    try {
      if (jsonDecode(raw)
          case {
            'id': final String id,
            'sender': final String sender,
            'type': final String type,
            'version': final int version,
          }
          when _key.hasMatch(sender)) {
        return AxtFrom(sender: sender, id: id, type: type, version: version);
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  static final _key = RegExp(r'^[0-9a-f]{64}$');
}

/// A Note as a record of an AXT file makes it, before it is taken: its
/// [text] in [format], and for a `Task` with a due date or an
/// `Appointment` its Reminder or Routine, the first Occurrence Done or
/// not, and the Heads-ups of an `Appointment`; for a `Person` its
/// [person] fields; and the [relations] the record holds (ADR 0085).
class AxtNoteDraft {
  final String text;
  final String format;
  final Schedule? schedule;

  /// Whether the first Occurrence of [schedule] is Done.
  final bool done;

  /// When it was checked off, or null when not known: it is then taken
  /// as checked off when it is taken.
  final DateTime? doneAt;

  /// Minutes before each Occurrence, ascending ([HeadsUpKeys]).
  final List<int> headsUps;

  /// The fields of a `Person`; null for every other type.
  final AxtPersonDraft? person;

  /// The record's relations to other records, in its order.
  final List<AxtRelationDraft> relations;

  /// The entry of a numeric `Measurement`, which it becomes in place of
  /// the Note where it links to a Note (obf-1290); null for every other
  /// record.
  final AxtMeasureDraft? measure;

  const AxtNoteDraft({
    required this.text,
    required this.format,
    this.schedule,
    this.done = false,
    this.doneAt,
    this.headsUps = const [],
    this.person,
    this.relations = const [],
    this.measure,
  });
}

/// A numeric `Measurement` as it becomes an entry of a Tally (obf-1290,
/// ADR 0085): the [quantity] that names the Tally and its field, the
/// field's [unit] (a known unit's code, or the UCUM code as typed, empty
/// for a count), the [value] in that unit's base unit as the log keeps
/// it ([encodeTallyNumber]), when it was measured, [at], and its notes
/// on one line, [line].
class AxtMeasureDraft {
  final String quantity;
  final String unit;
  final String value;
  final DateTime at;
  final String line;

  const AxtMeasureDraft({
    required this.quantity,
    required this.unit,
    required this.value,
    required this.at,
    this.line = '',
  });
}

/// The fields a record of `Person` gives its Person (ADR 0075, 0085):
/// the name parts on one line each, trimmed, null for none; the birthday
/// of a day there is, with or without its year; and the phone numbers,
/// email addresses and postal addresses in the record's order, an item
/// without its number, address or any part left out.
class AxtPersonDraft {
  final String? prefix;
  final String? givenName;
  final String? middleName;
  final String? familyName;
  final String? suffix;
  final Birthday? birthday;
  final List<PersonPhone> phones;
  final List<PersonEmail> emails;
  final List<PersonAddress> addresses;

  const AxtPersonDraft({
    this.prefix,
    this.givenName,
    this.middleName,
    this.familyName,
    this.suffix,
    this.birthday,
    this.phones = const [],
    this.emails = const [],
    this.addresses = const [],
  });
}

/// A relation a record holds to another record (AXT `spec/fields.md`,
/// section 11), as it may become a Relation of its Note (ADR 0072,
/// 0085): its [id], the relation's UUID as 32 lower-case hexadecimal
/// digits, its [kind], the [target] record's id as written, the
/// [sender] that record names, as hexadecimal text, null for the file's
/// own, and its [note]. A relation to a thing outside AXT, one whose
/// kind is no name and one whose note is longer than
/// [RelationKeys.maxNoteBytes] are none.
class AxtRelationDraft {
  final String id;
  final String kind;
  final String target;
  final String? sender;
  final String note;

  const AxtRelationDraft({
    required this.id,
    required this.kind,
    required this.target,
    this.sender,
    this.note = '',
  });
}

/// What a record of a file is to the Notes taken from that sender before
/// (obf-1147), by the record id and the sender's key their [AxtFrom]
/// names, as the user's own Devices wrote it.
enum AxtRecordKind {
  /// A record no Note was taken from, of any type, that came in whole,
  /// to become a new Note.
  newRecord('new'),

  /// A later version of a record a Note was taken from: it rewrites the
  /// Note's text and its Reminder or Routine.
  update('update'),

  /// A later deletion of such a record: it moves the Note
  /// to the trash.
  deletion('deletion'),

  /// A record that may not change the Note taken under its id: one of
  /// another sender, one of another type than the Note was taken as, or
  /// one the library refused.
  refused('refused'),

  /// A version of the record no later than the one taken: nothing to do.
  stale('stale'),

  /// Nothing to take: a record the library refused, or a deletion of a
  /// record no Note was taken from.
  none('none');

  /// How the fixtures and the desktop core name it.
  final String code;

  const AxtRecordKind(this.code);
}

/// One record of an AXT file, as its last message the library applied
/// leaves it: its [id] as its sender wrote it, its [version], its [type]
/// when it came in whole, and [result], what the library made of that
/// message (`APPLIED`, or why not, such as `VALUE_INVALID`). A record that
/// came in whole has its [draft]; a deletion has none. [kind] says
/// what it is to the Notes taken before, [noteId] which Note it updates,
/// deletes or may not change, and [kept] whether the user changed that
/// Note since it was taken or last updated, so that nothing changes.
class AxtRecord {
  final String id;
  final int version;
  final String? type;
  final String result;
  final AxtNoteDraft? draft;
  final AxtRecordKind kind;
  final String? noteId;
  final bool kept;

  const AxtRecord({
    required this.id,
    required this.version,
    required this.type,
    required this.result,
    this.draft,
    this.kind = AxtRecordKind.none,
    this.noteId,
    this.kept = false,
  });

  /// Whether it becomes a new Note when taken: a record that came in
  /// whole, under an id no Note was taken from.
  bool get taken => kind == AxtRecordKind.newRecord;

  /// Whether taking it updates or deletes the Note it was taken as,
  /// unless the user changed that Note since ([kept]).
  bool get changes =>
      kind == AxtRecordKind.update || kind == AxtRecordKind.deletion;

  /// It under the version [at].
  AxtRecord _at(int at) => AxtRecord(
    id: id,
    version: at,
    type: type,
    result: result,
    draft: draft,
    kind: kind,
    noteId: noteId,
    kept: kept,
  );

  AxtRecord _as(AxtRecordKind kind, {String? noteId, bool kept = false}) =>
      AxtRecord(
        id: id,
        version: version,
        type: type,
        result: result,
        draft: draft,
        kind: kind,
        noteId: noteId,
        kept: kept,
      );
}

/// A Note taken from a record: its id, where it came from, and the entry
/// of the user's own Devices that says so last.
typedef _Taken = ({String noteId, AxtFrom from, Entry entry});

/// What taking writes ([AxtFiles.takeWith]): the records chosen, each as
/// it is to the Notes taken before now, and the Note taken from each
/// record of the file's sender, by the record id in lower case.
typedef _Plan = ({List<AxtRecord> records, Map<String, String> targets});

/// The Note [taken] from a record that [sender] changes: of those it
/// took the one of the highest version, the first by id where they tie;
/// null when all came from other senders.
_Taken? _ofSender(List<_Taken> taken, String sender) {
  _Taken? target;
  for (final t in taken) {
    if (t.from.sender != sender) continue;
    if (target == null || t.from.version > target.from.version) target = t;
  }
  return target;
}

/// What an AXT file holds, checked as a whole and read, nothing taken
/// yet: its [sender], the key that signed it, as hexadecimal text, with
/// its [shortFingerprint] to compare; the [appName] its manifest gives;
/// whether the key is the user's own ([fromOwnDevice]): their Profile's
/// AXT key, or one of their own Devices' keys (ADR 0084); whether it
/// [asks] before it is taken; each record once, where its last message
/// lies in the file; and the file's [bytes], which [AxtFiles.takeWith]
/// applies through the library.
class AxtFile {
  final String sender;
  final String shortFingerprint;
  final String? appName;
  final bool fromOwnDevice;
  final List<AxtRecord> records;

  /// Whether the person is asked before it is taken (ADR 0085): its
  /// sender is none the library's state here remembers, or it is a file
  /// of the user's own, which would make every Note again. A file of a
  /// remembered sender is taken whole without asking.
  final bool asks;

  /// The file as it was read; null for none, which is then taken without
  /// the library.
  final Uint8List? bytes;

  /// The Profile cards its `ProfileCard` records hold (obf-1332, ADR
  /// 0088), in the file's order, for [AxtProfileFiles.openProfiles]:
  /// such a record is in none of [records]. A file holding one always
  /// [asks] and is taken without the library, so its sender is never
  /// remembered for it.
  final List<String> profileCards;

  const AxtFile({
    required this.sender,
    required this.shortFingerprint,
    required this.appName,
    required this.fromOwnDevice,
    required this.records,
    this.asks = true,
    this.bytes,
    this.profileCards = const [],
  });

  /// The records that become new Notes when taken, in the file's order.
  List<AxtRecord> get taken => [
    for (final r in records)
      if (r.taken) r,
  ];

  /// The records that update or delete a Note taken before, in the
  /// file's order, those the user changed since among them ([AxtRecord.kept]).
  List<AxtRecord> get changes => [
    for (final r in records)
      if (r.changes) r,
  ];

  /// The others, in the file's order: of another type, a deletion of
  /// a record never taken, one the library refused, one that may not
  /// change the Note taken under its id, or one no later than it.
  List<AxtRecord> get notTaken => [
    for (final r in records)
      if (!r.taken && !r.changes) r,
  ];
}

/// The four types as the library reads them, made once.
final List<TypeDescription> _types = [
  for (final text in [
    axtNoteDescription,
    axtTaskDescription,
    axtAppointmentDescription,
    axtPersonDescription,
  ])
    TypeDescription.fromJson(jsonDecode(text)),
];

TypeDescription _type(String name) => _types.firstWhere((t) => t.name == name);

/// The fingerprint of each type's derived schema, by full name, as the
/// 8 bytes a file names it by in hexadecimal digits, which the `axt`
/// fixture pins to the Rust library's.
Map<String, String> get axtTypeFingerprints => {
  for (final t in _types) t.name: _fingerprintOf(t),
};

/// The fingerprint of [type] as [axtTypeFingerprints] writes it.
String _fingerprintOf(TypeDescription type) =>
    hex([for (var i = 0; i < 8; i++) (type.fingerprint >> (8 * i)) & 0xff]);

Map<String, Object?> _take(String type, String purpose, String de) => {
  'type': type,
  'min_version': 1,
  'max_version': null,
  'purpose': purpose,
  'purpose_translations': {'de': de},
};

/// The manifest Old Brain Fix writes into every AXT file and reads every
/// file with, without its revision (ADR 0085): it takes Appointments,
/// Tasks, Notes and Persons, each with its sentence, and any other type;
/// it sends Notes and Tasks.
final Map<String, Object?> axtManifest = {
  'app_name': 'Old Brain Fix',
  'app_url': null,
  'formats': [1],
  'takes': [
    _take(
      AxtTypes.appointment,
      'An Appointment becomes a Note with a Reminder at its start.',
      'Ein Termin wird zu einer Notiz mit einer Erinnerung zu seinem Beginn.',
    ),
    _take(
      AxtTypes.task,
      'A Task becomes a Note with a Reminder or Routine.',
      'Eine Aufgabe wird zu einer Notiz mit einer Erinnerung oder Routine.',
    ),
    _take(
      AxtTypes.note,
      'A Note becomes a Note.',
      'Eine Notiz wird zu einer Notiz.',
    ),
    _take(
      AxtTypes.person,
      'A Person becomes a Person with its names, birthday, phone numbers, '
          'email and postal addresses.',
      'Eine Person wird zu einer Person mit ihren Namen, Geburtstag, '
          'Telefonnummern, E-Mail-Adressen und Anschriften.',
    ),
  ],
  'any_type': {
    'purpose':
        'Any other type becomes a Note that shows its fields by their '
        'names, filed into Unsorted.',
    'purpose_translations': {
      'de':
          'Jeder andere Typ wird zu einer Notiz, die seine Felder mit ihren '
          'Namen zeigt, abgelegt in Unsortiert.',
    },
  },
  'sends': [
    for (final type in [AxtTypes.note, AxtTypes.task])
      {'type': type, 'min_version': 1, 'max_version': 1, 'proposals': false},
  ],
  'encryption_key': null,
  'relay': null,
};

/// The AXT id of the Note [noteId] as a record of [type]: as a `Note`,
/// its 32 hexadecimal digits as a UUID of version 4, the bits of the
/// version and the variant set, so the same Note is always the same
/// record; an id of another form, and the Note as a record of another
/// type, through SHA-256 first. A record keeps its type for its whole
/// life (AXT `spec/records.md`, section 4), so a Note that gains a
/// Reminder goes as a `Task` of an id of its own.
String axtRecordId(String noteId, String type) {
  final digits = noteId.startsWith('note:') ? noteId.substring(5) : '';
  final seed = type == AxtTypes.note
      ? 'oldbrainfix:axt:$noteId'
      : 'oldbrainfix:axt:$type:$noteId';
  final bytes = type == AxtTypes.note && _hex32.hasMatch(digits)
      ? fromHex(digits)
      : Uint8List.fromList(
          sha256.convert(utf8.encode(seed)).bytes.sublist(0, 16),
        );
  bytes[6] = 0x40 | (bytes[6] & 0x0f);
  bytes[8] = 0x80 | (bytes[8] & 0x3f);
  final h = hex(bytes);
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

final _hex32 = RegExp(r'^[0-9a-f]{32}$');

/// The results of the messages the library hands on ([AxtNode.apply]).
final _changing = {
  Outcome.applied.code,
  Outcome.merged.code,
  Outcome.withdrawn.code,
};

/// The key-value store the library keeps its state in while it reads a
/// file: in memory only, as nothing of it outlives the file (ADR 0056).
final class _MemoryStore implements AxtStore {
  final _values = <String, Uint8List>{};

  @override
  Future<Uint8List?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, Uint8List value) async {
    _values[key] = Uint8List.fromList(value);
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }

  @override
  Future<List<String>> list(String prefix) async => [
    for (final key in _values.keys)
      if (key.startsWith(prefix)) key,
  ];

  @override
  Future<T> transaction<T>(Future<T> Function() body) async {
    final before = Map.of(_values);
    try {
      return await body();
    } catch (_) {
      _values
        ..clear()
        ..addAll(before);
      rethrow;
    }
  }

  /// The descriptions the library kept of the types of the file it
  /// applied, under `description/…` (ADR 0085), in their JSON form by
  /// their full names; of two of one name, the one whose fingerprint
  /// sorts first ([axtTypeFingerprints]).
  Map<String, Map<String, Object?>> descriptions() {
    final found = <(String, String, Map<String, Object?>)>[];
    for (final MapEntry(:key, :value) in _values.entries) {
      if (!key.startsWith('description/')) continue;
      try {
        final json = jsonDecode(utf8.decode(value));
        if (json is! Map<String, Object?>) continue;
        final type = TypeDescription.fromJson(json);
        found.add((_fingerprintOf(type), type.name, json));
      } on FormatException {
        continue;
      } on AxtException {
        continue;
      }
    }
    found.sort((a, b) => a.$1.compareTo(b.$1));
    final byName = <String, Map<String, Object?>>{};
    for (final (_, name, json) in found) {
      byName.putIfAbsent(name, () => json);
    }
    return byName;
  }
}

/// AXT files of the Notes of one store (ADR 0056).
class AxtFiles {
  final Store store;

  AxtFiles(this.store);

  /// The AXT file of the Notes [noteIds], in their order, signed with
  /// the Profile's AXT key, made here when none counts (ADR 0084), or,
  /// without an own Profile, with this Device's key: each as an AXT
  /// `Note`, or as a `Task` when it has a Reminder or Routine
  /// ([axtRecordOf]). An id that is no Note, or one in the trash or
  /// merged into another, is left out. A second file of the same Note is
  /// an update of the same record: its id is [axtRecordId], its version
  /// the one it had while it is the same, otherwise a stamp of the
  /// store's now above every version this Device gave before, kept in
  /// the library's state ([AxtState]). A Login goes with its username
  /// and addresses as lines of its text, its password and one-time code
  /// only with [secrets] (obf-1200).
  Future<Uint8List> write(
    Iterable<String> noteIds, {
    bool secrets = false,
  }) async {
    final records = _outgoing(noteIds, secrets);
    final state = AxtState.load(store);
    final node = await _sending(state);
    final file = await node.writeFile(records);
    state.commit(store);
    return file;
  }

  /// The records of the Notes [noteIds] in the lists, as [write] sends
  /// them, in their order.
  List<OutgoingRecord> _outgoing(Iterable<String> noteIds, bool secrets) {
    final notes = Notes(store);
    final byNote = _routinesByNote();
    final records = <OutgoingRecord>[];
    for (final id in noteIds) {
      final note = notes.byId(id);
      if (note == null || note.isTrashed || note.isMerged) continue;
      final routines = byNote[id] ?? const <Routine>[];
      final changed = _latestChange(note, routines);
      final (type, value) = _record(
        note,
        routines,
        changed,
        Logins(store).exportText(id, secrets: secrets),
      );
      records.add(OutgoingRecord(axtRecordId(id, type), _type(type), value));
    }
    return records;
  }

  /// The library on [state] with the key this Device sends with ([write]):
  /// the Profile's AXT key, made here when none counts, or this Device's
  /// key without an own Profile; its clock the store's now.
  Future<AxtNode> _sending(AxtState state) {
    final seed = store.makeAxtKey() ?? store.signingKey.seed;
    final at = store.clock();
    return AxtNode.open(
      store: state,
      signingSeed: seed,
      manifest: axtManifest,
      readers: _types,
      clock: () => at,
    );
  }

  /// The AXT type and value the Note [noteId] goes as ([write]), a
  /// Login's password and one-time code only with [secrets]; null when it
  /// is no Note in the lists.
  (String, Map<String, Object?>)? axtRecordOf(
    String noteId, {
    bool secrets = false,
  }) {
    final note = Notes(store).byId(noteId);
    if (note == null || note.isTrashed || note.isMerged) return null;
    final routines = _routinesByNote()[noteId] ?? const <Routine>[];
    return _record(
      note,
      routines,
      _latestChange(note, routines),
      Logins(store).exportText(noteId, secrets: secrets),
    );
  }

  /// The Routines and Reminders of each Note, those of the Notes merged
  /// into it included, read once.
  Map<String, List<Routine>> _routinesByNote() {
    final routines = Routines(store);
    final byNote = <String, List<Routine>>{};
    for (final routine in routines.all()) {
      final note = routines.note(routine);
      if (note == null) continue;
      (byNote[note.id] ??= []).add(routine);
    }
    return byNote;
  }

  /// The date of the latest entry of [note] and of its [routines].
  DateTime _latestChange(Note note, List<Routine> routines) {
    var latest = note.captured;
    for (final id in [note.id, for (final r in routines) r.id]) {
      for (final Entry e in store.loggedHistory(id)) {
        if (e.date.isAfter(latest)) latest = e.date;
      }
    }
    return latest.toUtc();
  }

  /// The record [note] with its [routines], changed last at [changed],
  /// goes as; a Login with [login], its export text (obf-1200), as its
  /// text, its title and Tags still those of its own text.
  (String, Map<String, Object?>) _record(
    Note note,
    List<Routine> routines,
    DateTime changed,
    String? login,
  ) {
    final own = note.shownText;
    final shown = login ?? own;
    final visible = TextFormats.visible(note.textFormat, shown);
    final title = _firstLine(note.visibleText);
    final routine = _chosen(routines);
    if (routine == null) {
      final value = ax.Note(
        title: title,
        text: shown,
        format: note.textFormat == TextFormats.markdown
            ? ax.NoteFormat.markdown
            : ax.NoteFormat.plain,
        created: _instant(note.captured),
        updated: _instant(changed),
        tags: _tagsOf(own),
        relations: const [],
        extensions: const [],
      );
      return (AxtTypes.note, _map(ax.Note.avroType.toAvro(value)));
    }
    final schedule = routine.schedule;
    final first = schedule.next(schedule.start, 1).firstOrNull;
    final doneAt = first == null ? null : routine.doneAt(first);
    final value = ax.Task(
      title: title,
      // A Login without a name keeps its first line.
      notes: _firstLine(visible) == title ? _rest(visible) : visible.trim(),
      due: first == null ? null : _floating(first),
      dueAllDay: first != null && first.time == null,
      repeat: first == null ? null : _repeat(schedule, first),
      done: doneAt != null,
      doneAt: doneAt == null ? null : _instant(doneAt),
      priority: ax.TaskPriority.none,
      relations: const [],
      extensions: const [],
    );
    return (AxtTypes.task, _map(ax.Task.avroType.toAvro(value)));
  }

  /// Reads the AXT file [bytes]: checks it as a whole, signatures and
  /// all, and reads each of its records, applying nothing. A record of a
  /// type none of [AxtTypes.taken] reads by the description its sender
  /// wrote into the file (ADR 0085). Times in a zone are put on this
  /// Device's wall clock by [wallClock]. Whether it [AxtFile.asks] is
  /// read from the library's state here, which stays as it is. Throws
  /// [NotAnAxtFile] for a file the library rejects as a whole.
  Future<AxtFile> read(Uint8List bytes, {required WallClock wallClock}) async {
    final random = Random.secure();
    final memory = _MemoryStore();
    final node = await AxtNode.open(
      store: memory,
      // A key of its own: nothing is signed with it, and no file can
      // pass for one of this reader's own.
      signingSeed: Uint8List.fromList([
        for (var i = 0; i < 32; i++) random.nextInt(256),
      ]),
      manifest: axtManifest,
      readers: _types,
      clock: store.clock,
    );
    final FilePreview preview;
    try {
      preview = await node.inspect(bytes);
    } on AxtException {
      throw const NotAnAxtFile();
    }
    final changes = <RecordChange>[];
    final result = await node.apply(
      preview,
      acceptSender: true,
      onRecord: (change) async => changes.add(change),
      currentValue: (_, _) async => null,
    );
    final descriptions = memory.descriptions();
    // Each record once, as the file leaves it: a later message of the
    // same id that the library applied replaces what came before, and
    // moves to where it lies.
    final read = <String, AxtRecord>{};
    final subjects = <String, String>{};
    final names = <String, String>{};
    final cards = <String>[];
    final cardIds = <String>{};
    var next = 0;
    for (final r in result.records) {
      final changed = _changing.contains(r.result);
      final change = changed && next < changes.length ? changes[next++] : null;
      // A Profile card is never a Note (obf-1332): its card goes to the
      // card reader, and every later message of its id is passed over.
      if (cardIds.contains(r.id)) continue;
      if (change != null &&
          change.id == r.id &&
          change.type == AxtTypes.profileCard) {
        cardIds.add(r.id);
        read.remove(r.id);
        subjects.remove(r.id);
        names.remove(r.id);
        if (_profileCardOf(change.value) case final card?) cards.add(card);
        continue;
      }
      if (!changed && read.containsKey(r.id)) continue;
      final value = change?.id == r.id ? change?.value : null;
      final type = value == null ? null : change?.type;
      read.remove(r.id);
      subjects.remove(r.id);
      names.remove(r.id);
      if (value?['subject'] case final String s
          when type == AxtTypes.measurement) {
        if (_line(s) case final subject?) subjects[r.id] = subject;
      }
      if (value?['name'] case final String n when type == AxtTypes.pet) {
        if (_line(n) case final name?) names[r.id] = name;
      }
      read[r.id] = AxtRecord(
        id: r.id,
        version: r.version,
        type: type,
        result: r.result,
        draft: type == null || value == null
            ? null
            : _draft(type, value, wallClock, descriptions[type]),
      );
    }
    final own = _ownSender(fromHex(preview.sender));
    return AxtFile(
      sender: preview.sender,
      shortFingerprint: preview.shortFingerprint,
      appName: preview.appName,
      fromOwnDevice: own,
      records: _classified(
        preview.sender,
        _subjectsLinked(read.values.toList(), subjects, names),
      ),
      asks: own || cards.isNotEmpty || await _firstContact(bytes),
      bytes: Uint8List.fromList(bytes),
      profileCards: cards,
    );
  }

  /// The library on [state] with the key this Device receives with: the
  /// AXT key that counts here, or this Device's key while there is none.
  /// Nothing is made for it, so reading a file writes nothing.
  Future<AxtNode> _receiving(AxtState state) => AxtNode.open(
    store: state,
    signingSeed: store.axtKey ?? store.signingKey.seed,
    manifest: axtManifest,
    readers: _types,
    clock: store.clock,
  );

  /// Whether the library's state here knows no sender of the file
  /// [bytes] (ADR 0085): read only, nothing of it is written.
  Future<bool> _firstContact(Uint8List bytes) async {
    final node = await _receiving(AxtState.load(store));
    try {
      return (await node.inspect(bytes)).firstContact;
    } on AxtException {
      return true;
    }
  }

  /// Whether [key] signs the user's own files: the AXT key that counts
  /// here, or, for a file written before it (ADR 0084), one of the own
  /// Devices' keys.
  bool _ownSender(Uint8List key) {
    final axt = store.axtPublicKey;
    if (axt != null && hex(axt) == hex(key)) return true;
    return store.writtenByOwn(deviceIdFromKey(key));
  }

  /// [records] of a file of [sender], each with what it is to the Notes
  /// taken before ([AxtRecordKind]): the Note taken under its id from the
  /// same sender, by the [AxtFrom] the user's own Devices wrote last,
  /// the one of the highest version where two were, the first by id
  /// where they tie. A record from another sender under an id taken
  /// may change nothing.
  List<AxtRecord> _classified(String sender, List<AxtRecord> records) {
    final own = <String, bool>{};
    bool isOwn(String device) =>
        own.putIfAbsent(device, () => store.writtenByOwn(device));
    final taken = _takenByRecord(isOwn);
    return [
      for (final r in records) _classify(r, sender, taken[r.id] ?? [], isOwn),
    ];
  }

  /// Every Note taken from an AXT file, by the record id it came from,
  /// in the order of the Notes' ids.
  Map<String, List<_Taken>> _takenByRecord(bool Function(String) isOwn) {
    final ids = {
      for (final (entity, _, device) in store.writersOf([AxtKeys.from]))
        if (isOwn(device)) entity,
    }.toList()..sort();
    final histories = store.loggedHistoriesOf(ids);
    final byRecord = <String, List<_Taken>>{};
    for (final id in ids) {
      Entry? held;
      for (final e in histories[id] ?? const <Entry>[]) {
        if (e.field != AxtKeys.from || !isOwn(e.device)) continue;
        if (held == null || Store.latestWins(e, held) > 0) held = e;
      }
      if (held == null) continue;
      if (AxtFrom.parse(held.value) case final from?) {
        (byRecord[from.id] ??= []).add((noteId: id, from: from, entry: held));
      }
    }
    return byRecord;
  }

  AxtRecord _classify(
    AxtRecord r,
    String sender,
    List<_Taken> taken,
    bool Function(String) isOwn, {
    bool live = false,
  }) {
    if (taken.isEmpty) {
      // A Measurement taken as an entry of a Tally before is that entry
      // (obf-1290): it stays as it was taken, in the Tally it is in.
      if (r.draft?.measure != null) {
        if (_entryOf(r.id) case final entry?
            when store.current(entry, TallyKeys.type) != null) {
          return r._as(
            AxtRecordKind.stale,
            noteId: store.current(entry, TallyKeys.note),
          );
        }
      }
      return r._as(
        r.draft == null ? AxtRecordKind.none : AxtRecordKind.newRecord,
      );
    }
    final target = _ofSender(taken, sender);
    if (target == null) {
      return r._as(AxtRecordKind.refused, noteId: taken.first.noteId);
    }
    final noteId = target.noteId;
    final deletion =
        r.type == null &&
        (r.result == Outcome.applied.code ||
            r.result == Outcome.withdrawn.code);
    final data = r.draft != null && r.type == target.from.type;
    if (!deletion && !data) return r._as(AxtRecordKind.refused, noteId: noteId);
    // A record of a live connection has no version: the library judged
    // it already, and the Note keeps the version it was taken or last
    // updated with, so an older file stays older.
    if (!live && r.version <= target.from.version) {
      return r._as(AxtRecordKind.stale, noteId: noteId);
    }
    return (live ? r._at(target.from.version) : r)._as(
      deletion ? AxtRecordKind.deletion : AxtRecordKind.update,
      noteId: noteId,
      kept: _changedSince(target, isOwn),
    );
  }

  /// Whether the user changed the Note [taken] since it was taken or
  /// last updated: an entry of one of their own Devices after the
  /// [AxtFrom] that says so, on the Note, on a Routine, Reminder or
  /// Section that ever was the Note's, on their Heads-ups, or on a Note
  /// ever merged into it. What another person's Device wrote is no
  /// change of the user's.
  bool _changedSince(_Taken taken, bool Function(String) isOwn) {
    final noteId = taken.noteId;
    final linked = {
      ...store.everWith(RoutineKeys.note, noteId),
      ...store.everWith(NoteKeys.merged, noteId),
    };
    final entities = {
      noteId,
      ...linked,
      for (final id in linked) HeadsUpKeys.of(id),
    };
    for (final MapEntry(key: entity, value: entries)
        in store.loggedHistoriesOf(entities).entries) {
      for (final e in entries) {
        if (entity == noteId && e.field == AxtKeys.from) continue;
        if (!isOwn(e.device)) continue;
        if (Store.latestWins(e, taken.entry) > 0) return true;
      }
    }
    return false;
  }

  /// Takes the records of [file] whose ids are among [ids], as
  /// [takeWith] takes them without the library: whatever the sender,
  /// the library's state here stays as it is, and the next file of the
  /// sender asks again.
  List<String> take(AxtFile file, Iterable<String> ids, {String? place}) {
    final plan = _plan(file.sender, file.records, ids.toSet(), place);
    return store.batch(() => _write(file.sender, plan, place));
  }

  /// Takes the records of [file] whose ids are among [ids], in the file's
  /// order, all in one batch, each as it is to the Notes taken before
  /// now, whatever [file] said when it was read ([AxtRecordKind]):
  ///
  /// - a new one becomes a new Note of this Device's, captured now: a
  ///   `Note`, `Task` or `Appointment` filed into the Area or Topic
  ///   [place] or left in Unsorted with null, with its Reminder or
  ///   Routine written, not spawned, its first Occurrence Done when the
  ///   record says so, and its Heads-ups; a `Person` filed so, made a
  ///   Person with its fields, its birthday with its Routine as the
  ///   Person page sets it (ADR 0076); a record of any other type a Plain
  ///   Note of its fields in Unsorted, whatever [place] is (ADR 0085);
  /// - an update rewrites the text of the Note taken from it, and its
  ///   Reminder or Routine to the record's, or a Person's fields to the
  ///   record's, bringing it back from the trash a deletion put it in;
  /// - a deletion moves that Note to the trash with its Reminders and
  ///   Routines;
  /// - one whose Note the user changed since ([AxtRecord.kept]), one
  ///   refused and one stale change nothing.
  ///
  /// The record's relations to records of the same sender that Notes
  /// were taken from become Relations of its Note, new or updated
  /// (ADR 0072), it a part of theirs (obf-1289), written after every
  /// Note; where each came from ([AxtFrom]), with the record's version,
  /// is written last.
  ///
  /// The file is applied through the library on its state here
  /// ([AxtState]), in the same transaction as the Notes, with [remember]
  /// or when the library remembers its sender already: the sender is
  /// then remembered, and of the records chosen only those the library
  /// hands on as applied, merged or withdrawn are taken, so a record no
  /// later than the one it holds is taken neither. Without [remember],
  /// a file of a sender not remembered is taken as [take] takes it. A
  /// file of the user's own, and one holding a Profile card
  /// ([AxtFile.profileCards]), never goes through the library.
  ///
  /// Returns the new Notes' ids, then the ids of the Tally entries
  /// written (obf-1290), one for each record taken. Throws an
  /// [ArgumentError] for a place that is no Area or Topic and a
  /// [StateError] where this Device may not write there, may not make
  /// Reminders and Routines there, or may not change a Note to update or
  /// delete, before anything is written, the library's state included;
  /// [NotAnAxtFile] for bytes the library no longer takes as a whole.
  Future<List<String>> takeWith(
    AxtFile file,
    Iterable<String> ids, {
    String? place,
    bool remember = false,
  }) async {
    final chosen = ids.toSet();
    final bytes = file.bytes;
    if (bytes == null || file.fromOwnDevice || file.profileCards.isNotEmpty) {
      return take(file, chosen, place: place);
    }
    final state = AxtState.load(store);
    final node = await _receiving(state);
    final FilePreview preview;
    try {
      preview = await node.inspect(bytes);
    } on AxtException {
      throw const NotAnAxtFile();
    }
    if (preview.firstContact && !remember) {
      return take(file, chosen, place: place);
    }
    final handed = <String>{};
    await node.apply(
      preview,
      acceptSender: true,
      onRecord: (change) async => handed.add(change.id),
      currentValue: (_, _) async => null,
    );
    final plan = _plan(
      file.sender,
      file.records,
      chosen.intersection(handed),
      place,
    );
    var made = const <String>[];
    state.commit(store, also: () => made = _write(file.sender, plan, place));
    return made;
  }

  /// The records of [records] of [sender] whose ids are among [chosen],
  /// each as it is to the Notes taken before now, and the Note taken
  /// from each record of [sender], by its id in lower case: checked
  /// before anything is written ([takeWith]). [live] for the records of
  /// a live connection ([AxtNearbyTake]), which have no version of their
  /// own.
  _Plan _plan(
    String sender,
    List<AxtRecord> records,
    Set<String> chosen,
    String? place, {
    bool live = false,
  }) {
    final own = <String, bool>{};
    bool isOwn(String device) =>
        own.putIfAbsent(device, () => store.writtenByOwn(device));
    final taken = _takenByRecord(isOwn);
    final classified = [
      for (final r in records)
        if (chosen.contains(r.id))
          _classify(r, sender, taken[r.id] ?? const [], isOwn, live: live),
    ];
    if (place != null && !Places(store).isPlace(place)) {
      throw ArgumentError.value(place, 'place', 'not an Area or Topic');
    }
    if (place != null && !store.mayWriteIn(place)) {
      throw StateError('no role in the Shared Area of $place');
    }
    final area = place == null ? null : store.areaOf(place);
    if (classified.any((r) => r.taken && r.draft?.schedule != null) &&
        !store.mayManage(area)) {
      throw StateError('not a Manager of the Area of $place');
    }
    for (final r in classified) {
      if (!r.changes || r.kept) continue;
      final noteId = r.noteId;
      if (noteId == null) continue;
      if (!store.mayChange(noteId)) {
        throw StateError('$noteId may not be changed here');
      }
      final schedules =
          (r.kind == AxtRecordKind.update && r.draft?.schedule != null) ||
          _routinesOf(noteId).isNotEmpty;
      if (schedules && !store.mayManage(store.areaOf(noteId))) {
        throw StateError('not a Manager of the Area of $noteId');
      }
    }
    return (
      records: classified,
      targets: {
        for (final MapEntry(:key, :value) in taken.entries)
          if (_ofSender(value, sender) case final t?)
            key.toLowerCase(): t.noteId,
      },
    );
  }

  /// Writes [plan] of a file of [sender], new Notes in [place]: the
  /// Notes first, then their Relations, then the entries of the
  /// Measurements that link to a Note (obf-1290), then where each Note
  /// came from, so all a record brought lies before what says so and is
  /// no change of the user's. Returns the new Notes' ids, then the ids
  /// of the Tally entries written, one for each record taken; a Tally
  /// made for them is none of them.
  List<String> _write(String sender, _Plan plan, String? place) => store.batch(
    () {
      final made = <String>[];
      final targets = {...plan.targets};
      final holders = <(String, AxtNoteDraft)>[];
      final froms = <(String, AxtFrom)>[];
      // The records that become Notes, which a Measurement may link to.
      final notes = {
        ...targets.keys,
        for (final r in plan.records)
          if (r.kind == AxtRecordKind.newRecord &&
              r.type != null &&
              r.draft != null &&
              r.draft?.measure == null)
            r.id.toLowerCase(),
      };
      final measured = <(String, AxtMeasureDraft, String)>[];
      for (final record in plan.records) {
        final draft = record.draft;
        final type = record.type;
        final noteId = record.noteId;
        switch (record.kind) {
          case AxtRecordKind.newRecord when draft != null && type != null:
            if (draft.measure case final measure?) {
              final subject = _subjectOf(record.id, draft, sender, notes);
              // A Note taken before that this Device may not write in
              // takes no entry (obf-1290): the record stays a Note.
              final held = subject == null ? null : plan.targets[subject];
              if (subject != null && (held == null || store.mayWriteIn(held))) {
                measured.add((record.id, measure, subject));
                continue;
              }
            }
            final id = _make(type, draft, place);
            made.add(id);
            targets[record.id.toLowerCase()] = id;
            holders.add((id, draft));
            froms.add((
              id,
              AxtFrom(
                sender: sender,
                id: record.id,
                type: type,
                version: record.version,
              ),
            ));
          case AxtRecordKind.update
              when !record.kept && draft != null && noteId != null:
            if (_update(noteId, draft) case final from?) {
              holders.add((noteId, draft));
              froms.add((noteId, from._at(record.version)));
            }
          case AxtRecordKind.deletion when !record.kept && noteId != null:
            if (_delete(noteId) case final from?) {
              froms.add((noteId, from._at(record.version)));
            }
          default:
            break;
        }
      }
      for (final (holder, draft) in holders) {
        _relate(holder, draft.relations, sender, targets);
      }
      final tallies = <(String, String), String>{};
      for (final (id, measure, subject) in measured) {
        if (targets[subject] case final note?) {
          _enter(id, measure, note, tallies, made);
        }
      }
      for (final (noteId, from) in froms) {
        store.append(noteId, AxtKeys.from, from.encode());
      }
      return made;
    },
  );

  /// The record id, in lower case, of the Note the `Measurement` [id]
  /// is an entry for (obf-1290): the target of its first relation to a
  /// record of [sender] among [notes], the records that are or become
  /// Notes, other than itself; null where it links to none, or where its
  /// id makes no entry id, so that it becomes a Note.
  String? _subjectOf(
    String id,
    AxtNoteDraft draft,
    String sender,
    Set<String> notes,
  ) {
    if (_entryOf(id) == null) return null;
    for (final r in draft.relations) {
      if (r.sender != null && r.sender != sender) continue;
      final target = r.target.toLowerCase();
      if (target != id.toLowerCase() && notes.contains(target)) return target;
    }
    return null;
  }

  /// Writes the `Measurement` [id] as [measure] an entry of the Tally of
  /// its unit that is a part of the Note [subject] (obf-1290): the one
  /// [tallies] holds by the Note and the unit, made in this take, else
  /// the first part of [subject] that is a Tally with a field of that
  /// unit this Device may write in, else a new Tally named by the
  /// quantity, a part of [subject], filed where [subject] is, in
  /// Unsorted with it. The entry counts for the field of the quantity
  /// and the unit, one added where the Tally has none, a Tally in
  /// Unsorted staying there; its id is added to [made]. Its id is the
  /// record's ([_entryOf]), so one written already is left as it is.
  void _enter(
    String id,
    AxtMeasureDraft measure,
    String subject,
    Map<(String, String), String> tallies,
    List<String> made,
  ) {
    final entry = _entryOf(id);
    if (entry == null || store.current(entry, TallyKeys.type) != null) return;
    final all = Tallies(store);
    final key = (subject, measure.unit);
    var tally = tallies[key] ?? _tallyOf(subject, measure.unit);
    if (tally == null) {
      final whole = Notes(store).byId(subject)?.place;
      final note = Notes(store).capture(measure.quantity, place: whole).id;
      store.append(
        note,
        RelationKeys.of(Store.newId()),
        Relation.value(RelationKinds.partOf, subject, ''),
      );
      tally = note;
    }
    tallies[key] = tally;
    var field = all
        .byNote(tally)
        ?.fields
        .where(
          (f) =>
              f.noteId == tally &&
              !f.check &&
              f.unit == measure.unit &&
              f.name == measure.quantity,
        )
        .firstOrNull
        ?.id;
    if (field == null) {
      final unsorted = Notes(store).byId(tally)?.isUnsorted ?? false;
      field = all.addField(tally, name: measure.quantity, unit: measure.unit);
      // A field takes a Tally out of Unsorted; this one stays with the
      // Note it is a part of.
      if (unsorted) store.append(tally, NoteKeys.spawned, null);
    }
    store
      ..append(entry, TallyKeys.type, TallyKeys.typeEntry)
      ..append(entry, TallyKeys.note, tally)
      ..append(entry, TallyKeys.at, measure.at.toUtc().toIso8601String())
      ..append(entry, TallyKeys.value(field), measure.value);
    if (measure.line.isNotEmpty) {
      store.append(entry, TallyKeys.line, measure.line);
    }
    made.add(entry);
  }

  /// The first part of the Note [subject] (ADR 0073) that is a Tally
  /// with a number field of [unit] on its own Note and this Device may
  /// write in; null for none.
  String? _tallyOf(String subject, String unit) {
    final all = Tallies(store);
    for (final part in Relations(store).partsOf(subject)) {
      final id = part.other.id;
      final fits =
          all
              .byNote(id)
              ?.fields
              .any((f) => f.noteId == id && !f.check && f.unit == unit) ??
          false;
      if (fits && store.mayWriteIn(id)) return id;
    }
    return null;
  }

  /// The id of the Tally entry the `Measurement` [recordId] becomes
  /// (obf-1290): its UUID as 32 lower-case hexadecimal digits, so it is
  /// one however often it is taken; null for an id that is none.
  static String? _entryOf(String recordId) {
    final hex = recordId.replaceAll('-', '').toLowerCase();
    return _hex32.hasMatch(hex) ? '${TallyKeys.entryPrefix}$hex' : null;
  }

  /// A new Note of a record of [type] as [draft] makes it, in [place];
  /// one of a type none of [AxtTypes.taken] in Unsorted.
  String _make(String type, AxtNoteDraft draft, String? place) {
    final id = Notes(store)
        .capture(
          draft.text,
          format: draft.format,
          place: AxtTypes.taken.contains(type) ? place : null,
        )
        .id;
    if (draft.schedule case final schedule?) {
      _writeRoutine(id, schedule, draft);
    }
    if (draft.person case final person?) {
      PersonNotes(store).make(id);
      _setPerson(id, person);
    }
    return id;
  }

  /// Sets the fields of the Person [noteId] to [person], as the Person
  /// page sets them: a field [person] leaves empty taken off.
  void _setPerson(String noteId, AxtPersonDraft person) {
    final persons = PersonNotes(store);
    for (final (field, value) in [
      (PersonKeys.prefix, person.prefix),
      (PersonKeys.givenName, person.givenName),
      (PersonKeys.middleName, person.middleName),
      (PersonKeys.familyName, person.familyName),
      (PersonKeys.suffix, person.suffix),
    ]) {
      persons.setText(noteId, field, value);
    }
    persons
      ..setPhones(noteId, person.phones)
      ..setEmails(noteId, person.emails)
      ..setAddresses(noteId, person.addresses)
      ..setBirthday(noteId, person.birthday);
  }

  /// Gives the Note [holder] the [relations] of its record of [sender]
  /// it does not hold yet (ADR 0085): each to the Note taken from a
  /// record of the same sender ([targets], by the record id in lower
  /// case), under the relation's own id, as [RelationKinds.partOf]
  /// whatever its kind, so the Note shows below the one it links to
  /// (obf-1289, ADR 0073); of its own kind where that Note is a part of
  /// [holder] already, so two never hold each other. One to a record of
  /// another sender, to a record no Note was taken from or to its own
  /// Note is left out, as is one under an id it holds, one of a kind and
  /// target it holds already, and one past the
  /// [RelationKeys.maxPerNote]th.
  void _relate(
    String holder,
    List<AxtRelationDraft> relations,
    String sender,
    Map<String, String> targets,
  ) {
    if (relations.isEmpty) return;
    final held = Relations(store).heldBy(holder);
    final ids = {for (final r in held) r.id};
    final pairs = {for (final r in held) (r.kind, r.target)};
    var count = held.length;
    for (final r in relations) {
      if (r.sender != null && r.sender != sender) continue;
      final target = targets[r.target.toLowerCase()];
      if (target == null || target == holder) continue;
      final kind = _isPartOf(target, holder) ? r.kind : RelationKinds.partOf;
      if (ids.contains(r.id) || pairs.contains((kind, target))) continue;
      if (count >= RelationKeys.maxPerNote) return;
      store.append(
        holder,
        RelationKeys.of(r.id),
        Relation.value(kind, target, r.note),
      );
      ids.add(r.id);
      pairs.add((kind, target));
      count++;
    }
  }

  /// Whether the Note [part] holds [RelationKinds.partOf] to the Note
  /// [whole].
  bool _isPartOf(String part, String whole) =>
      Relations(store)
          .heldBy(part)
          .any((r) => r.kind == RelationKinds.partOf && r.target == whole);

  /// The Reminders and Routines of the Note [noteId] not in the trash,
  /// by id, found by what ever named the Note rather than by reading
  /// every Routine.
  List<Routine> _routinesOf(String noteId) {
    final routines = Routines(store);
    return [
      for (final id
          in store.everWith(RoutineKeys.note, noteId).toList()..sort())
        if (routines.byId(id) case final r?
            when r.noteId == noteId && !r.isTrashed)
          r,
    ];
  }

  /// Rewrites the Note [noteId] to [draft], bringing it back from the
  /// trash: its text when it differs; of a `Note`, `Task` or
  /// `Appointment` its first Reminder or Routine to the record's
  /// schedule, Heads-ups and first Occurrence Done or not, one written
  /// where it had none, every other one in the trash; of a `Person` its
  /// fields. Returns where it came from; null, and nothing written, for
  /// a Note that is none or came from no file.
  AxtFrom? _update(String noteId, AxtNoteDraft draft) {
    final notes = Notes(store);
    final routines = Routines(store);
    final note = notes.byId(noteId);
    final from = this.from(noteId);
    if (note == null || from == null) return null;
    if (note.isTrashed) routines.restoreNote(noteId);
    final text = draft.text.trim();
    final format = switch (note.textFormat) {
      TextFormats.markdown || TextFormats.code => note.textFormat,
      _ => draft.format,
    };
    if (text.isNotEmpty &&
        (note.shownText.trim() != text || note.textFormat != format)) {
      notes.edit(noteId, text, format: draft.format);
    }
    if (draft.person case final person?) {
      if (PersonNotes(store).mayChange(noteId)) _setPerson(noteId, person);
      return from;
    }
    if (!AxtTypes._scheduled.contains(from.type)) return from;
    final live = _routinesOf(noteId);
    final schedule = draft.schedule;
    if (schedule == null) {
      for (final r in live) {
        routines.trash(r.id);
      }
    } else if (live.isEmpty) {
      _writeRoutine(noteId, schedule, draft);
    } else {
      final routine = live.first;
      routines
        ..reschedule(routine.id, schedule)
        ..setHeadsUps(routine.id, draft.headsUps);
      final first = schedule.next(schedule.start, 1).firstOrNull;
      if (first != null) {
        final doneAt = routine.doneAt(first);
        if (draft.done && doneAt == null) {
          store.append(
            routine.id,
            RoutineKeys.done(first),
            (draft.doneAt ?? store.clock()).toUtc().toIso8601String(),
          );
        } else if (!draft.done && doneAt != null) {
          store.append(routine.id, RoutineKeys.done(first), null);
        }
      }
      for (final other in live.skip(1)) {
        routines.trash(other.id);
      }
    }
    return from;
  }

  /// Moves the Note [noteId] to the trash with its Reminders and
  /// Routines, as [Routines.trashNote] does, for the record's deletion;
  /// one in the trash already stays there. Returns where it came from;
  /// null, and nothing written, for a Note that is none or came from no
  /// file.
  AxtFrom? _delete(String noteId) {
    final notes = Notes(store);
    final note = notes.byId(noteId);
    final from = this.from(noteId);
    if (note == null || from == null) return null;
    if (!note.isTrashed) {
      final live = _routinesOf(noteId);
      notes.trash(noteId);
      // The same moment as the Note's, so both are purged together.
      final at =
          store.current(noteId, NoteKeys.trashed) ??
          store.clock().toUtc().toIso8601String();
      for (final r in live) {
        store
          ..append(r.id, RoutineKeys.trashed, at)
          ..append(r.id, RoutineKeys.trashedWith, noteId);
      }
    }
    return from;
  }

  /// A Reminder or Routine of the Note [noteId] on [schedule], written,
  /// not spawned, as a Sent Item's is.
  void _writeRoutine(String noteId, Schedule schedule, AxtNoteDraft draft) {
    final id = 'routine:${Store.newId()}';
    store.append(id, RoutineKeys.type, RoutineKeys.typeRoutine);
    store.append(id, RoutineKeys.note, noteId);
    store.append(id, RoutineKeys.start, schedule.start.toString());
    store.append(id, RoutineKeys.times, schedule.times.join(','));
    if (schedule.rule case final rule?) {
      store.append(id, RoutineKeys.rule, rule.format());
    }
    if (HeadsUpKeys.write(draft.headsUps) case final headsUps?) {
      store.append(HeadsUpKeys.of(id), HeadsUpKeys.headsUps, headsUps);
    }
    final first = schedule.next(schedule.start, 1).firstOrNull;
    if (draft.done && first != null) {
      store.append(
        id,
        RoutineKeys.done(first),
        (draft.doneAt ?? store.clock()).toUtc().toIso8601String(),
      );
    }
  }

  /// Where the Note [noteId] came from over AXT, as the user's own
  /// Devices last wrote it ([currentByOwn]): another person's Device in
  /// a Shared Area can neither set nor change it. Null when it came from
  /// no AXT file.
  AxtFrom? from(String noteId) =>
      AxtFrom.parse(store.currentByOwn(noteId, AxtKeys.from));
}

/// The Routine or Reminder of a Note that goes as its `Task`: the one
/// whose first Occurrence comes first, by id when two start alike; one
/// without any Occurrence last.
Routine? _chosen(List<Routine> routines) {
  Routine? chosen;
  Occurrence? at;
  for (final r in routines) {
    final first = r.schedule.next(r.schedule.start, 1).firstOrNull;
    final better =
        chosen == null ||
        switch ((first, at)) {
          (null, null) => r.id.compareTo(chosen.id) < 0,
          (null, _) => false,
          (_, null) => true,
          (final f?, final a?) =>
            f.compareTo(a) < 0 ||
                (f.compareTo(a) == 0 && r.id.compareTo(chosen.id) < 0),
        };
    if (better) {
      chosen = r;
      at = first;
    }
  }
  return chosen;
}

/// The RRULE of a `Task` due at [first] on [schedule], as the calendar
/// file writes it (`ics.dart`): several times of day go as BYHOUR and
/// BYMINUTE when they are every hour with every minute named; otherwise
/// the Task keeps the first time only and a COUNT becomes the UNTIL of
/// the last Occurrence. An UNTIL takes the type of the due date.
String? _repeat(Schedule schedule, Occurrence first) {
  final rule = schedule.rule;
  if (rule == null) return null;
  var count = rule.count;
  var until = rule.until;
  var byHour = rule.byHour;
  var byMinute = rule.byMinute;
  final times = schedule.dayTimes;
  if (rule.times == null && times.length > 1) {
    final hours = {for (final t in times) t.hour}.toList()..sort();
    final minutes = {for (final t in times) t.minute}.toList()..sort();
    if (hours.length * minutes.length == times.length) {
      byHour = hours;
      byMinute = minutes;
    } else if (count != null) {
      final last = schedule.next(first.day, count).last;
      count = null;
      until = (day: last.day, time: last.time);
    }
  }
  if (until != null) {
    until = first.time == null
        ? (day: until.day, time: null)
        : (day: until.day, time: until.time ?? ClockTime(23, 59));
  }
  return Recurrence(
    frequency: rule.frequency,
    interval: rule.interval,
    byDay: rule.byDay,
    byMonthDay: rule.byMonthDay,
    byMonth: rule.byMonth,
    byHour: byHour,
    byMinute: byMinute,
    count: count,
    until: until,
    weekStart: rule.weekStart,
  ).format();
}

/// The first line of [text], trimmed: a record's title.
String _firstLine(String text) => text.trim().split('\n').first.trim();

/// The lines of [text] after its first, trimmed: a `Task`'s notes.
String _rest(String text) {
  final lines = text.trim().split('\n');
  return lines.skip(1).join('\n').trim();
}

/// The Tags of [text] without their `#`, each once whatever its case, in
/// their order, as written.
List<String> _tagsOf(String text) {
  final seen = <String>{};
  return [
    for (final t in TextTags.find(text))
      if (seen.add(t.tag)) text.substring(t.start + 1, t.end),
  ];
}

ax.AxtDateTime _instant(DateTime at) {
  final u = at.toUtc();
  return ax.AxtDateTime(
    year: u.year,
    month: u.month,
    day: u.day,
    hour: u.hour,
    minute: u.minute,
    second: u.second,
    millisecond: u.millisecond,
    zone: 'Etc/UTC',
    offsetSeconds: 0,
    instantMs: u.millisecondsSinceEpoch,
  );
}

ax.AxtDateTime _floating(Occurrence o) => ax.AxtDateTime(
  year: o.day.year,
  month: o.day.month,
  day: o.day.day,
  hour: o.time?.hour ?? 0,
  minute: o.time?.minute ?? 0,
  second: 0,
  millisecond: 0,
);

Map<String, Object?> _map(Object? value) => switch (value) {
  final Map<String, Object?> map => map,
  _ => throw StateError('a record is no map'),
};

/// The Note a record of [type] with [value] makes; one of a type none of
/// [AxtTypes.taken] by its [description], the JSON form its sender wrote
/// into the file, null when none came with it (ADR 0085).
AxtNoteDraft _draft(
  String type,
  Map<String, Object?> value,
  WallClock wallClock,
  Map<String, Object?>? description,
) {
  String text(String field) => switch (value[field]) {
    final String s => _lines(s),
    _ => '',
  };
  final relations = _relationsOf(value['relations']);
  switch (type) {
    case AxtTypes.note:
      final markdown = value['format'] == 'MARKDOWN';
      final format = markdown ? TextFormats.markdown : TextFormats.plain;
      final title = text('title').trim();
      var body = text('text');
      if (title.isNotEmpty &&
          _firstLine(TextFormats.visible(format, body)) != title) {
        body = body.trim().isEmpty ? title : '$title\n$body';
      }
      final tags = _missingTags(value['tags'], body);
      if (tags.isNotEmpty) body = body.isEmpty ? tags : '$body\n$tags';
      return AxtNoteDraft(text: body, format: format, relations: relations);
    case AxtTypes.task:
      final body = [
        text('title').trim(),
        text('notes').trim(),
      ].where((s) => s.isNotEmpty).join('\n');
      final due = value['due'];
      if (due is! Map<String, Object?>) {
        return AxtNoteDraft(
          text: body,
          format: TextFormats.plain,
          relations: relations,
        );
      }
      final allDay = value['due_all_day'] == true;
      final start = _wall(due, wallClock, allDay: allDay);
      final rule = switch (value['repeat']) {
        final String r => Recurrence.tryParse(r),
        _ => null,
      };
      final schedule = Schedule(
        start: start.day,
        times: [?start.time],
        rule: rule,
      );
      final done = value['done'] == true;
      return AxtNoteDraft(
        text: body,
        format: TextFormats.plain,
        schedule: schedule,
        done: done,
        doneAt: done ? _instantOf(value['done_at']) : null,
        relations: relations,
      );
    case AxtTypes.appointment:
      final body = [
        text('title').trim(),
        text('location').trim(),
        text('notes').trim(),
      ].where((s) => s.isNotEmpty).join('\n');
      final start = value['start'];
      if (start is! Map<String, Object?>) {
        return AxtNoteDraft(
          text: body,
          format: TextFormats.plain,
          relations: relations,
        );
      }
      final allDay = value['all_day'] == true;
      final at = _wall(start, wallClock, allDay: allDay);
      return AxtNoteDraft(
        text: body,
        format: TextFormats.plain,
        schedule: Schedule(start: at.day, times: [?at.time]),
        headsUps: _headsUps(value['reminders'], allDay: allDay),
        relations: relations,
      );
    case AxtTypes.person:
      final person = _personOf(value);
      final parts = [
        person.prefix,
        person.givenName,
        person.middleName,
        person.familyName,
        person.suffix,
      ].nonNulls.join(' ');
      final name = switch (_line(text('display_name'))) {
        final shown? => shown,
        null when parts.isNotEmpty => parts,
        null => 'Person',
      };
      return AxtNoteDraft(
        text: NoteKinds.join(name, PersonNotes.trimmed(text('notes'))),
        format: TextFormats.plain,
        person: person,
        relations: relations,
      );
  }
  final object = _members(description?['kind'], 'axt.ObjectField');
  final fields = _fieldsOf(object);
  return AxtNoteDraft(
    text: _anyText(type, description, object, fields, value),
    format: TextFormats.plain,
    relations: [
      for (final field in fields)
        if (_brick(field) == 'axt.RelationField')
          if (field['name'] case final String name)
            ..._relationsOf(value[name]),
    ],
    measure: type == AxtTypes.measurement
        ? _measureOf(value, wallClock, _labelOf(description))
        : null,
  );
}

/// The entry a `Measurement` [value] makes (obf-1290): its `quantity`
/// on one line, else [label], the type's, else "Measurement"; its
/// `unit` as a Tally field's ([_tallyUnit]); its `value` in that unit's
/// base unit; its `measured_at`, a zoned one at its instant, a floating
/// one at that time on this Device's wall clock ([_fromWall]); and its
/// `notes` on one line. Null where its value is no number a field
/// holds, or it names no time of a day there is.
AxtMeasureDraft? _measureOf(
  Map<String, Object?> value,
  WallClock wallClock,
  String label,
) {
  final amount = value['value'];
  final measured = value['measured_at'];
  if (amount is! double || measured is! Map<String, Object?>) return null;
  final unit = _tallyUnit(switch (value['unit']) {
    final String u => _line(u) ?? '',
    _ => '',
  });
  final base = TallyUnits.toBase(amount, unit, UnitSystem.metric);
  if (tallyMicro(base) == null) return null;
  final DateTime at;
  if (measured['instant_ms'] case final int ms) {
    // Beyond what a time holds, and beyond the year 9999, is no time.
    if (ms.abs() > 8640000000000000) return null;
    at = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  } else if (_wallTime(measured) case final wall?) {
    at = _fromWall(wall, wallClock);
  } else {
    return null;
  }
  if (at.year < 1 || at.year > 9999) return null;
  final named = _line(switch (value['quantity']) {
    final String q => q,
    _ => '',
  });
  return AxtMeasureDraft(
    quantity: named ?? _line(label) ?? 'Measurement',
    unit: unit,
    value: encodeTallyNumber(base),
    at: at,
    line:
        _line(switch (value['notes']) {
          final String n => n,
          _ => '',
        }) ??
        '',
  );
}

/// A Tally field's unit for the UCUM code [ucum] (obf-1290): `°C` for
/// `Cel`, `°` for `deg`, none for a count (`1` or none), else the code
/// as it is, a known unit's code where it is one (`g`, `kg`, `cm`, `h`).
String _tallyUnit(String ucum) => switch (ucum) {
  '' || '1' => '',
  'Cel' => '°C',
  'deg' => '°',
  _ => ucum,
};

/// The time a floating AXT date and time [value] reads, as a UTC time
/// of the same fields; null where it names no time of a day from the
/// year 1 to 9999 there is.
DateTime? _wallTime(Map<String, Object?> value) {
  final day = [
    for (final name in ['year', 'month', 'day'])
      if (value[name] case final int n) n,
  ];
  final time = [
    for (final name in ['hour', 'minute', 'second', 'millisecond'])
      switch (value[name]) {
        final int n => n,
        _ => 0,
      },
  ];
  if (day.length < 3) return null;
  final [y, mo, d] = day;
  final [h, mi, s, ms] = time;
  if (y < 1 || y > 9999 || h > 23 || mi > 59 || s > 59 || ms > 999) {
    return null;
  }
  if (time.any((n) => n < 0)) return null;
  final at = DateTime.utc(y, mo, d, h, mi, s, ms);
  return at.year == y && at.month == mo && at.day == d ? at : null;
}

/// The instant whose time on [wallClock] is [wall], given as a UTC
/// time of the same fields: [wall] less the wall clock's offset there,
/// taken twice so a change of the offset in between counts. The
/// desktop core takes the same.
DateTime _fromWall(DateTime wall, WallClock wallClock) {
  var at = wall;
  for (var i = 0; i < 2; i++) {
    final shown = wallClock(at);
    final read = DateTime.utc(
      shown.year,
      shown.month,
      shown.day,
      shown.hour,
      shown.minute,
      shown.second,
      shown.millisecond,
    );
    at = wall.subtract(read.difference(at));
  }
  return at;
}

/// [text] with its line breaks as LF.
String _lines(String text) =>
    text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

/// [text] on one line, its line breaks as spaces, trimmed as Rust's
/// `str::trim` trims; null when nothing is left.
String? _line(String text) => PersonNotes.oneLine(
  text.replaceAll('\r\n', ' ').replaceAll('\r', ' ').replaceAll('\n', ' '),
);

/// The fields of a `Person` [value] (ADR 0075, 0085).
AxtPersonDraft _personOf(Map<String, Object?> value) {
  String text(Map<String, Object?> map, String field) => switch (map[field]) {
    final String s => s,
    _ => '',
  };
  String? line(String field) => _line(text(value, field));
  List<Map<String, Object?>> items(String field) => [
    if (value[field] case final List<Object?> list)
      for (final item in list)
        if (item is Map<String, Object?>) item,
  ];
  return AxtPersonDraft(
    prefix: line('prefix'),
    givenName: line('given_name'),
    middleName: line('middle_name'),
    familyName: line('family_name'),
    suffix: line('suffix'),
    birthday: _birthdayOf(value['birthday']),
    phones: [
      for (final p in items('phones'))
        if (_line(text(p, 'number')) case final number?)
          PersonPhone(label: _line(text(p, 'label')) ?? '', number: number),
    ],
    emails: [
      for (final e in items('emails'))
        if (_line(text(e, 'address')) case final address?)
          PersonEmail(label: _line(text(e, 'label')) ?? '', address: address),
    ],
    addresses: [
      for (final a in items('addresses'))
        if (PersonAddress(
              label: _line(text(a, 'label')) ?? '',
              street: PersonNotes.streetOf(_lines(text(a, 'street'))),
              postalCode: _line(text(a, 'postal_code')) ?? '',
              locality: _line(text(a, 'locality')) ?? '',
              region: _line(text(a, 'region')) ?? '',
              country: _line(text(a, 'country')) ?? '',
            )
            case final address when !address.isEmpty)
          address,
    ],
  );
}

/// The birthday an AXT `Date` [date] holds: a day there is, with or
/// without its year; null for a month or a year alone.
Birthday? _birthdayOf(Object? date) {
  if (date is! Map<String, Object?>) return null;
  final (year, month, day) = (date['year'], date['month'], date['day']);
  if (month is! int || day is! int) return null;
  final birthday = Birthday(
    year: year is int ? year : null,
    month: month,
    day: day,
  );
  return birthday.isValid ? birthday : null;
}

/// The relations of a record [value] of a field of relations (AXT
/// `spec/fields.md`, section 11), in their order; one to a thing outside
/// AXT, one of an id that is no UUID, of a kind that is no name
/// ([RelationKinds.isName]) and of a note longer than
/// [RelationKeys.maxNoteBytes] left out.
List<AxtRelationDraft> _relationsOf(Object? value) {
  if (value is! List<Object?>) return const [];
  final out = <AxtRelationDraft>[];
  for (final item in value) {
    if (item
        case {
          'id': final String id,
          'kind': final String kind,
          'target':
              {'id': final String target} && final Map<Object?, Object?> to,
        }
        when !to.containsKey('uri')) {
      final digits = id.replaceAll('-', '').toLowerCase();
      final note = switch (item['note']) {
        final String n => n,
        _ => '',
      };
      if (!_hex32.hasMatch(digits) ||
          !RelationKinds.isName(kind) ||
          utf8.encode(note).length > RelationKeys.maxNoteBytes) {
        continue;
      }
      out.add(
        AxtRelationDraft(
          id: digits,
          kind: kind,
          target: target,
          sender: switch (to['sender']) {
            final List<int> key => hex(key),
            _ => null,
          },
          note: note,
        ),
      );
    }
  }
  return out;
}

/// [records] of a file, each `Measurement` whose `subject` ([subjects],
/// on one line by its record id) is the name of exactly one `Pet`
/// ([names], its `name` on one line by its record id) or the first line
/// of the Note of exactly one `Person` among them given a relation to
/// that record after its own (obf-1289): `axt.related`, under the
/// Measurement's own id, so it is one however often it is taken, and
/// one with the Measurement's own relation to that record.
List<AxtRecord> _subjectsLinked(
  List<AxtRecord> records,
  Map<String, String> subjects,
  Map<String, String> names,
) {
  if (subjects.isEmpty) return records;
  final named = <String, List<String>>{};
  for (final r in records) {
    final name = switch (r.type) {
      AxtTypes.pet when r.draft != null => names[r.id],
      AxtTypes.person => switch (r.draft?.text.split('\n').first) {
        final first? => _line(first),
        null => null,
      },
      _ => null,
    };
    if (name != null) (named[name] ??= []).add(r.id);
  }
  return [
    for (final r in records)
      if ((subjects[r.id], r.draft) case (final subject?, final draft?)
          when _hex32.hasMatch(r.id.replaceAll('-', '').toLowerCase()))
        if (named[subject] case [final target])
          AxtRecord(
            id: r.id,
            version: r.version,
            type: r.type,
            result: r.result,
            draft: AxtNoteDraft(
              text: draft.text,
              format: draft.format,
              schedule: draft.schedule,
              done: draft.done,
              doneAt: draft.doneAt,
              headsUps: draft.headsUps,
              person: draft.person,
              measure: draft.measure,
              relations: [
                ...draft.relations,
                AxtRelationDraft(
                  id: r.id.replaceAll('-', '').toLowerCase(),
                  kind: RelationKinds.related,
                  target: target,
                ),
              ],
            ),
          )
        else
          r
      else
        r,
  ];
}

/// The members of the brick [kind] holds when it is [brick], as a
/// description's JSON form holds them: `{"axt.ObjectField": {…}}`.
Map<String, Object?>? _members(Object? kind, String brick) => switch (kind) {
  final Map<String, Object?> bricks => switch (bricks[brick]) {
    final Map<String, Object?> members => members,
    _ => null,
  },
  _ => null,
};

/// The full name of the brick of the description of a [field].
String? _brick(Map<String, Object?> field) => switch (field['kind']) {
  final Map<String, Object?> kind when kind.length == 1 => kind.keys.first,
  _ => null,
};

/// The fields of an [object]'s members, in their order.
List<Map<String, Object?>> _fieldsOf(Map<String, Object?>? object) => [
  if (object?['fields'] case final List<Object?> fields)
    for (final f in fields)
      if (f is Map<String, Object?>) f,
];

/// The label of the texts of [of]: a field, a symbol or a type; empty for
/// none.
String _labelOf(Map<String, Object?>? of) => switch (of?['texts']) {
  {'label': final String label} => label,
  _ => '',
};

/// The emoji of the texts of [of] on one line and a space after it;
/// empty for none (obf-1290).
String _emojiOf(Map<String, Object?>? of) => switch (of?['texts']) {
  {'emoji': final String emoji} => switch (_line(emoji)) {
    final shown? => '$shown ',
    null => '',
  },
  _ => '',
};

/// The help text of the texts of [of] on one line; null for none
/// (obf-1290).
String? _helpOf(Map<String, Object?>? of) => switch (of?['texts']) {
  {'help': final String help} => _line(help),
  _ => null,
};

/// The text of a record [value] of [type] none of [AxtTypes.taken], by
/// its [description] (ADR 0085, obf-1290): first the type's emoji and
/// the shown value of the field its object names as its title, the
/// type's label or the last part of its name; then the type's help text;
/// then each other field whose shown value is not empty, as
/// `<emoji> <label>: <value>`, a line each.
String _anyText(
  String type,
  Map<String, Object?>? description,
  Map<String, Object?>? object,
  List<Map<String, Object?>> fields,
  Map<String, Object?> value,
) {
  final title = switch (object?['title']) {
    final String t => t,
    _ => '',
  };
  var head = '';
  final lines = <String>[];
  for (final field in fields) {
    final name = switch (field['name']) {
      final String n => n,
      _ => '',
    };
    final shown = _shown(field, value[name]);
    if (title.isNotEmpty && name == title) {
      head = shown;
    } else if (shown.isNotEmpty) {
      final label = _labelOf(field);
      lines.add('${_emojiOf(field)}${label.isEmpty ? name : label}: $shown');
    }
  }
  if (head.isEmpty) head = _labelOf(description);
  if (head.isEmpty) head = type.split('.').last;
  return [
    '${_emojiOf(description)}$head',
    ?_helpOf(description),
    ...lines,
  ].join('\n');
}

/// The shown value of [value] of the field [field] describes (ADR 0085);
/// empty for null, for a value not of its kind, and for a relation, an
/// extension and bytes.
String _shown(Map<String, Object?> field, Object? value) {
  final brick = _brick(field);
  if (brick == null || value == null) return '';
  final members = _members(field['kind'], brick) ?? const {};
  switch (brick) {
    case 'axt.BooleanField':
      return value is bool ? (value ? 'yes' : 'no') : '';
    case 'axt.IntField' || 'axt.LongField':
      return value is int ? '$value' : '';
    case 'axt.DoubleField':
      return value is double ? axtDouble(value) : '';
    case 'axt.EnumField':
      if (value is! String) return '';
      for (final symbol in [
        if (members['symbols'] case final List<Object?> symbols)
          for (final s in symbols)
            if (s is Map<String, Object?> && s['symbol'] == value) s,
      ]) {
        final label = _labelOf(symbol);
        return '${_emojiOf(symbol)}${label.isEmpty ? value : label}';
      }
      return value;
    case 'axt.DateField':
      return value is Map<String, Object?> ? _date(value) : '';
    case 'axt.DateTimeField':
      if (value is! Map<String, Object?>) return '';
      final day = _date(value);
      final time = _time(value);
      final zone = switch (value['zone']) {
        final String z when z.isNotEmpty => ' $z',
        _ => '',
      };
      return day.isEmpty || time.isEmpty ? '' : '$day $time$zone';
    case 'axt.TimeField':
      return value is Map<String, Object?> ? _time(value) : '';
    case 'axt.DurationField':
      return value is Map<String, Object?> ? axtDuration(value) : '';
    case 'axt.ListField':
      final item = switch (members['items']) {
        final Map<String, Object?> f => f,
        _ => null,
      };
      if (item == null || value is! List<Object?>) return '';
      return [for (final v in value) _shown(item, v)]
          .where((s) => s.isNotEmpty)
          .join(', ');
    case 'axt.MapField':
      final item = switch (members['values']) {
        final Map<String, Object?> f => f,
        _ => null,
      };
      if (item == null || value is! Map<String, Object?>) return '';
      final keys = value.keys.toList()..sort(_byCodePoints);
      return [
        for (final key in keys)
          if (_shown(item, value[key]) case final shown when shown.isNotEmpty)
            '$key: $shown',
      ].join(', ');
    case 'axt.ObjectField':
      if (value is! Map<String, Object?>) return '';
      return [
        for (final f in _fieldsOf(members))
          if (f['name'] case final String name)
            if (_shown(f, value[name]) case final shown when shown.isNotEmpty)
              shown,
      ].join(', ');
    case 'axt.RelationField' || 'axt.ExtensionField' || 'axt.BytesField':
      return '';
  }
  return value is String ? PersonNotes.trimmed(_lines(value)) : '';
}

/// [a] before [b] by their code points, as Rust orders text.
int _byCodePoints(String a, String b) {
  final x = a.runes.toList();
  final y = b.runes.toList();
  for (var i = 0; i < x.length && i < y.length; i++) {
    if (x[i] != y[i]) return x[i].compareTo(y[i]);
  }
  return x.length.compareTo(y.length);
}

/// [n] with at least [width] digits, its sign among them, as Rust's
/// `{:0width$}` writes it.
String _digits(int n, int width) =>
    n < 0 ? '-${'${-n}'.padLeft(width - 1, '0')}' : '$n'.padLeft(width, '0');

/// An AXT `Date` or the date of a `DateTime` [value]: `YYYY-MM-DD`,
/// `--MM-DD` without a year, `YYYY-MM` without a day, `YYYY` alone,
/// `--MM` for a month alone; empty for none.
String _date(Map<String, Object?> value) {
  final year = value['year'];
  final month = value['month'];
  final day = value['day'];
  final y = year is int ? _digits(year, 4) : null;
  final m = month is int ? _digits(month, 2) : null;
  final d = day is int ? _digits(day, 2) : null;
  return switch ((y, m, d)) {
    (final y?, final m?, final d?) => '$y-$m-$d',
    (null, final m?, final d?) => '--$m-$d',
    (final y?, final m?, null) => '$y-$m',
    (final y?, null, _) => y,
    (null, final m?, null) => '--$m',
    _ => '',
  };
}

/// The time of day of an AXT `Time` or `DateTime` [value], `HH:MM`; empty
/// for none.
String _time(Map<String, Object?> value) => switch (value) {
  {'hour': final int h, 'minute': final int m} =>
    '${_digits(h, 2)}:${_digits(m, 2)}',
  _ => '',
};

/// An AXT `Duration` [value] as ISO 8601 writes it (AXT `spec/time.md`,
/// section 7), its parts never carried into each other: `P1M2DT3H`,
/// `-PT15M` for one that reaches back, `PT0S` for none, seconds with
/// their milliseconds where there are some (`PT1.5S`). The desktop core
/// writes the same.
String axtDuration(Map<String, Object?> value) {
  int part(String name) => switch (value[name]) {
    final int n => n,
    _ => 0,
  };
  final parts = [part('months'), part('days'), part('millis')];
  final back = parts.any((p) => p < 0);
  final [months, days, millis] = [for (final p in parts) p.abs()];
  if (months == 0 && days == 0 && millis == 0) return 'PT0S';
  final out = StringBuffer(back ? '-P' : 'P');
  if (months > 0) out.write('${months}M');
  if (days > 0) out.write('${days}D');
  if (millis > 0) {
    out.write('T');
    final hours = millis ~/ 3600000;
    final minutes = millis ~/ 60000 % 60;
    final seconds = millis ~/ 1000 % 60;
    final ms = millis % 1000;
    if (hours > 0) out.write('${hours}H');
    if (minutes > 0) out.write('${minutes}M');
    if (seconds > 0 || ms > 0) {
      final fraction = ms == 0
          ? ''
          : '.${_digits(ms, 3).replaceFirst(RegExp(r'0+$'), '')}';
      out.write('$seconds${fraction}S');
    }
  }
  return out.toString();
}

/// A double [x] as both cores show it (ADR 0085): its shortest digits
/// that read back to it, in plain decimal without an exponent, without
/// a fraction where it has none; `NaN`, `Infinity` and `-Infinity` as
/// they are.
String axtDouble(double x) {
  if (x.isNaN) return 'NaN';
  if (x.isInfinite) return x > 0 ? 'Infinity' : '-Infinity';
  var text = x.toString();
  final negative = text.startsWith('-');
  if (negative) text = text.substring(1);
  var exponent = 0;
  final e = text.indexOf('e');
  if (e >= 0) {
    exponent = int.parse(text.substring(e + 1));
    text = text.substring(0, e);
  }
  final dot = text.indexOf('.');
  var digits = dot < 0 ? text : text.replaceFirst('.', '');
  var point = (dot < 0 ? text.length : dot) + exponent;
  // Leading zeros moved out of the digits, trailing ones of the fraction
  // dropped.
  while (digits.length > 1 && digits.startsWith('0')) {
    digits = digits.substring(1);
    point--;
  }
  digits = digits.replaceFirst(RegExp(r'0+$'), '');
  if (digits.isEmpty) return negative ? '-0' : '0';
  final String plain;
  if (point <= 0) {
    plain = '0.${'0' * -point}$digits';
  } else if (point >= digits.length) {
    plain = '$digits${'0' * (point - digits.length)}';
  } else {
    plain = '${digits.substring(0, point)}.${digits.substring(point)}';
  }
  return negative ? '-$plain' : plain;
}

/// The tags of [tags] ([_tagOf]) not in [body] yet, each
/// once whatever its case, in their order, apart by spaces.
String _missingTags(Object? tags, String body) {
  if (tags is! List<Object?>) return '';
  final seen = {for (final t in TextTags.find(body)) t.tag};
  return [
    for (final name in tags)
      if (name is String)
        if (_tagOf(name) case final tag? when seen.add(tag.toLowerCase())) tag,
  ].join(' ');
}

/// The tag a record's tag [name] is in a text: each part between `/`
/// as [TextTags.fromLabel] makes it, nested again by `/`; null when
/// nothing is left.
String? _tagOf(String name) {
  final parts = [
    for (final part in name.split('/'))
      if (TextTags.fromLabel(part) case final tag?) tag.substring(1),
  ];
  return parts.isEmpty ? null : '#${parts.join('/')}';
}

/// The Occurrence an AXT date and time [value] is on this Device's wall
/// clock: a zoned one through its instant and [wallClock], a floating
/// one as it reads; [allDay] keeps only its day as written.
Occurrence _wall(
  Map<String, Object?> value,
  WallClock wallClock, {
  required bool allDay,
}) {
  int field(String name) => switch (value[name]) {
    final int n => n,
    _ => 0,
  };
  if (allDay) {
    return Occurrence(Day(field('year'), field('month'), field('day')));
  }
  final instant = value['instant_ms'];
  if (value['zone'] is String && instant is int) {
    final wall = wallClock(
      DateTime.fromMillisecondsSinceEpoch(instant, isUtc: true),
    );
    return Occurrence(
      Day(wall.year, wall.month, wall.day),
      ClockTime(wall.hour, wall.minute),
    );
  }
  return Occurrence(
    Day(field('year'), field('month'), field('day')),
    ClockTime(field('hour'), field('minute')),
  );
}

/// The instant of a zoned AXT date and time [value]; null for a
/// floating one, which names none.
DateTime? _instantOf(Object? value) {
  if (value case {'zone': String _, 'instant_ms': final int ms}) {
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }
  return null;
}

/// The Heads-ups of an `Appointment`'s [reminders]: each length before
/// its start in whole minutes, an all-day one in whole days; one at or
/// after the start, one in months, one of seconds and one further ahead
/// than [HeadsUpKeys.maxMinutes] are left out.
List<int> _headsUps(Object? reminders, {required bool allDay}) {
  if (reminders is! List<Object?>) return const [];
  final minutes = <int>[];
  for (final r in reminders) {
    if (r
        case {
          'months': final int months,
          'days': final int days,
          'millis': final int millis,
        }
        when months == 0) {
      final total = days * 86400000 + millis;
      if (total >= 0 || total % 60000 != 0) continue;
      final before = -total ~/ 60000;
      if (allDay && before % 1440 != 0) continue;
      minutes.add(before);
    }
  }
  return HeadsUpKeys.read(HeadsUpKeys.write(minutes));
}
