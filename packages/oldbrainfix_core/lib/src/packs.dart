import 'dart:convert';
import 'dart:typed_data';

import 'account_notes.dart';
import 'account_statements.dart';
import 'blobs.dart';
import 'checklists.dart';
import 'file_text.dart';
import 'hidden_from_ai.dart';
import 'frogs.dart';
import 'grooming.dart' show Grooming;
import 'logins.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'person_notes.dart';
import 'person_settings.dart';
import 'places.dart';
import 'profiles.dart';
import 'relations.dart';
import 'routines.dart';
import 'schedule.dart';
import 'sessions.dart';
import 'shared_areas.dart';
import 'shopping_lists.dart';
import 'signing.dart';
import 'store.dart';
import 'tallies.dart';
import 'tally_units.dart';
import 'text_boxes.dart';
import 'text_format.dart';

/// Packs (#164, ADR 0043): a file of copies of Notes picked from an Area,
/// a Topic or a Note, handed over through any messenger. The receiver
/// keeps the copies as their own, in new Areas and Topics; nothing links
/// them back, nothing updates or cancels them. A Pack is no Sent Item
/// (one Note, encrypted, owned by the sender) and no Share to an app.
///
/// What a Note brings is what it is: its text and Sections, its kind
/// (the Lines of a Checklist unticked, a Shopping List's open with their
/// reappear times, a Tally's fields, a Session's pool, counts and rule,
/// an Account's IBAN, BIC, holder and currency), its Routines and
/// Reminders with their schedules, an open Frog, and those of its photos,
/// recordings, attached files (ADR 0047), Photo Texts, Transcripts and
/// Attachment Texts that are ticked; and the Relations "holds" between
/// two of the Pack's Notes (obf-1363). Never a Tally's entries, ticks,
/// check-offs, an Account's Transactions, card or Mine, its Capture
/// Context, its other Relations or its history.
///
/// The file is one JSON object, keys sorted and no spaces, the same
/// bytes from both cores:
/// `{"pack":<payload>,"sig":<signature>,"type":"oldbrainfix-pack"}`. `pack` is the payload as a string, `sig`
/// is there only when the payload carries the sender's Profile card
/// ("Add my Profile"): the signature of the Device that made the card
/// over [packBytes] of the payload. A later format writes `format`; only
/// an absent one or the whole number 1 is this version's (ADR 0034).
const packExtension = 'obfpack';

/// The type a Pack is shared as.
const packMimeType = 'application/vnd.oldbrainfix.pack';

/// What a Pack file says it is.
const _packType = 'oldbrainfix-pack';

/// What the field of a Note a Pack brought, kept with "Claim as mine"
/// unticked, holds: `{"id":<Profile id>,"name":<name>}`, the sender the
/// "From …" badge names. Null once the receiver removed the badge.
abstract final class PackKeys {
  static const from = 'packFrom';
}

/// The bytes a Pack's signature covers: the payload as sent.
Uint8List packBytes(String payload) => utf8.encode('oldbrainfix:pack:$payload');

/// The name the Pack [picked] goes by when written at [now], local time
/// (obf-1370): what it was made from, then the day and the minute, as
/// `Groceries 2026-12-21 14-05.obfpack`. One Note gives its title; Notes
/// all in one Topic that Topic, all in one Area that Area; else the first
/// Note's title and "+N" for the others. Characters a file name cannot
/// hold are dropped; with nothing left it is `oldbrainfix-pack`.
String packFileName(Pack picked, DateTime now) {
  String two(int n) => n.toString().padLeft(2, '0');
  final name = _fileSafe(_packTitle(picked));
  return '${name.isEmpty ? 'oldbrainfix-pack' : name} '
      '${now.year}-${two(now.month)}-${two(now.day)} '
      '${two(now.hour)}-${two(now.minute)}.$packExtension';
}

/// What [pack] was made from, as [packFileName] names it.
String _packTitle(Pack pack) {
  final notes = [
    for (final note in pack.notes)
      if (!note.outside) note,
  ];
  if (notes.isEmpty) return '';
  if (notes.length == 1) return _noteTitle(notes.first.text);
  final areas = {for (final note in notes) note.area};
  if (areas.length == 1) {
    if (areas.first case final a? when a < pack.areas.length) {
      final area = pack.areas[a];
      final topics = {for (final note in notes) note.topic};
      if (topics.length == 1) {
        if (topics.first case final t? when t < area.topics.length) {
          return area.topics[t];
        }
      }
      return area.name;
    }
  }
  return '${_noteTitle(notes.first.text)} +${notes.length - 1}';
}

/// The first line of [text] with words, without a heading's `#`.
String _noteTitle(String text) {
  for (final line in text.split('\n')) {
    final words = line.replaceFirst(RegExp(r'^\s*#+'), '').trim();
    if (words.isNotEmpty) return words;
  }
  return '';
}

/// [title] without what a file name cannot hold, its spaces single, at
/// most 60 characters, and no dot or space at its end.
String _fileSafe(String title) {
  final kept = StringBuffer();
  var space = false;
  for (final rune in title.runes) {
    if (rune < 0x20 || rune == 0x7f || r'\/:*?"<>|'.runes.contains(rune)) {
      continue;
    }
    if (rune == 0x20 || rune == 0x09) {
      space = kept.isNotEmpty;
      continue;
    }
    if (space) kept.write(' ');
    space = false;
    kept.writeCharCode(rune);
  }
  var runes = kept.toString().runes.toList();
  if (runes.length > 60) runes = runes.sublist(0, 60);
  while (runes.isNotEmpty && (runes.last == 0x20 || runes.last == 0x2e)) {
    runes.removeLast();
  }
  return String.fromCharCodes(runes);
}

/// A file that is no Pack this app can read: no JSON, damaged, or
/// carrying a Profile whose signature does not hold over what it holds,
/// as when it was changed after it was signed.
class NotAPack implements Exception {
  const NotAPack();

  @override
  String toString() => 'NotAPack';
}

/// A Pack of a format a later version of the app writes (ADR 0034): this
/// app needs an update to open it.
class PackNeedsUpdate implements Exception {
  const PackNeedsUpdate();

  @override
  String toString() => 'PackNeedsUpdate';
}

/// A Pack carrying the Profile of a person the user blocked: it is not
/// opened (Q471).
class PackFromBlocked implements Exception {
  const PackFromBlocked();

  @override
  String toString() => 'PackFromBlocked';
}

/// An Area of a Pack: its name and the names of its Topics the Pack's
/// Notes are filed into. Nothing else of the Area goes along (Q469).
class PackArea {
  final String name;
  final List<String> topics;

  const PackArea(this.name, [this.topics = const []]);
}

/// A Section of a Pack's Note: its text, the format it is in and the
/// version of its structure; not when it was captured.
class PackSection {
  final String text;
  final String format;
  final int version;

  const PackSection(
    this.text, {
    this.format = TextFormats.plain,
    this.version = TextFormats.version,
  });
}

/// A Line of a Pack's Checklist or Shopping List: its text, whether it is
/// under the Line above (a Checklist's), and its reappear time (a
/// Shopping List's). It arrives unticked, open.
class PackLine {
  final String text;
  final bool indent;
  final Reappear? reappear;

  const PackLine(this.text, {this.indent = false, this.reappear});
}

/// A field of a Pack's Tally: as set up, without a value.
class PackField {
  final String name;
  final String unit;
  final TallyRule rule;

  /// The target as the log keeps it ([encodeTallyNumber]), or null.
  final String? target;
  final bool hidden;

  /// Whether it is a Check field (#264).
  final bool check;

  /// The index of the field among the Tally's fields this one
  /// multiplied (#200), or null.
  final int? multiplies;

  const PackField({
    required this.name,
    this.unit = '',
    this.rule = TallyRule.sum,
    this.target,
    this.hidden = false,
    this.check = false,
    this.multiplies,
  });
}

/// A Session of a Pack's Note: its pool as the indices of the Pack's
/// Notes that are its Tallies, its counts and its rule.
class PackSession {
  final List<int> pool;
  final int count;

  /// The count of a weekday (1 for Monday to 7 for Sunday) with its own.
  final Map<int, int> counts;
  final SessionRule rule;

  const PackSession({
    required this.pool,
    required this.count,
    this.counts = const {},
    required this.rule,
  });
}

/// A photo, a voice recording or an attached file of a Pack's Note: its
/// hash, whether its file goes along, its size then, and its Photo Text,
/// Transcript or Attachment Text; an attached file with its name, media
/// type and pages.
class PackFile {
  final String hash;

  /// The file's bytes as the Pack carries them; null when the file stays
  /// out. On export they are read when the Pack is written.
  final Uint8List? bytes;

  /// Whether the file goes along.
  final bool hasFile;

  /// How many bytes the file has; 0 without it.
  final int size;

  /// The Photo Text, Transcript or Attachment Text, or null when none
  /// goes along.
  final String? text;

  /// An attached file's name and media type, as kept ([cleanName],
  /// [cleanType]); empty for a photo or a recording.
  final String name;
  final String mediaType;

  /// How many pages an attached file has, when they were counted.
  final int? pages;

  const PackFile(
    this.hash, {
    this.bytes,
    this.hasFile = false,
    this.size = 0,
    this.text,
    this.name = '',
    this.mediaType = '',
    this.pages,
  });
}

/// A Routine or Reminder of a Pack's Note: its schedule and its Ring
/// (obf-1259), a sound of one's own with its bytes.
class PackRoutine {
  final Schedule schedule;

  /// Its Ring; null for none, as in a Pack of a version before.
  final RingCopy? ring;

  /// The birthday a Person's birthday Routine follows
  /// ([RoutineKeys.birthday], ADR 0076), as it is stored, on a Backup's
  /// Notes taken back and a Legacy space's Area taken over alone
  /// (obf-1390): no Pack's file writes or reads it. Null for any other
  /// Routine and any other Pack.
  final String? birthday;

  const PackRoutine(this.schedule, {this.ring, this.birthday});

  /// Whether it is a Reminder: its schedule happens once.
  bool get once => schedule.once;
}

/// A Note of a Pack.
class PackNote {
  /// The index of its Area among the Pack's, null for none; and of its
  /// Topic among that Area's.
  final int? area;
  final int? topic;

  /// Whether a Session of the Pack brought it from outside what the Pack
  /// was made from: it shows under that Session.
  final bool outside;
  final String text;
  final String format;
  final int version;
  final List<PackSection> sections;

  /// The Lines of its Checklist or Shopping List; null for neither.
  final List<PackLine>? lines;
  final bool shopping;

  /// The fields of its Tally; empty for none.
  final List<PackField> fields;

  /// Its Tally's bar length (#264), null for a day as never set; and
  /// whether it counts in sets.
  final TallyPeriod? bar;
  final bool sets;

  /// How many sets an entry of its Tally starts with (obf-1159), 2 to
  /// [TallyKeys.maxSets] while it counts in sets; null for none given,
  /// as an older app's Pack gives none.
  final int? setCount;
  final PackSession? session;

  /// Its Routines and Reminders, as their schedules with their Rings.
  final List<PackRoutine> routines;

  /// Whether it carries an open Frog.
  final bool frog;
  final List<PackFile> photos;
  final List<PackFile> recordings;

  /// Its attached files (ADR 0047).
  final List<PackFile> attachments;

  /// The fields of its Login (obf-1200): the username and addresses, the
  /// password and one-time code only when the person said they go along;
  /// null for no Login.
  final LoginFields? login;

  /// The bank details of its Account (obf-1363, ADR 0092): the IBAN,
  /// BIC, holder and currency, never Mine, its card or its Transactions;
  /// null for no Account.
  final AccountFields? account;

  /// What of its Account a Backup's Notes taken back and a Legacy space's
  /// Area taken over bring beside [account] (obf-1383): Mine, its card
  /// and its Transactions. Only a Pack read here holds it: no Pack's file
  /// writes or reads it. Null for any other Pack.
  final AccountWhole? whole;

  /// What of its Person a Backup's Notes taken back and a Legacy space's
  /// Area taken over bring (obf-1382): that it is a Person, and its
  /// fields, or those a Note that was a Person once holds unseen
  /// (obf-1390). Only a Pack read here holds it: no Pack's file writes or
  /// reads it, so a Pack's file carries a Person as a Plain Note. Null
  /// for any other Pack.
  final PersonWhole? person;

  /// The id its Note has where a Backup's Notes are taken back or a
  /// Legacy space's Area is taken over (obf-1391): by it "Add" points an
  /// app link to it, in the text of another Note that comes along, and
  /// the order of the parts of another Note at its copy. No Pack's file
  /// writes or reads it. Null for any other Pack.
  final String? wholeId;

  /// The ids of the Notes its parts' order names
  /// ([RelationKeys.partsOrder]), in their order, as it lies there, on
  /// the same two ways alone (obf-1391); empty for none and for any other
  /// Pack.
  final List<String> partsOrder;

  const PackNote({
    this.area,
    this.topic,
    this.outside = false,
    required this.text,
    this.format = TextFormats.plain,
    this.version = TextFormats.version,
    this.sections = const [],
    this.lines,
    this.shopping = false,
    this.fields = const [],
    this.bar,
    this.sets = false,
    this.setCount,
    this.session,
    this.routines = const [],
    this.frog = false,
    this.photos = const [],
    this.recordings = const [],
    this.attachments = const [],
    this.login,
    this.account,
    this.whole,
    this.person,
    this.wholeId,
    this.partsOrder = const [],
  });

  /// The kind it is.
  NoteKind get kind => fields.isNotEmpty
      ? NoteKind.tally
      : session != null
      ? NoteKind.session
      : login != null
      ? NoteKind.login
      : account != null
      ? NoteKind.account
      : person?.isPerson ?? false
      ? NoteKind.person
      : lines == null
      ? NoteKind.plain
      : shopping
      ? NoteKind.shoppingList
      : NoteKind.checklist;
}

/// A Relation [RelationKinds.holds] between two Notes of a Pack
/// (obf-1363, ADR 0092): the Person [from] holds the bank account [to],
/// each the index of its Note among the Pack's. No other kind goes along
/// (ADR 0072).
class PackRelation {
  final int from;
  final int to;

  const PackRelation(this.from, this.to);
}

/// A Relation of any kind but [RelationKinds.holds] between two Notes of
/// a Pack read from a Backup to take Notes back or from a Legacy space to
/// take an Area over (obf-1390), or one of [RelationKinds.holds] that has
/// a note, for its note (obf-1391): the Note [from] holds it to the Note
/// [to], each the index of its Note among the Pack's, of [kind] with
/// [note], as the log held it. No Pack's file writes or reads it. The
/// desktop core's `WholeRelation` is the same.
class WholeRelation {
  final int from;
  final int to;
  final String kind;
  final String note;

  const WholeRelation(this.from, this.to, this.kind, this.note);
}

/// What a Pack holds: Areas, Notes, the Relations "holds" between them,
/// and the sender's Profile card when it says who it is from.
class Pack {
  final List<PackArea> areas;
  final List<PackNote> notes;

  /// The Relations [RelationKinds.holds] between its Notes, by
  /// [PackRelation.from] then [PackRelation.to], each once (obf-1363).
  final List<PackRelation> relations;

  /// The Relations of every other kind between its Notes, and those of
  /// [RelationKinds.holds] that have a note (obf-1391), by the Note
  /// holding them in the Pack's order, then their id (obf-1390). Only a
  /// Pack read here from a Backup or a Legacy space holds them: no Pack's
  /// file writes or reads them. Empty for any other Pack.
  final List<WholeRelation> wholeRelations;

  /// The sender's Profile card, `<payload>.<signature>`, or null.
  final String? card;

  const Pack({
    this.areas = const [],
    this.notes = const [],
    this.relations = const [],
    this.wholeRelations = const [],
    this.card,
  });
}

/// What an item of a Pack's tree is.
enum PackItemKind {
  area,
  topic,
  note,
  photo,
  photoText,
  recording,
  transcript,

  /// An attached file (ADR 0047), and its Attachment Text.
  file,
  fileText,
  routine,
  reminder,
  frog,
}

/// One item of a Pack's tree, ticked or not (Q468). An Area or a Topic
/// only groups the items under it; a Note's photos, recordings, their
/// texts, Routines, Reminders and Frog lie under it, and the Tallies a
/// Session brought from outside lie under the Session.
class PackItem {
  /// The key it is ticked by: `n<i>` for the Pack's Note i, `n<i>.p<j>`
  /// and `n<i>.pt<j>` for its photo j and that photo's text, `n<i>.a<j>`
  /// and `n<i>.at<j>` for a recording and its Transcript, `n<i>.r<j>` for
  /// its Routine or Reminder j, `n<i>.f` for its Frog; `a<i>` and
  /// `a<i>.t<j>` for an Area and a Topic, which are never ticked.
  final String key;
  final PackItemKind kind;

  /// The Pack's Note it is or belongs to; null for an Area or a Topic.
  final int? note;

  /// The index of the photo, recording, Routine or Reminder.
  final int? index;

  /// How many bytes it adds to the Pack.
  final int size;
  final List<PackItem> children;

  const PackItem({
    required this.key,
    required this.kind,
    this.note,
    this.index,
    this.size = 0,
    this.children = const [],
  });
}

/// The keys of Pack items.
abstract final class PackItemKeys {
  static String note(int i) => 'n$i';
  static String photo(int i, int j) => 'n$i.p$j';
  static String photoText(int i, int j) => 'n$i.pt$j';
  static String recording(int i, int j) => 'n$i.a$j';
  static String file(int i, int j) => 'n$i.d$j';
  static String fileText(int i, int j) => 'n$i.dt$j';
  static String transcript(int i, int j) => 'n$i.at$j';
  static String routine(int i, int j) => 'n$i.r$j';
  static String frog(int i) => 'n$i.f';
}

/// How many characters [bytes] take as base64.
int _base64Length(int bytes) => (bytes + 2) ~/ 3 * 4;

int _utf8Length(String text) => utf8.encode(text).length;

extension PackTree on Pack {
  /// The tree of the Pack (Q468, Q459): its Areas, each with the Notes
  /// filed into it alone and then its Topics with theirs, then the Notes
  /// of no Area; under each Note its photos, each with its Photo Text,
  /// its recordings, each with its Transcript, its Routines and
  /// Reminders and its Frog; under a Session the Tallies it brought from
  /// outside, and under a Tally its own items. A Note shows where its
  /// Area and Topic say; one brought from outside only under the
  /// Sessions that pick it.
  List<PackItem> tree() {
    PackItem noteItem(int i, Set<int> seen) {
      final note = notes[i];
      final children = <PackItem>[
        for (final (j, p) in note.photos.indexed) ...[
          if (p.hasFile)
            PackItem(
              key: PackItemKeys.photo(i, j),
              kind: PackItemKind.photo,
              note: i,
              index: j,
              size: _base64Length(p.size),
            ),
          if (p.text case final text?)
            PackItem(
              key: PackItemKeys.photoText(i, j),
              kind: PackItemKind.photoText,
              note: i,
              index: j,
              size: _utf8Length(text),
            ),
        ],
        for (final (j, a) in note.recordings.indexed) ...[
          if (a.hasFile)
            PackItem(
              key: PackItemKeys.recording(i, j),
              kind: PackItemKind.recording,
              note: i,
              index: j,
              size: _base64Length(a.size),
            ),
          if (a.text case final text?)
            PackItem(
              key: PackItemKeys.transcript(i, j),
              kind: PackItemKind.transcript,
              note: i,
              index: j,
              size: _utf8Length(text),
            ),
        ],
        for (final (j, d) in note.attachments.indexed) ...[
          if (d.hasFile)
            PackItem(
              key: PackItemKeys.file(i, j),
              kind: PackItemKind.file,
              note: i,
              index: j,
              size: _base64Length(d.size),
            ),
          if (d.text case final text?)
            PackItem(
              key: PackItemKeys.fileText(i, j),
              kind: PackItemKind.fileText,
              note: i,
              index: j,
              size: _utf8Length(text),
            ),
        ],
        for (final (j, r) in note.routines.indexed)
          PackItem(
            key: PackItemKeys.routine(i, j),
            kind: r.once ? PackItemKind.reminder : PackItemKind.routine,
            note: i,
            index: j,
            size:
                _utf8Length(jsonEncode(_routineJson(r, withBytes: false))) +
                (r.ring?.own == null ? 0 : _base64Length(r.ring?.size ?? 0)),
          ),
        if (note.frog)
          PackItem(
            key: PackItemKeys.frog(i),
            kind: PackItemKind.frog,
            note: i,
            size: _utf8Length(_frogJson),
          ),
        if (note.session case final session?)
          for (final t in session.pool)
            if (notes[t].outside && !seen.contains(t))
              noteItem(t, {...seen, i}),
      ];
      return PackItem(
        key: PackItemKeys.note(i),
        kind: PackItemKind.note,
        note: i,
        size: _utf8Length(jsonEncode(_noteJson(note, files: false))),
        children: children,
      );
    }

    final shown = [
      for (final (i, n) in notes.indexed)
        if (!n.outside) i,
    ];
    return [
      for (final (a, area) in areas.indexed)
        if (shown.any((i) => notes[i].area == a))
          PackItem(
            key: 'a$a',
            kind: PackItemKind.area,
            children: [
              for (final i in shown)
                if (notes[i].area == a && notes[i].topic == null)
                  noteItem(i, {}),
              for (final (t, _) in area.topics.indexed)
                if (shown.any((i) => notes[i].area == a && notes[i].topic == t))
                  PackItem(
                    key: 'a$a.t$t',
                    kind: PackItemKind.topic,
                    children: [
                      for (final i in shown)
                        if (notes[i].area == a && notes[i].topic == t)
                          noteItem(i, {}),
                    ],
                  ),
            ],
          ),
      for (final i in shown)
        if (notes[i].area == null) noteItem(i, {}),
    ];
  }

  /// How many of its Notes are Logins (obf-1200): exporting it asks
  /// whether their passwords and one-time codes go along while it is
  /// more than 0.
  int get logins => notes.where((n) => n.login != null).length;

  /// The keys of every item that can be ticked: "Tick all".
  Set<String> allKeys() => {
    for (final (i, note) in notes.indexed) ...[
      PackItemKeys.note(i),
      for (final (j, p) in note.photos.indexed) ...[
        if (p.hasFile) PackItemKeys.photo(i, j),
        if (p.text != null) PackItemKeys.photoText(i, j),
      ],
      for (final (j, a) in note.recordings.indexed) ...[
        if (a.hasFile) PackItemKeys.recording(i, j),
        if (a.text != null) PackItemKeys.transcript(i, j),
      ],
      for (final (j, d) in note.attachments.indexed) ...[
        if (d.hasFile) PackItemKeys.file(i, j),
        if (d.text != null) PackItemKeys.fileText(i, j),
      ],
      for (final (j, _) in note.routines.indexed) PackItemKeys.routine(i, j),
      if (note.frog) PackItemKeys.frog(i),
    ],
  };

  /// What is ticked when an export starts (Q468): everything but the
  /// Reminders, the photos, the recordings and the attached files.
  Set<String> exportTicks() => {
    for (final (i, note) in notes.indexed) ...[
      PackItemKeys.note(i),
      for (final (j, p) in note.photos.indexed)
        if (p.text != null) PackItemKeys.photoText(i, j),
      for (final (j, a) in note.recordings.indexed)
        if (a.text != null) PackItemKeys.transcript(i, j),
      for (final (j, d) in note.attachments.indexed)
        if (d.text != null) PackItemKeys.fileText(i, j),
      for (final (j, r) in note.routines.indexed)
        if (!r.once) PackItemKeys.routine(i, j),
      if (note.frog) PackItemKeys.frog(i),
    ],
  };

  /// What is ticked when a Backup is opened to take Notes back from it
  /// (#285): no Note, and everything under each, so a Note ticked comes
  /// back whole, its photos and recordings with it.
  Set<String> backupTicks() => allKeys().difference({
    for (final (i, _) in notes.indexed) PackItemKeys.note(i),
  });

  /// [ticks] with the item [key] ticked [on], as the Session rule says
  /// (Q458): ticking a Session ticks the Tallies of its pool; unticking a
  /// Tally takes it out of the pool of each Session, and a Session left
  /// with none of its pool ticked is unticked too.
  Set<String> tick(Set<String> ticks, String key, bool on) {
    final out = {...ticks};
    final i = _noteOf(key);
    if (on) {
      out.add(key);
      if (i != null) {
        for (final t in notes[i].session?.pool ?? const <int>[]) {
          out.add(PackItemKeys.note(t));
        }
      }
      return out;
    }
    out.remove(key);
    if (i == null) return out;
    for (final (s, note) in notes.indexed) {
      final pool = note.session?.pool;
      if (pool == null || !pool.contains(i)) continue;
      if (!pool.any((t) => out.contains(PackItemKeys.note(t)))) {
        out.remove(PackItemKeys.note(s));
      }
    }
    return out;
  }

  /// The Note whose own item [key] is, `n<i>`; null for anything else.
  int? _noteOf(String key) {
    final match = RegExp(r'^n(\d+)$').firstMatch(key);
    if (match == null) return null;
    final i = int.tryParse(match[1] ?? '');
    return i != null && i < notes.length ? i : null;
  }

  /// How many bytes the Pack has with [ticks] (Q470): each ticked Note
  /// with its ticked items, as [tree] sizes them.
  int size(Set<String> ticks) {
    var total = 0;
    // A Note under two Sessions counts once.
    final counted = <String>{};
    void walk(PackItem item, bool counts) {
      if (item.kind == PackItemKind.note && !counted.add(item.key)) return;
      final ticked = switch (item.kind) {
        PackItemKind.area || PackItemKind.topic => true,
        PackItemKind.note => ticks.contains(item.key),
        _ => counts && ticks.contains(item.key),
      };
      if (ticked) total += item.size;
      for (final child in item.children) {
        walk(child, item.kind == PackItemKind.note ? ticked : counts);
      }
    }

    for (final item in tree()) {
      walk(item, true);
    }
    return total;
  }

  /// The Pack as [ticks] picks from it: the ticked Notes, each with its
  /// ticked items, a file without its text or a text without its file as
  /// ticked; a Session's pool only its ticked Tallies, and a Session with
  /// none left out (the core needs at least one); the Areas and Topics
  /// the Notes kept are filed into, in their order; a Relation "holds"
  /// only when both of its Notes are kept (obf-1363), and so a Relation
  /// of another kind (obf-1390).
  Pack picked(Set<String> ticks) {
    final kept = <int>[
      for (final (i, _) in notes.indexed)
        if (ticks.contains(PackItemKeys.note(i))) i,
    ];
    // A Session with none of its pool ticked goes neither.
    kept.removeWhere(
      (i) =>
          notes[i].session?.pool.any(
            (t) => ticks.contains(PackItemKeys.note(t)),
          ) ==
          false,
    );
    final newIndex = {for (final (n, i) in kept.indexed) i: n};
    final areaIndex = <int, int>{};
    final topicIndex = <(int, int), int>{};
    final areasOut = <({String name, List<String> topics})>[];
    for (final i in kept) {
      final note = notes[i];
      final a = note.area;
      if (a == null) continue;
      final at = areaIndex.putIfAbsent(a, () {
        areasOut.add((name: areas[a].name, topics: []));
        return areasOut.length - 1;
      });
      if (note.topic case final t?) {
        topicIndex.putIfAbsent((a, t), () {
          areasOut[at].topics.add(areas[a].topics[t]);
          return areasOut[at].topics.length - 1;
        });
      }
    }
    final pooled = <int>{
      for (final i in kept)
        for (final t in notes[i].session?.pool ?? const <int>[])
          if (newIndex.containsKey(t)) t,
    };
    PackFile file(PackFile f, bool withFile, bool withText) => PackFile(
      f.hash,
      bytes: withFile ? f.bytes : null,
      hasFile: withFile && f.hasFile,
      size: withFile && f.hasFile ? f.size : 0,
      text: withText ? f.text : null,
      name: f.name,
      mediaType: f.mediaType,
      pages: f.pages,
    );
    return Pack(
      card: card,
      relations: [
        for (final r in relations)
          if ((newIndex[r.from], newIndex[r.to]) case (final f?, final t?))
            PackRelation(f, t),
      ],
      // So does a Relation of another kind (obf-1390).
      wholeRelations: [
        for (final r in wholeRelations)
          if ((newIndex[r.from], newIndex[r.to]) case (final f?, final t?))
            WholeRelation(f, t, r.kind, r.note),
      ],
      areas: [for (final a in areasOut) PackArea(a.name, a.topics)],
      notes: [
        for (final i in kept)
          PackNote(
            area: notes[i].area == null ? null : areaIndex[notes[i].area],
            topic: switch ((notes[i].area, notes[i].topic)) {
              (final a?, final t?) => topicIndex[(a, t)],
              _ => null,
            },
            outside: notes[i].outside && pooled.contains(i),
            text: notes[i].text,
            format: notes[i].format,
            version: notes[i].version,
            sections: notes[i].sections,
            lines: notes[i].lines,
            shopping: notes[i].shopping,
            fields: notes[i].fields,
            bar: notes[i].bar,
            sets: notes[i].sets,
            setCount: notes[i].setCount,
            session: switch (notes[i].session) {
              final s? => PackSession(
                pool: [for (final t in s.pool) ?newIndex[t]],
                count: s.count,
                counts: s.counts,
                rule: s.rule,
              ),
              null => null,
            },
            routines: [
              for (final (j, r) in notes[i].routines.indexed)
                if (ticks.contains(PackItemKeys.routine(i, j))) r,
            ],
            frog: notes[i].frog && ticks.contains(PackItemKeys.frog(i)),
            photos: [
              for (final (j, p) in notes[i].photos.indexed)
                if (file(
                      p,
                      ticks.contains(PackItemKeys.photo(i, j)),
                      ticks.contains(PackItemKeys.photoText(i, j)),
                    )
                    case final f when f.hasFile || f.text != null)
                  f,
            ],
            recordings: [
              for (final (j, a) in notes[i].recordings.indexed)
                if (file(
                      a,
                      ticks.contains(PackItemKeys.recording(i, j)),
                      ticks.contains(PackItemKeys.transcript(i, j)),
                    )
                    case final f when f.hasFile || f.text != null)
                  f,
            ],
            attachments: [
              for (final (j, d) in notes[i].attachments.indexed)
                if (file(
                      d,
                      ticks.contains(PackItemKeys.file(i, j)),
                      ticks.contains(PackItemKeys.fileText(i, j)),
                    )
                    case final f when f.hasFile || f.text != null)
                  f,
            ],
            login: notes[i].login,
            account: notes[i].account,
            whole: notes[i].whole,
            wholeId: notes[i].wholeId,
            partsOrder: notes[i].partsOrder,
            person: notes[i].person,
          ),
      ],
    );
  }
}

// ------------------------------------------------------------ the bytes

const _frogJson = 'true';

/// A Routine or Reminder as the payload holds it, keys sorted: its Ring,
/// with the bytes of a sound of one's own read by [bytesOf] when the
/// Pack holds none yet, or without them with [withBytes] off, to count
/// its size (obf-1259); then its schedule.
Map<String, Object?> _routineJson(
  PackRoutine r, {
  bool withBytes = true,
  Uint8List? Function(String kind, String hash)? bytesOf,
}) => {
  if (r.ring case final ring? when !ring.later)
    'ring': ring.toJson(
      withBytes: withBytes,
      bytesOf: (hash) => bytesOf?.call(ownSoundKind, hash),
    ),
  if (r.schedule.rule case final rule?) 'rule': rule.format(),
  'start': r.schedule.start.toString(),
  'times': r.schedule.times.join(','),
};

/// A Note as the payload holds it, keys sorted; with [files] its photos
/// and recordings with their bytes read by [bytesOf] when the Pack holds
/// none yet.
Map<String, Object?> _noteJson(
  PackNote n, {
  required bool files,
  Uint8List? Function(String kind, String hash)? bytesOf,
}) {
  List<Map<String, Object?>> filesJson(List<PackFile> list, String kind) => [
    for (final f in list)
      {
        if (f.hasFile)
          'bytes': base64.encode(
            f.bytes ??
                bytesOf?.call(kind, f.hash) ??
                (throw StateError('no bytes of $kind ${f.hash}')),
          ),
        'hash': f.hash,
        if (kind == 'file') 'name': f.name,
        if (kind == 'file') 'pages': ?f.pages,
        'text': ?f.text,
        if (kind == 'file') 'type': f.mediaType,
      },
  ];
  return {
    if (n.account case final account?) 'account': account.toJson(),
    'area': ?n.area,
    if (files && n.attachments.isNotEmpty)
      'attachments': filesJson(n.attachments, 'file'),
    if (n.fields.isNotEmpty) 'bar': ?n.bar?.name,
    if (n.fields.isNotEmpty)
      'fields': [
        for (final f in n.fields)
          {
            if (f.check) 'check': true,
            if (f.hidden) 'hidden': true,
            'multiplies': ?f.multiplies,
            'name': f.name,
            'rule': f.rule.name,
            'target': ?f.target,
            'unit': f.unit,
          },
      ],
    'format': n.format,
    if (files && n.frog) 'frog': true,
    if (n.lines case final lines?) ...{
      'lines': [
        for (final l in lines)
          {
            if (l.indent) 'indent': true,
            if (l.reappear case final r?) 'reappear': r.code,
            'text': l.text,
          },
      ],
      'list': n.shopping ? ShoppingKeys.shopping : ChecklistKeys.checklist,
    },
    if (n.login case final login?) 'login': login.toJson(),
    if (files && n.outside) 'outside': true,
    if (files && n.photos.isNotEmpty) 'photos': filesJson(n.photos, 'photo'),
    if (files && n.recordings.isNotEmpty)
      'recordings': filesJson(n.recordings, 'audio'),
    if (files && n.routines.isNotEmpty)
      'routines': [
        for (final r in n.routines) _routineJson(r, bytesOf: bytesOf),
      ],
    if (n.sections.isNotEmpty)
      'sections': [
        for (final s in n.sections)
          {
            'format': s.format,
            'text': s.text,
            if (s.version != TextFormats.version) 'v': s.version,
          },
      ],
    if (n.session case final s?)
      'session': {
        'count': s.count,
        if (s.counts.isNotEmpty)
          'counts': {
            for (final d in s.counts.keys.toList()..sort()) '$d': s.counts[d],
          },
        'pool': s.pool,
        'rule': s.rule.name,
      },
    if (n.fields.isNotEmpty && n.sets) ...{
      'setCount': ?n.setCount,
      'sets': true,
    },
    'text': n.text,
    'topic': ?n.topic,
    if (n.version != TextFormats.version) 'v': n.version,
  };
}

/// The payload of [pack], keys sorted and no spaces; its Relations
/// "holds" as `{"from":<i>,"kind":"oldbrainfix.holds","to":<j>}`, none
/// written while it has none (obf-1363).
String _payload(
  Pack pack,
  Uint8List? Function(String kind, String hash)? bytesOf,
) => jsonEncode({
  'areas': [
    for (final a in pack.areas) {'name': a.name, 'topics': a.topics},
  ],
  'notes': [
    for (final n in pack.notes) _noteJson(n, files: true, bytesOf: bytesOf),
  ],
  'profile': ?pack.card,
  if (pack.relations.isNotEmpty)
    'relations': [
      for (final r in pack.relations)
        {'from': r.from, 'kind': RelationKinds.holds, 'to': r.to},
    ],
});

/// The file of [pack], as it is: signed by [key] when it carries a
/// Profile card, the card [key]'s Device made. The bytes of its files
/// are read with [bytesOf] where the Pack holds none.
Uint8List encodePack(
  Pack pack, {
  SigningKey? key,
  Uint8List? Function(String kind, String hash)? bytesOf,
}) {
  final payload = _payload(pack, bytesOf);
  final sig = switch ((pack.card, key)) {
    (null, _) => null,
    (_, final key?) => key.sign(packBytes(payload)),
    (_, null) => throw ArgumentError('a Pack with a Profile is signed'),
  };
  return utf8.encode(
    jsonEncode({'pack': payload, 'sig': ?sig, 'type': _packType}),
  );
}

/// The JSON object of the file [bytes] when it says it is a Pack, of any
/// format; null for anything else.
Map<String, Object?>? _packJson(List<int> bytes) {
  if (!startsLikeJson(bytes)) return null;
  final Object? json;
  try {
    json = jsonDecode(utf8.decode(bytes));
  } on FormatException {
    return null;
  }
  return json is Map<String, Object?> && json['type'] == _packType
      ? json
      : null;
}

/// Whether the first byte of [bytes] that is no blank opens a JSON
/// object, as a Pack's file does: its first bytes are enough to tell.
bool startsLikeJson(List<int> bytes) {
  for (final b in bytes) {
    if (b == 0x20 || b == 0x09 || b == 0x0a || b == 0x0d) continue;
    return b == 0x7b;
  }
  return false;
}

/// Whether [bytes] are a Pack rather than a Sent Item, a Profile card
/// file or a bundle, in a format this version reads or a later one.
bool looksLikePack(List<int> bytes) => _packJson(bytes) != null;

/// The JSON object of the payload [text]; throws [NotAPack] when it is
/// none.
Map<String, Object?> _payloadJson(String text) {
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    throw const NotAPack();
  }
  if (json is! Map<String, Object?>) throw const NotAPack();
  return json;
}

/// The Profile card the payload [json] carries, or null; throws
/// [NotAPack] when it is no text.
String? _cardOf(Map<String, Object?> json) => switch (json['profile']) {
  null => null,
  final String card => card,
  _ => throw const NotAPack(),
};

/// The Pack the payload [json] holds; throws [NotAPack] when it is none.
Pack _packOf(Map<String, Object?> json) {
  if (json case {
    'areas': final List<Object?> areas,
    'notes': final List<Object?> notes,
  }) {
    final out = Pack(
      areas: [for (final a in areas) _area(a)],
      notes: [for (final n in notes) _note(n)],
      relations: _relations(json, notes.length),
      card: _cardOf(json),
    );
    _check(out);
    return out;
  }
  throw const NotAPack();
}

/// The Relations "holds" of the payload [json] between its [count] Notes
/// (obf-1363), by `from` then `to`, each once; an entry of another kind
/// is left for a later version. Throws [NotAPack] when `relations` is no
/// list, an entry no object, or one of the kind "holds" names no Note of
/// the Pack by `from` or `to`, or the same by both.
List<PackRelation> _relations(Map<String, Object?> json, int count) {
  final pairs = <(int, int)>{};
  for (final r in _optional<List<Object?>>(json, 'relations') ?? const []) {
    if (r is! Map<Object?, Object?>) throw const NotAPack();
    if (r['kind'] != RelationKinds.holds) continue;
    final (from, to) = (r['from'], r['to']);
    if (from is! int || to is! int) throw const NotAPack();
    if (from < 0 || from >= count || to < 0 || to >= count || from == to) {
      throw const NotAPack();
    }
    pairs.add((from, to));
  }
  return _sortedRelations(pairs);
}

/// [pairs] of the indices of two Notes as the Relations "holds" of a
/// Pack, by `from` then `to`.
List<PackRelation> _sortedRelations(Iterable<(int, int)> pairs) {
  final sorted = pairs.toList()
    ..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  return [for (final (from, to) in sorted) PackRelation(from, to)];
}

/// Refuses a Pack whose indices point at nothing, and a Note that is a
/// Login or an Account and a list, a Tally, a Session or the other at
/// once.
void _check(Pack pack) {
  for (final n in pack.notes) {
    if ((n.login != null || n.account != null) &&
        (n.lines != null || n.fields.isNotEmpty || n.session != null)) {
      throw const NotAPack();
    }
    if (n.login != null && n.account != null) throw const NotAPack();
    final a = n.area;
    if (a != null && a >= pack.areas.length) throw const NotAPack();
    final t = n.topic;
    if (t != null && (a == null || t >= pack.areas[a].topics.length)) {
      throw const NotAPack();
    }
    for (final i in n.session?.pool ?? const <int>[]) {
      if (i >= pack.notes.length || pack.notes[i].fields.isEmpty) {
        throw const NotAPack();
      }
    }
    for (final f in n.fields) {
      final m = f.multiplies;
      if (m != null && m >= n.fields.length) throw const NotAPack();
    }
  }
}

PackArea _area(Object? json) {
  if (json case {'name': final String name, 'topics': final List<Object?> t}
      when name.trim().isNotEmpty) {
    return PackArea(name, [
      for (final topic in t)
        if (topic is String && topic.trim().isNotEmpty)
          topic
        else
          throw const NotAPack(),
    ]);
  }
  throw const NotAPack();
}

T? _optional<T>(Map<Object?, Object?> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! T) throw const NotAPack();
  return value as T;
}

int? _index(Map<Object?, Object?> json, String key) {
  final value = _optional<int>(json, key);
  if (value != null && value < 0) throw const NotAPack();
  return value;
}

String _formatOf(Map<Object?, Object?> json) =>
    _optional<String>(json, 'format') ?? TextFormats.plain;

int _versionOf(Map<Object?, Object?> json) {
  final v = _optional<int>(json, 'v') ?? TextFormats.version;
  if (v < 1) throw const NotAPack();
  return v;
}

PackNote _note(Object? json) {
  if (json is! Map<Object?, Object?>) throw const NotAPack();
  final text = json['text'];
  if (text is! String) throw const NotAPack();
  final list = _optional<String>(json, 'list');
  final linesJson = _optional<List<Object?>>(json, 'lines');
  if ((list == null) != (linesJson == null)) throw const NotAPack();
  if (list != null &&
      list != ShoppingKeys.shopping &&
      list != ChecklistKeys.checklist) {
    throw const NotAPack();
  }
  final shopping = list == ShoppingKeys.shopping;
  return PackNote(
    area: _index(json, 'area'),
    topic: _index(json, 'topic'),
    outside: _optional<bool>(json, 'outside') ?? false,
    text: text,
    format: _formatOf(json),
    version: _versionOf(json),
    sections: [
      for (final s in _optional<List<Object?>>(json, 'sections') ?? const [])
        if (s case {'text': final String text})
          PackSection(text, format: _formatOf(s), version: _versionOf(s))
        else
          throw const NotAPack(),
    ],
    lines: linesJson == null
        ? null
        : [
            for (final l in linesJson)
              if (l case {'text': final String text})
                PackLine(
                  text,
                  indent: !shopping && (_optional<bool>(l, 'indent') ?? false),
                  reappear: shopping
                      ? Reappear.read(_optional<String>(l, 'reappear'))
                      : null,
                )
              else
                throw const NotAPack(),
          ],
    shopping: shopping,
    fields: [
      for (final f in _optional<List<Object?>>(json, 'fields') ?? const [])
        _field(f),
    ],
    bar: switch (_optional<String>(json, 'bar')) {
      null => null,
      final bar =>
        TallyPeriod.values.asNameMap()[bar] ?? (throw const NotAPack()),
    },
    sets: _optional<bool>(json, 'sets') ?? false,
    setCount: switch (_optional<int>(json, 'setCount')) {
      final n? when n > 1 && n <= TallyKeys.maxSets => n,
      _ => null,
    },
    session: switch (json['session']) {
      null => null,
      final s => _session(s),
    },
    routines: [
      for (final r in _optional<List<Object?>>(json, 'routines') ?? const [])
        _routine(r),
    ],
    frog: _optional<bool>(json, 'frog') ?? false,
    photos: [
      for (final p in _optional<List<Object?>>(json, 'photos') ?? const [])
        _file(p),
    ],
    recordings: [
      for (final a in _optional<List<Object?>>(json, 'recordings') ?? const [])
        _file(a),
    ],
    attachments: [
      for (final d in _optional<List<Object?>>(json, 'attachments') ?? const [])
        _attached(d),
    ],
    login: switch (json['login']) {
      null => null,
      final login => LoginFields.fromJson(login) ?? (throw const NotAPack()),
    },
    account: switch (json['account']) {
      null => null,
      final account =>
        AccountFields.fromJson(account) ?? (throw const NotAPack()),
    },
  );
}

PackField _field(Object? json) {
  if (json case {'name': final String name, 'rule': final String rule}
      when name.trim().isNotEmpty) {
    final target = _optional<String>(json, 'target');
    if (target != null && decodeTallyNumber(target) == null) {
      throw const NotAPack();
    }
    return PackField(
      name: name,
      unit: _optional<String>(json, 'unit') ?? '',
      rule: TallyRule.values.asNameMap()[rule] ?? (throw const NotAPack()),
      target: target,
      hidden: _optional<bool>(json, 'hidden') ?? false,
      check: _optional<bool>(json, 'check') ?? false,
      multiplies: _index(json, 'multiplies'),
    );
  }
  throw const NotAPack();
}

PackSession _session(Object? json) {
  if (json
      case {
        'count': final int count,
        'pool': final List<Object?> pool,
        'rule': final String rule,
      }
      when pool.isNotEmpty) {
    final counts = <int, int>{};
    for (final MapEntry(:key, :value)
        in (_optional<Map<Object?, Object?>>(json, 'counts') ?? const {})
            .entries) {
      final day = int.tryParse('$key');
      if (day == null || day < 1 || day > 7 || value is! int) {
        throw const NotAPack();
      }
      counts[day] = value;
    }
    for (final c in [count, ...counts.values]) {
      if (c < 1 || c > SessionKeys.maxCount) throw const NotAPack();
    }
    return PackSession(
      pool: [
        for (final i in pool)
          if (i is int && i >= 0) i else throw const NotAPack(),
      ],
      count: count,
      counts: counts,
      rule: SessionRule.values.asNameMap()[rule] ?? (throw const NotAPack()),
    );
  }
  throw const NotAPack();
}

PackRoutine _routine(Object? json) {
  if (json case {'start': final String start, 'times': final String times}) {
    final schedule =
        Routines.scheduleOf({
          RoutineKeys.start: start,
          RoutineKeys.times: times,
          RoutineKeys.rule: _optional<String>(json, 'rule'),
        }) ??
        (throw const NotAPack());
    return PackRoutine(
      schedule,
      ring: switch (json['ring']) {
        null => null,
        final ring => RingCopy.fromJson(ring) ?? (throw const NotAPack()),
      },
    );
  }
  throw const NotAPack();
}

PackFile _file(Object? json) {
  if (json case {'hash': final String hash}
      when RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
    final b = _optional<String>(json, 'bytes');
    final Uint8List? bytes;
    try {
      bytes = b == null ? null : base64.decode(b);
    } on FormatException {
      throw const NotAPack();
    }
    final text = _optional<String>(json, 'text');
    if (bytes == null && text == null) throw const NotAPack();
    return PackFile(
      hash,
      bytes: bytes,
      hasFile: bytes != null,
      size: bytes?.length ?? 0,
      text: text,
    );
  }
  throw const NotAPack();
}

/// [f] with the name, media type and pages of the attached file [a].
PackFile _attachedFile(PackFile f, Attachment a) => PackFile(
  f.hash,
  hasFile: f.hasFile,
  size: f.size,
  text: f.text,
  name: a.name,
  mediaType: a.mediaType,
  pages: a.pages,
);

/// An attached file of a Pack's Note: as [_file], with its name, media
/// type and pages, each read as an attached file's field reads them
/// ([Attachment.read]); a name or type that is there but no string, or
/// pages that are no whole number, make the Pack none.
PackFile _attached(Object? json) {
  final file = _file(json);
  if (json is! Map<Object?, Object?>) throw const NotAPack();
  final pages = _index(json, 'pages');
  return PackFile(
    file.hash,
    bytes: file.bytes,
    hasFile: file.hasFile,
    size: file.size,
    text: file.text,
    name: cleanName(_optional<String>(json, 'name') ?? ''),
    mediaType: cleanType(_optional<String>(json, 'type') ?? ''),
    pages: pages != null && pages <= 1 << 53 ? pages : null,
  );
}

// --------------------------------------------------------------- export

/// What a Pack does with a Note Hidden from AI (#267): one picked for
/// export is [refused], the feedback of everything leaves it [leftOut],
/// a Backup opened here keeps it ([kept]), as it is the user's own.
enum _Hidden { refused, leftOut, kept }

/// How much of an Account a Pack holds (obf-1383): its bank details
/// alone in a Pack that goes out ([details]); in one read here alone, its
/// card and Transactions too, Mine as it was from the person's own Backup
/// ([own]), never Mine from another person's Legacy space ([others]).
enum _Whole { details, own, others }

extension PackExport on Store {
  /// The Pack of everything the tree may offer when exporting from the
  /// Area, Topic or Note [from] (Q468): from a Note, that Note; from a
  /// Topic, its Notes; from an Area, its Notes and its Topics' Notes,
  /// newest capture first; Notes of other people in a Shared Area too
  /// (Q466). Each with what it is (Q455), its photos and recordings with
  /// their texts (Q456, Q457), its Routines and Reminders (Q465) and an
  /// open Frog (Q473); the Tallies its Session picks from that lie
  /// elsewhere after them, marked as brought from outside, with their
  /// own Area and Topic, but for those filed into an Area of [closed]:
  /// the locked Areas not open now, whose Tallies the app does not show.
  /// Only the names of the Areas and Topics go along (Q469). Nothing in
  /// the trash or merged into another Note. Refused when a Note it would
  /// hold is Hidden from AI ([HiddenFromAiRefused], #267). A Login goes
  /// with its username and addresses, its password and one-time code
  /// only with [secrets] (obf-1200), the person's answer to the question
  /// the export asks.
  Pack packOf(
    String from, {
    Set<String> closed = const {},
    bool secrets = false,
  }) {
    final places = Places(this);
    final List<Note> picked;
    if (places.areaById(from) != null || places.topicById(from) != null) {
      picked = _placedIn(from);
    } else {
      final note = Notes(this).byId(from);
      if (note == null || note.isTrashed || note.isMerged) {
        throw ArgumentError.value(from, 'from', 'not an Area, Topic or Note');
      }
      picked = [note];
    }
    return _packOfNotes(
      picked,
      closed,
      hidden: _Hidden.refused,
      secrets: secrets,
    );
  }

  /// The Pack of the Area [areaId] as it is taken over from a Legacy
  /// space (obf-1202, ADR 0066): its Notes and its Topics' Notes and the
  /// Tallies their Sessions pick from elsewhere, as [packOf] lists them,
  /// but with every lock open, those Hidden from AI among them, and each
  /// Login whole, its password and one-time code with it. Each Account
  /// comes with its card and Transactions, and not Mine: it was another
  /// person's (obf-1383). The Pack is read here alone, never written.
  Pack packOfArea(String areaId) {
    if (Places(this).areaById(areaId) == null) {
      throw ArgumentError.value(areaId, 'areaId', 'not an Area');
    }
    return _packOfNotes(
      _placedIn(areaId),
      const {},
      secrets: true,
      whole: _Whole.others,
    );
  }

  /// The Notes filed into the Area or Topic [from]: the Area's own Notes
  /// first, then each Topic's, by name.
  List<Note> _placedIn(String from) {
    final places = Places(this);
    final ids = [
      from,
      if (places.areaById(from) != null)
        for (final t in places.topics(from)) t.id,
    ];
    final all = Notes(this).all();
    return [
      for (final id in ids)
        for (final n in all)
          if (n.place == id) n,
    ];
  }

  /// The Pack of everything the tree may offer for feedback (#214): each
  /// Area in the person's own order, as [areasInOrder] by [shown] lists
  /// them (#280), but those of [closed], with its own Notes and then its
  /// Topics' Notes as [packOf] lists them, then the Notes filed into no
  /// Area, newest capture first; nothing in the trash or merged, and
  /// nothing Hidden from AI (#267), which the user did not pick. A
  /// Login goes without its password and one-time code (obf-1200).
  Pack packOfAll({
    Set<String> closed = const {},
    String Function(Area area)? shown,
  }) {
    final places = Places(this);
    final all = Notes(this).all();
    final ids = [
      for (final area in areasInOrder(shown: shown))
        if (!closed.contains(area.id)) ...[
          area.id,
          for (final t in places.topics(area.id)) t.id,
        ],
    ];
    return _packOfNotes(
      [
        for (final id in ids)
          for (final n in all)
            if (n.place == id) n,
        for (final n in all)
          if (n.place == null) n,
      ],
      closed,
      hidden: _Hidden.leftOut,
    );
  }

  /// The Pack of a Backup opened to take Notes back from it (#285): every
  /// Note this Store holds but those merged into another, those in the
  /// trash among them, each Area in the person's own order by [shown]
  /// with its own Notes and then its Topics' Notes, but those of
  /// [closed], then the Notes filed into no Area, newest capture first,
  /// as [packOfAll] lists them; the Tallies a Session picks from that are
  /// not among them after them, but for those filed into an Area of
  /// [closed]. The files' sizes come from [sizeOf], `photo` or `audio`
  /// and a hash to the size of the bytes held, null for none; without
  /// it, from the blobs here. [trashed] are the indices of the Notes that
  /// lay in the trash, [leftOut] the Areas of [closed] whose Notes stayed
  /// out. A Login comes back whole, its password and one-time code with
  /// it: a Backup holds everything (obf-1200). So does an Account, Mine
  /// as it was, with its card and its Transactions (obf-1383).
  ({Pack pack, Set<int> trashed, Set<String> leftOut}) packOfEverything({
    Set<String> closed = const {},
    String Function(Area area)? shown,
    int? Function(String kind, String hash)? sizeOf,
  }) {
    final places = Places(this);
    final notes = Notes(this);
    final kept = [
      for (final id in entitiesOfType(NoteKeys.typeNote))
        if (notes.byId(id) case final note? when !note.isMerged) note,
    ];
    kept.sort((a, b) {
      final byCapture = b.captured.compareTo(a.captured);
      return byCapture != 0 ? byCapture : a.id.compareTo(b.id);
    });
    final ids = <String>[];
    final leftOut = <String>{};
    for (final area in areasInOrder(shown: shown)) {
      final here = [area.id, for (final t in places.topics(area.id)) t.id];
      if (!closed.contains(area.id)) {
        ids.addAll(here);
      } else if (kept.any((n) => here.contains(n.place))) {
        leftOut.add(area.id);
      }
    }
    final order = <Note>[];
    final pack = _packOfNotes(
      [
        for (final id in ids)
          for (final n in kept)
            if (n.place == id) n,
        for (final n in kept)
          if (n.place == null) n,
      ],
      closed,
      sizeOf: sizeOf,
      seen: order,
      secrets: true,
      whole: _Whole.own,
    );
    return (
      pack: pack,
      trashed: {
        for (final (i, n) in order.indexed)
          if (n.isTrashed) i,
      },
      leftOut: leftOut,
    );
  }

  /// The Pack of [picked], in their order, and the Tallies their Sessions
  /// pick from that are not among them after them, but for those filed
  /// into an Area of [closed]; the files' sizes from [sizeOf] when given.
  /// [seen] gets the Notes in the order the Pack holds them. What is
  /// Hidden from AI goes as [hidden] says; a Login's password and
  /// one-time code only with [secrets]. An Account goes with its bank
  /// details, and a Relation "holds" one Note of it holds to another of
  /// it goes along, each once (obf-1363); a Note left out takes both with
  /// it. Its Mine, card and Transactions go as [whole] says (obf-1383),
  /// and so do a Person as a Person with its fields (obf-1382), the
  /// fields a Note that was a Person once holds unseen, a birthday
  /// Routine's mark and the Relations of every other kind between two of
  /// its Notes (obf-1390), the note of a Relation "holds", each Note's id
  /// and its parts' order (obf-1391).
  Pack _packOfNotes(
    List<Note> picked,
    Set<String> closed, {
    int? Function(String kind, String hash)? sizeOf,
    List<Note>? seen,
    _Hidden hidden = _Hidden.kept,
    bool secrets = false,
    _Whole whole = _Whole.details,
  }) {
    final notes = Notes(this);
    final places = Places(this);
    final marks = hidden == _Hidden.kept
        ? const <String>{}
        : hiddenFromAiMarks();
    List<String> marksOf(String id) =>
        marks.isEmpty ? const [] : hiddenFromAiBy(id, marks);
    bool leftOut(String id) =>
        hidden == _Hidden.leftOut && marksOf(id).isNotEmpty;
    final order = [
      for (final n in picked)
        if (!leftOut(n.id)) n,
    ];
    final sessions = Sessions(this);
    // The Tallies the Sessions pick from that are not among them.
    for (var k = 0; k < order.length; k++) {
      final setup = sessions.setupOf(order[k].id);
      if (setup == null) continue;
      for (final t in sessions.pool(setup)) {
        if (order.any((n) => n.id == t)) continue;
        final tally = notes.byId(t);
        if (tally == null || leftOut(t)) continue;
        final place = tally.place;
        final area = place == null
            ? null
            : places.topicById(place)?.areaId ?? place;
        if (area != null && closed.contains(area)) continue;
        order.add(tally);
      }
    }
    if (hidden == _Hidden.refused) {
      refuseHiddenFromAi(
        {for (final n in order) ...marksOf(n.id)}.toList()..sort(),
      );
    }
    final index = {for (final (i, n) in order.indexed) n.id: i};
    final areas = <String, int>{};
    final areaNames = <({String name, List<String> topics})>[];
    final topics = <String, int>{};
    (int?, int?) placeOf(Note n) {
      final place = n.place;
      if (place == null) return (null, null);
      final topic = places.topicById(place);
      final areaId = topic?.areaId ?? place;
      final area = places.areaById(areaId);
      if (area == null) return (null, null);
      final a = areas.putIfAbsent(areaId, () {
        areaNames.add((name: area.name, topics: []));
        return areaNames.length - 1;
      });
      if (topic == null) return (a, null);
      final t = topics.putIfAbsent(topic.id, () {
        areaNames[a].topics.add(topic.name);
        return areaNames[a].topics.length - 1;
      });
      return (a, t);
    }

    final out = <PackNote>[];
    for (final (i, note) in order.indexed) {
      final (area, topic) = placeOf(note);
      out.add(
        _packNote(
          note,
          area,
          topic,
          i >= picked.length,
          index,
          sizeOf,
          secrets: secrets,
          // Feedback goes to the makers: an Account's bank details stay
          // home, as a Login's secrets do (obf-1363).
          bank: hidden != _Hidden.leftOut,
          whole: whole,
        ),
      );
    }
    final relations = Relations(this);
    final held = <(int, int)>{
      for (final (i, n) in order.indexed)
        for (final r in relations.heldBy(n.id))
          if (r.kind == RelationKinds.holds)
            if (index[r.target] case final to? when to != i) (i, to),
    };
    // A Note taken back or taken over brings its Relations of every other
    // kind to the Notes that come with it (obf-1390), and the note of a
    // Relation "holds" (obf-1391).
    final wholeRelations = [
      if (whole != _Whole.details)
        for (final (i, n) in order.indexed)
          for (final r in relations.heldBy(n.id))
            if (r.kind != RelationKinds.holds || r.note.isNotEmpty)
              if (index[r.target] case final to? when to != i)
                WholeRelation(i, to, r.kind, r.note),
    ];
    seen?.addAll(order);
    return Pack(
      areas: [for (final a in areaNames) PackArea(a.name, a.topics)],
      notes: out,
      relations: _sortedRelations(held),
      wholeRelations: wholeRelations,
    );
  }

  /// The Note [note] as a Pack carries it, filed into the Pack's Area
  /// [area] and Topic [topic], its Session's pool by [index], the sizes
  /// of its files from [sizeOf] when given; a Login's password and
  /// one-time code only with [secrets]; an Account's bank details with
  /// [bank], its Mine, card, Transactions and import columns as [whole]
  /// says, and a Person's fields, those a Note that was a Person once
  /// holds, a birthday Routine's mark, the Note's id and its parts' order
  /// with any [whole] but [_Whole.details].
  PackNote _packNote(
    Note note,
    int? area,
    int? topic,
    bool outside,
    Map<String, int> index,
    int? Function(String kind, String hash)? sizeOf, {
    required bool secrets,
    required bool bank,
    required _Whole whole,
  }) {
    final id = note.id;
    final kind = NoteKinds(this).of(id);
    final setup = kind == NoteKind.session ? Sessions(this).setupOf(id) : null;
    final tally = kind == NoteKind.tally ? Tallies(this).byNote(id) : null;
    final fields = tally?.fields ?? const <TallyField>[];
    final fieldIndex = {for (final (i, f) in fields.indexed) f.id: i};
    PackFile file(String kind, String hash, String? text) {
      final size = sizeOf == null
          ? blob(kind, hash)?.length
          : sizeOf(kind, hash);
      return PackFile(hash, hasFile: size != null, size: size ?? 0, text: text);
    }

    final routines = Routines(this).ofNote(id)
      ..sort((a, b) => a.id.compareTo(b.id));
    final account = bank && kind == NoteKind.account
        ? AccountNotes(this).byNote(id)
        : null;
    return PackNote(
      area: area,
      topic: topic,
      outside: outside,
      text: _baked(note.text, note.textEditable, note.boxes),
      format: note.textFormat,
      version: note.textVersion,
      sections: [
        for (final s in Notes(this).sections(id))
          if (s.text.trim().isNotEmpty)
            PackSection(
              _baked(s.text, s.textEditable, s.boxes),
              format: s.textFormat,
              version: s.textVersion,
            ),
      ],
      lines: switch (kind) {
        NoteKind.checklist => [
          for (final l in Checklists(this).byNote(id)?.lines ?? const <Line>[])
            PackLine(l.text, indent: l.inGroup),
        ],
        NoteKind.shoppingList => [
          for (final l
              in ShoppingLists(this).byNote(id, _utc)?.lines ??
                  const <ShoppingLine>[])
            PackLine(l.text, reappear: l.reappear),
        ],
        _ => null,
      },
      shopping: kind == NoteKind.shoppingList,
      fields: [
        for (final f in fields)
          PackField(
            name: f.name,
            unit: f.unit,
            rule: f.rule,
            target: switch (f.target) {
              final target? => encodeTallyNumber(target),
              null => null,
            },
            hidden: f.hidden,
            check: f.check,
            multiplies: f.multiplies == null ? null : fieldIndex[f.multiplies],
          ),
      ],
      bar: switch (tally?.bar) {
        null || TallyPeriod.day => null,
        final bar => bar,
      },
      sets: tally?.countsInSets ?? false,
      setCount: switch (tally?.sets) {
        final n? when n > 1 => n,
        _ => null,
      },
      session: setup == null
          ? null
          : PackSession(
              pool: [for (final t in Sessions(this).pool(setup)) ?index[t]],
              count: setup.count,
              counts: setup.counts,
              rule: setup.rule,
            ),
      routines: [
        for (final r in routines)
          PackRoutine(
            r.schedule,
            ring: RingCopy.of(
              r,
              size: switch (r.ownSound) {
                final own? => switch (file(ownSoundKind, own.hash, null)) {
                  final f when f.hasFile => f.size,
                  _ => null,
                },
                null => null,
              },
            ),
            // The mark that ties a birthday Routine to its birthday, on
            // the two ways that bring a Note back whole (obf-1390).
            birthday: whole == _Whole.details
                ? null
                : current(r.id, RoutineKeys.birthday),
          ),
      ],
      frog: Frogs(this).ofNote(id).any((f) => !f.isDone),
      photos: [
        for (final hash in [...note.photos, ...note.removedPhotos])
          file('photo', hash, note.photoTexts[hash]),
      ],
      recordings: [
        for (final hash in [...note.recordings, ...note.removedRecordings])
          file('audio', hash, note.transcripts[hash]),
      ],
      attachments: [
        for (final a in [...note.attachments, ...note.removedAttachments])
          _attachedFile(file('file', a.hash, note.attachmentTexts[a.hash]), a),
      ],
      login: switch (kind == NoteKind.login ? Logins(this).byNote(id) : null) {
        final login? => LoginFields.of(login, secrets: secrets),
        null => null,
      },
      account: account == null ? null : AccountFields.of(account),
      whole: switch (account) {
        final a? when whole != _Whole.details => AccountWhole(
          mine: whole == _Whole.own && a.isMine,
          card: a.card,
          transactions: AccountNotes(this).transactions(id),
          // The removed ones as removed, and the columns its statements
          // are imported by (obf-1391).
          removed: [
            for (final t in AccountNotes(this).removedTransactions(id))
              (t, current(t.id, TransactionKeys.trashed) ?? ''),
          ],
          columns: AccountStatements(this).importColumns(id),
        ),
        _ => null,
      },
      // A Person's fields, and those a Note that was a Person once holds
      // unseen (obf-1390).
      person: whole == _Whole.details
          ? null
          : PersonWhole.of(this, id, isPerson: kind == NoteKind.person),
      // Its id and its parts' order, by which "Add" points app links and
      // the order at the copies (obf-1391).
      wholeId: whole == _Whole.details ? null : id,
      partsOrder: whole == _Whole.details
          ? const []
          : Relations(this).partsOrderOf(id),
    );
  }

  /// The file of [pack] as [ticks] picks from it ([PackTree.picked]):
  /// with [addProfile] it carries the own Profile card and is signed by
  /// this Device (Q462). Throws a [StateError] when [addProfile] is
  /// asked before the own Profile can make a card.
  Uint8List writePack(
    Pack pack,
    Set<String> ticks, {
    bool addProfile = false,
  }) => packWrite(pack, ticks, addProfile: addProfile).encode();

  /// [writePack] as far as it needs this Store: what it writes, to be
  /// written with [PackWrite.encode] off this isolate.
  PackWrite packWrite(Pack pack, Set<String> ticks, {bool addProfile = false}) {
    final picked = pack.picked(ticks);
    final card = addProfile
        ? (profileCardText() ?? (throw StateError('no own Profile card')))
        : null;
    return PackWrite._(
      Pack(
        areas: picked.areas,
        notes: picked.notes,
        relations: picked.relations,
        card: card,
      ),
      card == null ? null : signingKey,
      blobs,
    );
  }
}

/// A Pack to write, with what it needs of a Store: its key and the
/// photos, recordings, attached files and sounds of one's own its files
/// are read from. It can be sent to another isolate, which writes it
/// there.
class PackWrite {
  final Pack _pack;
  final SigningKey? _key;
  final ({Blobs photos, Blobs audio, Blobs files, Blobs sounds}) _blobs;

  const PackWrite._(this._pack, this._key, this._blobs);

  /// The file of the Pack ([encodePack]).
  Uint8List encode() => encodePack(
    _pack,
    key: _key,
    // A Pack's files are photos, recordings and attached files, and the
    // sounds of one's own of its Rings (obf-1259).
    bytesOf: (kind, hash) => switch (kind) {
      'photo' => _blobs.photos,
      'audio' => _blobs.audio,
      ownSoundKind => _blobs.sounds,
      _ => _blobs.files,
    }.get(hash),
  );
}

/// The wall clock a Shopping List is read on for a Pack: UTC, the same
/// on every Device and in both cores; it decides only the order of its
/// Lines, which all arrive open.
DateTime _utc(DateTime utc) => utc;

/// [text] with each of its [boxes] in the glyph of its current state, as
/// a Sent Item carries it (ADR 0035); a text this version may not change
/// as it is.
String _baked(String text, bool editable, List<ShownBox> boxes) => editable
    ? TextBoxes.baked(text, {for (final b in boxes) b.id: ?b.last})
    : text;

// --------------------------------------------------------------- import

/// A Pack opened here: what it holds and who it is from.
class OpenedPack {
  final Pack pack;

  /// The sender's Profile as the Pack's card carries it, sanitised, with
  /// the picture made again and the user's Override; null for a Pack
  /// without a Profile, or one the user made.
  final Profile? from;

  /// Whether the sender's Profile is kept here, bound to the key that
  /// signed the Pack.
  final bool fromKept;

  const OpenedPack({required this.pack, this.from, this.fromKept = false});
}

/// What adding a Pack made.
class PackAdded {
  /// The new Areas, in the order they were made.
  final List<String> areas;

  /// How many Notes were made.
  final int notes;

  const PackAdded(this.areas, this.notes);
}

/// A Pack's file checked as far as no Store is needed ([checkPack]),
/// its Areas and Notes not read yet ([readPack]).
class CheckedPack {
  /// The payload, as it was signed.
  final String payload;

  /// The sender's Profile card the Pack carries, its signature holding
  /// over the payload; null for a Pack without one.
  final CheckedProfileCard? card;

  const CheckedPack._(this.payload, this.card);
}

/// Checks the Pack [bytes] (a file opened with the app) as far as no
/// Store is needed, before any Area or Note is read (ADR 0043): its
/// format, and the card it carries with the signature over its payload.
/// Throws [PackNeedsUpdate] for one of a later format, and [NotAPack]
/// for a file that is none, damaged, or whose signature does not hold
/// over what it holds.
CheckedPack checkPack(List<int> bytes) {
  final json = _packJson(bytes);
  if (json == null) throw const NotAPack();
  // `1.0 == 1` in Dart: only the whole number 1 is version 1.
  final format = json['format'];
  if (json.containsKey('format') && !(format is int && format == 1)) {
    throw const PackNeedsUpdate();
  }
  final payload = json['pack'];
  final sig = json['sig'];
  if (payload is! String || (sig != null && sig is! String)) {
    throw const NotAPack();
  }
  final card = _cardOf(_payloadJson(payload));
  if ((card == null) != (sig == null)) throw const NotAPack();
  if (card == null) return CheckedPack._(payload, null);
  final checked = checkProfileCard(card);
  if (checked == null ||
      !verifySignature(
        checked.key.publicKey,
        packBytes(payload),
        sig as String,
      )) {
    throw const NotAPack();
  }
  return CheckedPack._(payload, checked);
}

/// The Areas and Notes of the Pack [checked]; throws [NotAPack] when
/// they are none.
Pack readPack(CheckedPack checked) => _packOf(_payloadJson(checked.payload));

extension PackImport on Store {
  /// Opens the Pack [bytes] (a file opened with the app): checks it and
  /// says who it is from. Throws [PackNeedsUpdate] for one of a later
  /// format, [NotAPack] for a file that is none, damaged, or whose
  /// signature does not hold over what it holds or carries a Profile not
  /// bound to the key that signed it, and [PackFromBlocked] for one
  /// carrying the Profile of a blocked person, or made by a Device of
  /// theirs (Q471). Nothing is kept. The card and the signature are
  /// checked, and a blocked sender refused, before any Area or Note is
  /// read (ADR 0043); [checkPack] and [readPack] can run off this
  /// isolate.
  OpenedPack openPack(List<int> bytes) {
    final checked = checkPack(bytes);
    refuseBlockedSender(checked);
    return openedPack(checked, readPack(checked));
  }

  /// Throws [PackFromBlocked] when the Pack [checked] carries the Profile
  /// of a blocked person, or was made by a Device of theirs (Q471).
  void refuseBlockedSender(CheckedPack checked) {
    final card = checked.card;
    if (card != null &&
        (isBlocked(card.id) || blockedDevices().contains(card.key.device))) {
      throw const PackFromBlocked();
    }
  }

  /// The Pack [checked], its Areas and Notes [pack], opened here: who it
  /// is from. Throws [NotAPack] when it carries a Profile not bound to
  /// the key that signed it.
  OpenedPack openedPack(CheckedPack checked, Pack pack) {
    final card = checked.card;
    if (card == null || isOwnPerson(card.id)) return OpenedPack(pack: pack);
    final sender = sentItemProfile(card.profile.toJson(), card.key.publicKey);
    if (sender == null) throw const NotAPack();
    return OpenedPack(pack: pack, from: sender.profile, fromKept: sender.kept);
  }

  /// "Add" on the Pack [opened] with [ticks] (Q459): the ticked Notes,
  /// as [PackTree.picked] picks them, as new Notes of this Device's,
  /// captured now, in new private Areas and Topics, never in an Area
  /// there already (Q460, Q461): each of the Pack's Areas becomes a new
  /// Area of its name, or of its name with ` (<suffix>)` when an Area has
  /// it, ` (<suffix> 2)` and so on when that is taken too; a Note of no
  /// Area lands in a new Area named [noArea] by the same rule. Routines
  /// start today by [wallClock], their times and rules as they are
  /// (Q464), but one whose rule takes its day from its start on its next
  /// day from today on (obf-1396); a Reminder keeps its day and time, and
  /// one already past is left out (Q465). An open Frog is a new Frog. An
  /// Account arrives with its bank details and not Mine, and each Relation
  /// "holds" between two of the Notes made (obf-1363). A Pack read from a
  /// Backup or a Legacy space brings more (obf-1390, obf-1391): a birthday
  /// Routine with its mark, the Relations of every kind between two of the
  /// Notes made, a Relation "holds" with its note, and the app links in
  /// the Notes' texts and the order of their parts pointing at the copies.
  /// Without [claim], each Note keeps a "From …" badge ([PackKeys.from],
  /// Q463), when the Pack says who it is from. All of it is written in one
  /// batch.
  PackAdded addPack(
    OpenedPack opened,
    Set<String> ticks, {
    required bool claim,
    required WallClock wallClock,
    required String suffix,
    required String noArea,
  }) {
    final pack = opened.pack.picked(ticks);
    if (pack.notes.isEmpty) return const PackAdded([], 0);
    final now = clock().toUtc();
    final today = Day.today(now, wallClock);
    final wall = wallClock(now);
    final from = opened.from;
    final badge = claim || from == null
        ? null
        : jsonEncode({'id': from.id, 'name': from.name});
    // The bytes are kept before the log names them.
    final hashes = [
      for (final n in pack.notes)
        (
          photos: [
            for (final p in n.photos)
              switch (p.bytes) {
                final bytes? => putPhoto(bytes),
                null => p.hash,
              },
          ],
          recordings: [
            for (final a in n.recordings)
              switch (a.bytes) {
                final bytes? => putAudio(bytes),
                null => a.hash,
              },
          ],
          attachments: [
            for (final d in n.attachments)
              switch (d.bytes) {
                final bytes? => putFile(bytes),
                null => d.hash,
              },
          ],
        ),
    ];
    return batch(() {
      final taken = {for (final a in Places(this).areas()) a.name};
      String area(String name) {
        final named = _landing(name.trim(), suffix, taken);
        taken.add(named);
        final id = 'area:${Store.newId()}';
        append(id, PlaceKeys.type, PlaceKeys.typeArea);
        append(id, PlaceKeys.name, named);
        return id;
      }

      String topic(String areaId, String name) {
        final id = 'topic:${Store.newId()}';
        append(id, PlaceKeys.type, PlaceKeys.typeTopic);
        append(id, PlaceKeys.area, areaId);
        append(id, PlaceKeys.name, name.trim());
        return id;
      }

      final made = <String>[];
      final areaIds = <String>[];
      for (final a in pack.areas) {
        areaIds.add(area(a.name));
        made.add(areaIds.last);
      }
      final topicIds = [
        for (final (a, pa) in pack.areas.indexed)
          [for (final t in pa.topics) topic(areaIds[a], t)],
      ];
      // The Area for the Notes the Pack files nowhere, made before the
      // Notes as soon as one is unfiled.
      String? none;
      String unfiled() {
        if (none case final id?) return id;
        final id = area(noArea);
        made.add(id);
        return none = id;
      }

      if (pack.notes.any((n) => n.area == null)) unfiled();
      // From a Backup or a Legacy space the new Notes' ids are made first,
      // so that an app link to a Note that comes along points at its copy
      // (obf-1391); a Note that stays behind is linked as it was.
      final early = pack.notes.any((n) => n.wholeId != null);
      final noteIds = <String>[];
      final copies = <String, String>{};
      if (early) {
        for (final n in pack.notes) {
          final id = 'note:${Store.newId()}';
          noteIds.add(id);
          if (n.wholeId case final old?) copies[old] = id;
        }
      }
      for (final (i, n) in pack.notes.indexed) {
        final id = early ? noteIds[i] : 'note:${Store.newId()}';
        if (!early) noteIds.add(id);
        final place = switch ((n.area, n.topic)) {
          (final a?, final t?) => topicIds[a][t],
          (final a?, null) => areaIds[a],
          _ => unfiled(),
        };
        _writeNote(id, n, place, now, badge, hashes[i], copies: copies);
        for (final r in n.routines) {
          final s = r.schedule;
          if (s.once && _past(s, today, wall)) continue;
          // A birthday Routine rings on its birthday, from this year as a
          // birthday written now makes it (obf-1390, ADR 0076), not from
          // today.
          final birthday = Birthday.parse(r.birthday);
          final schedule = s.once
              ? s
              : birthday != null
              ? PersonNotes.birthdaySchedule(birthday, now.year, times: s.times)
              : _from(s, today);
          _writeRoutine(id, schedule, r.ring, birthday: r.birthday);
        }
        if (n.frog) {
          final frog = '${FrogKeys.prefix}${Store.newId()}';
          append(frog, FrogKeys.type, FrogKeys.typeFrog);
          append(frog, FrogKeys.note, id);
        }
      }
      // The pools name the Notes made, so they come last.
      for (final (i, n) in pack.notes.indexed) {
        final s = n.session;
        if (s == null) continue;
        final id = noteIds[i];
        append(
          id,
          SessionKeys.pool,
          [for (final t in s.pool) noteIds[t]].join(','),
        );
        append(id, SessionKeys.count, '${s.count}');
        for (final d in s.counts.keys.toList()..sort()) {
          append(id, SessionKeys.countOn(d), '${s.counts[d]}');
        }
        append(id, SessionKeys.rule, s.rule.name);
      }
      // So do the Relations "holds" (obf-1363), each between the two
      // Notes made; one past a Note's most is left out. From a Backup or a
      // Legacy space each comes with its note (obf-1391), the first one
      // there when its Note held two, but for one too long for a note.
      final holdsNotes = <(int, int), String>{};
      for (final r in pack.wholeRelations) {
        if (r.kind != RelationKinds.holds ||
            utf8.encode(r.note).length > RelationKeys.maxNoteBytes) {
          continue;
        }
        holdsNotes.putIfAbsent((r.from, r.to), () => r.note);
      }
      final relations = Relations(this);
      for (final r in pack.relations) {
        final (from, to) = (noteIds[r.from], noteIds[r.to]);
        if (!relations.mayRelate(from, to)) continue;
        relations.relate(
          from,
          to,
          RelationKinds.holds,
          note: holdsNotes[(r.from, r.to)] ?? '',
        );
      }
      // Then, from a Backup or a Legacy space alone, the Relations of
      // every other kind (obf-1390), each as it was; one this Device would
      // not make, past a Note's most or twice, is left out.
      for (final r in pack.wholeRelations) {
        final (from, to) = (noteIds[r.from], noteIds[r.to]);
        if (r.kind == RelationKinds.holds ||
            !RelationKinds.isName(r.kind) ||
            utf8.encode(r.note).length > RelationKeys.maxNoteBytes ||
            !relations.mayRelate(from, to) ||
            relations
                .heldBy(from)
                .any((h) => h.target == to && h.kind == r.kind)) {
          continue;
        }
        relations.relate(from, to, r.kind, note: r.note);
      }
      // Last, on the same two ways, the order of each Note's parts, the
      // Notes it names that came along by their copies; those that stayed
      // behind are left out (obf-1391).
      for (final (i, n) in pack.notes.indexed) {
        final order = [for (final old in n.partsOrder) ?copies[old]];
        if (order.isEmpty) continue;
        append(noteIds[i], RelationKeys.partsOrder, order.join(','));
      }
      return PackAdded(made, pack.notes.length);
    });
  }

  /// Writes the Note [id] as [n] is, filed into [place], captured [now],
  /// with its Sections, files, Lines and fields; with [badge] as its
  /// "From …"; an app link in its text and its Sections' to a Note of
  /// [copies] pointing at its copy (obf-1391).
  void _writeNote(
    String id,
    PackNote n,
    String place,
    DateTime now,
    String? badge,
    ({List<String> photos, List<String> recordings, List<String> attachments})
    hashes, {
    Map<String, String> copies = const {},
  }) {
    append(id, NoteKeys.type, NoteKeys.typeNote);
    append(id, NoteKeys.captured, now.toIso8601String());
    final linked = _relinked(n.text, n.format, n.version, copies);
    append(
      id,
      NoteKeys.text,
      StoredText.of(n.format, linked, n.version).encode(),
    );
    append(id, NoteKeys.place, place);
    if (badge != null) append(id, PackKeys.from, badge);
    for (final (j, s) in n.sections.indexed) {
      // Captured with the Note, in their order.
      final section = 'section:${Store.newId()}';
      append(section, SectionKeys.type, SectionKeys.typeSection);
      append(section, SectionKeys.note, id);
      append(
        section,
        SectionKeys.captured,
        now.add(Duration(microseconds: j + 1)).toIso8601String(),
      );
      final sectionText = _relinked(s.text, s.format, s.version, copies);
      append(
        section,
        SectionKeys.text,
        StoredText.of(s.format, sectionText, s.version).encode(),
      );
    }
    for (final (j, p) in n.photos.indexed) {
      final hash = hashes.photos[j];
      append(id, NoteKeys.photo(hash), p.hasFile ? NoteKeys.photoAdded : null);
      if (p.text case final text?) append(id, NoteKeys.ocr(hash), text);
    }
    for (final (j, a) in n.recordings.indexed) {
      final hash = hashes.recordings[j];
      append(id, NoteKeys.audio(hash), a.hasFile ? NoteKeys.audioAdded : null);
      if (a.text case final text?) append(id, NoteKeys.transcript(hash), text);
    }
    for (final (j, d) in n.attachments.indexed) {
      final hash = hashes.attachments[j];
      final value = d.hasFile
          ? Attachment(
              hash: hash,
              name: d.name,
              mediaType: d.mediaType,
              size: d.size,
              pages: d.pages,
              computer: FileTexts.computerReads(
                FileTexts.kindOf(d.name, d.mediaType),
                d.size,
                d.pages,
              ),
            ).value
          : null;
      append(id, NoteKeys.file(hash), value);
      if (d.text case final text?) append(id, NoteKeys.fileText(hash), text);
    }
    n.login?.writeTo(this, id);
    n.account?.writeTo(this, id, whole: n.whole);
    n.person?.writeTo(this, id);
    if (n.lines case final lines?) {
      final making = Store.newId();
      append(
        id,
        ChecklistKeys.kind,
        n.shopping ? ShoppingKeys.kindOf(making) : ChecklistKeys.kindOf(making),
      );
      var key = '';
      for (final (j, l) in lines.indexed) {
        key = LineOrder.after(key);
        final line = writeLine(
          this,
          id,
          making,
          text: l.text,
          order: key,
          indent: !n.shopping && l.indent && j > 0,
        );
        if (n.shopping) {
          append(
            line,
            ShoppingKeys.reappear,
            (l.reappear ?? Reappear.fallback).code,
          );
        }
      }
    }
    final fieldIds = [for (final _ in n.fields) Store.newId()];
    for (final (j, f) in n.fields.indexed) {
      final field = fieldIds[j];
      append(id, TallyKeys.field(field, TallyKeys.name), f.name.trim());
      append(id, TallyKeys.field(field, TallyKeys.unit), f.unit.trim());
      append(id, TallyKeys.field(field, TallyKeys.rule), f.rule.name);
      if (f.target case final t?) {
        append(id, TallyKeys.field(field, TallyKeys.target), t);
      }
      if (f.hidden) {
        append(id, TallyKeys.field(field, TallyKeys.hidden), 'true');
      }
      if (f.check) {
        append(id, TallyKeys.field(field, TallyKeys.kind), TallyKeys.kindCheck);
      }
    }
    for (final (j, f) in n.fields.indexed) {
      final m = f.multiplies;
      if (m == null || m == j) continue;
      append(
        id,
        TallyKeys.field(fieldIds[j], TallyKeys.multiplies),
        fieldIds[m],
      );
    }
    if (n.fields.isNotEmpty) {
      if (n.bar case final bar?) append(id, TallyKeys.bar, bar.name);
      if (n.sets) append(id, TallyKeys.sets, 'true');
      if (n.sets && n.setCount != null) {
        append(id, TallyKeys.setCount, '${n.setCount}');
      }
    }
  }

  /// [text] in [format] of [version] with every app link to a Note of
  /// [copies] pointing at that Note's copy (obf-1391), as Grooming points
  /// them ([Grooming.relinked]): only in a formatted text this version
  /// may change, as only there a link is one.
  static String _relinked(
    String text,
    String format,
    int version,
    Map<String, String> copies,
  ) {
    if (copies.isEmpty ||
        format != TextFormats.markdown ||
        !StoredText.of(format, text, version).editable) {
      return text;
    }
    return Grooming.relinkedBy(text, (id) => copies[id]);
  }

  /// Writes a Routine or Reminder of the Note [noteId] on [schedule],
  /// with [ring] when it has one (obf-1259), and last the [birthday] it
  /// follows when it is a birthday Routine (obf-1390).
  void _writeRoutine(
    String noteId,
    Schedule schedule,
    RingCopy? ring, {
    String? birthday,
  }) {
    final id = 'routine:${Store.newId()}';
    append(id, RoutineKeys.type, RoutineKeys.typeRoutine);
    append(id, RoutineKeys.note, noteId);
    append(id, RoutineKeys.start, schedule.start.toString());
    append(id, RoutineKeys.times, schedule.times.join(','));
    if (schedule.rule case final rule?) {
      append(id, RoutineKeys.rule, rule.format());
    }
    if (ring != null) writeRingCopy(this, id, ring);
    if (birthday != null) append(id, RoutineKeys.birthday, birthday);
  }

  /// The "From …" badge of the Note [noteId] (Q463): the sender's
  /// Profile id and the name it shows with, the user's Override or the
  /// name kept here when their Profile is kept, else the name the Pack
  /// carried; null when it has none, or it was removed. Only what the
  /// user's own Devices wrote counts ([currentByOwn], Q554 (a)): another
  /// person's Device in a Shared Area can neither set nor change it.
  ({String id, String name})? packFrom(String noteId) =>
      _packFromOf(currentByOwn(noteId, PackKeys.from));

  /// [packFrom] of each of the Notes [noteIds] that has the badge, read
  /// in one query however many there are (obf-1069): from what the
  /// user's own Devices wrote alone, as there.
  Map<String, ({String id, String name})> packFromsOf(
    Iterable<String> noteIds,
  ) {
    final logged = loggedFieldsOf(noteIds, const {PackKeys.from});
    final own = <String, bool>{};
    return {
      for (final MapEntry(key: id, value: entries) in logged.entries)
        id: ?_packFromOf(latestByOwn(entries, PackKeys.from, own)),
    };
  }

  /// The badge the stored value [raw] of a Note's `from` makes, as
  /// [packFrom] shows it.
  ({String id, String name})? _packFromOf(String? raw) {
    try {
      if (jsonDecode(raw ?? '') case {
        'id': final String id,
        'name': final String name,
      }) {
        final kept = keptPeople.any((p) => resolvePerson(p.id) == id);
        return (id: id, name: kept ? personShown(id).name : name);
      }
    } on FormatException {
      // None.
    }
    return null;
  }

  /// Removes the "From …" badge of the Note [noteId].
  void removePackFrom(String noteId) {
    if (currentByOwn(noteId, PackKeys.from) == null) return;
    if (!mayChange(noteId)) throw StateError('may not change $noteId');
    append(noteId, PackKeys.from, null);
  }

  /// Brings back the "From …" badge of the Note [noteId] that
  /// [removePackFrom] took away, as the user's own Devices last wrote it
  /// (#268). Nothing while it shows, or when it never had one.
  void restorePackFrom(String noteId) {
    if (currentByOwn(noteId, PackKeys.from) != null) return;
    final own = <String, bool>{};
    final written = [
      for (final e in loggedHistory(noteId))
        if (e.field == PackKeys.from && e.value != null)
          if (own.putIfAbsent(e.device, () => writtenByOwn(e.device))) e,
    ];
    if (written.isEmpty) return;
    if (!mayChange(noteId)) throw StateError('may not change $noteId');
    final last = written.reduce((a, b) => Store.latestWins(a, b) > 0 ? a : b);
    append(noteId, PackKeys.from, last.value);
  }
}

/// [name], or with ` (<suffix>)` after it when [taken] holds it, or the
/// first of ` (<suffix> 2)`, ` (<suffix> 3)` and on that is free.
String _landing(String name, String suffix, Set<String> taken) {
  if (!taken.contains(name)) return name;
  final first = '$name ($suffix)';
  if (!taken.contains(first)) return first;
  for (var n = 2; ; n++) {
    final candidate = '$name ($suffix $n)';
    if (!taken.contains(candidate)) return candidate;
  }
}

/// Whether the Reminder [s] is past on [today] at the wall clock [wall]:
/// on a day before, or today at a time before this minute.
bool _past(Schedule s, Day today, DateTime wall) {
  if (s.start < today) return true;
  if (today < s.start) return false;
  final time = s.times.isEmpty ? null : s.times.first;
  if (time == null) return false;
  return time.hour * 60 + time.minute < wall.hour * 60 + wall.minute;
}

/// The Routine [s] starting on [today] (Q464), its times and rule kept.
/// A rule that takes its day from its start, weekly naming no weekday or
/// monthly or yearly naming no day, starts on the first day from [today]
/// on that it fell on, so it keeps its weekday or its day of the month or
/// the year (obf-1396): the rule read every period, without its COUNT and
/// UNTIL, as the Schedule reads it, so a 29 February starts on the next
/// one and a 31st on the next month that has it. One that falls on no day
/// within [Schedule.lookAheadYears] starts on [today].
Schedule _from(Schedule s, Day today) {
  final rule = s.rule;
  var start = today;
  if (rule != null &&
      rule.frequency != Frequency.daily &&
      rule.byDay.isEmpty &&
      rule.byMonthDay.isEmpty) {
    final open = Schedule(
      start: s.start,
      rule: Recurrence(frequency: rule.frequency, byMonth: rule.byMonth),
    );
    start = open.next(today, 1).firstOrNull?.day ?? today;
  }
  return Schedule(start: start, times: s.times, rule: rule);
}
