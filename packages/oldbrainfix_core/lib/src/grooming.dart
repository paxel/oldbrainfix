import 'dart:convert';

import 'app_link.dart';
import 'backlinks.dart';
import 'checklists.dart';
import 'frogs.dart';
import 'imports.dart';
import 'logins.dart';
import 'notes.dart';
import 'places.dart';
import 'profiles.dart';
import 'routines.dart';
import 'schedule.dart';
import 'sessions.dart';
import 'shared_areas.dart';
import 'shopping_lists.dart';
import 'store.dart';
import 'tallies.dart';
import 'text_format.dart';

/// Why a Note is offered to the Trash as junk (obf-1209, ADR 0067).
enum JunkKind {
  /// It holds nothing: no text, recording, photo, file, Reminder or
  /// Line.
  empty,

  /// A Checklist whose every Line is checked.
  allChecked,
}

/// What Grooming found (obf-1209, ADR 0067): a group the place Grooming
/// shows with the Notes it is about, a proposal, Do it and Later. Each
/// kind of finding is a subclass; obf-1210 adds its own beside these.
sealed class GroomingGroup {
  const GroomingGroup();
}

/// Notes of the same content in different places: Do it keeps [keep]
/// and moves the others to the Trash ([Grooming.keepDuplicate]).
final class Duplicates extends GroomingGroup {
  /// The Note Do it keeps: one in a locked Area first, then the oldest.
  final String keep;

  /// The Notes, the one kept first, the others oldest capture first.
  final List<Note> notes;

  const Duplicates({required this.keep, required this.notes});
}

/// Notes of one [kind] of junk, oldest capture first: Do it moves them
/// all to the Trash ([Grooming.trashJunk]).
final class Junk extends GroomingGroup {
  final JunkKind kind;
  final List<Note> notes;

  const Junk({required this.kind, required this.notes});
}

/// An Area an Import made that still holds Notes: Do it opens it, and
/// nothing is moved by itself.
final class ImportArea extends GroomingGroup {
  final String areaId;

  /// Its name as stored.
  final String name;

  /// How many Notes are filed directly in it.
  final int count;

  /// When the Area was made.
  final DateTime since;

  const ImportArea({
    required this.areaId,
    required this.name,
    required this.count,
    required this.since,
  });
}

/// Grooming (obf-1209, ADR 0067): finds exact duplicates, junk and the
/// Notes left in an import Area, only when asked, and does what a group
/// proposes. It reads the user's own Notes: those filed nowhere and
/// those of an Area neither shared nor closed; a Shared Area is
/// everyone's in it and is left alone. The same in both cores
/// (`grooming.rs`).
class Grooming {
  final Store store;

  Grooming(this.store);

  /// The groups found, in this order: the duplicates by the capture of
  /// the Note kept, oldest first; the junk, empty Notes before Checklists
  /// with every Line checked; the import Areas by when they were made.
  /// The Notes of an Area of [closed], the locked Areas not open now,
  /// are left out; a Note in an Area of [locked], the Areas with a lock,
  /// is the one a group of duplicates keeps first. Days are the days of
  /// [wallClock]. [stop] is asked between the Notes; once it says so,
  /// the search ends with null. Nothing is written.
  List<GroomingGroup>? search({
    required WallClock wallClock,
    Set<String> closed = const {},
    Set<String> locked = const {},
    Stopping? stop,
  }) {
    bool stopped() => stop?.call() ?? false;
    final read = _Read(store, closed);
    final notes = [
      for (final note in Notes(store).all())
        if (read.takesPart(note)) note,
    ];
    if (stopped()) return null;
    final contents = read.contents(notes, wallClock);
    final busy = read.busy();
    final junk = <Note>[];
    final buckets = <String, List<Note>>{};
    for (final note in notes) {
      if (stopped()) return null;
      final content = contents[note.id];
      if (content == null) continue;
      if (content.junk(busy.contains(note.id)) != null) {
        junk.add(note);
      } else if (!content.empty) {
        (buckets[content.key] ??= []).add(note);
      }
    }
    final alike = [
      for (final bucket in buckets.values)
        if (bucket.length > 1) bucket,
    ];
    final sections = Notes(store).sectionsOf([
      for (final note in junk) note.id,
      for (final bucket in alike)
        for (final note in bucket) note.id,
    ]);
    bool plain(Note note) => sections[note.id]?.isEmpty ?? true;

    final duplicates = <Duplicates>[];
    for (final bucket in alike) {
      if (stopped()) return null;
      final kept = [
        for (final note in bucket)
          if (plain(note)) note,
      ];
      if (kept.length < 2 || _diary(kept, wallClock)) continue;
      duplicates.add(_duplicates(kept, read, locked));
    }
    duplicates.sort((a, b) => _byCapture(a.notes.first, b.notes.first));

    final junkGroups = <Junk>[];
    for (final kind in JunkKind.values) {
      final listed = [
        for (final note in junk)
          if (plain(note) &&
              contents[note.id]?.junk(busy.contains(note.id)) == kind)
            note,
      ]..sort(_byCapture);
      if (listed.isNotEmpty) junkGroups.add(Junk(kind: kind, notes: listed));
    }

    if (stopped()) return null;
    return [...duplicates, ...junkGroups, ..._importAreas(notes, read)];
  }

  /// Does what the group [group] proposes: keeps its Note to keep and
  /// moves the others to the Trash, in one batch. First the Routines and
  /// Reminders of each Note moved away go to the one kept, which then
  /// leaves Unsorted as a Note that spawned one does, and every app link
  /// to a Note moved away, in the texts of the Notes and Sections this
  /// Device may change, is pointed at the one kept. Each Note is read
  /// again first: one no longer of the same content, given an Amend,
  /// moved into a Shared Area, in the trash or merged stays as it is, and
  /// nothing is done when the one to keep is no longer there. The ids of
  /// the Notes moved to the Trash, in the group's order.
  List<String> keepDuplicate(Duplicates group, {required WallClock wallClock}) {
    final notes = Notes(store);
    final read = _Read(store, const {});
    final now = notes.byIds([for (final note in group.notes) note.id]);
    final kept = now[group.keep];
    if (kept == null || !read.takesPart(kept)) return const [];
    final others = [
      for (final note in group.notes)
        if (note.id != kept.id)
          if (now[note.id] case final other? when read.takesPart(other)) other,
    ];
    final contents = read.contents([kept, ...others], wallClock);
    final sections = notes.sectionsOf([kept.id, ...others.map((n) => n.id)]);
    final key = switch (contents[kept.id]) {
      final content? when !content.empty => content.key,
      _ => null,
    };
    final going = [
      for (final other in others)
        if (key != null &&
            contents[other.id]?.key == key &&
            (sections[other.id]?.isEmpty ?? true))
          other,
    ];
    if (going.isEmpty) return const [];
    final gone = {for (final note in going) note.id};
    final linking = <String>{
      for (final id in gone)
        for (final note in Backlinks(store).to(id))
          if (!gone.contains(note.id)) note.id,
    }.toList()..sort();
    final linkingSections = notes.sectionsOf(linking);
    final routines = Routines(store);
    store.batch(() {
      var moved = false;
      for (final note in going) {
        for (final routine in routines.ofNote(note.id)) {
          store.append(routine.id, RoutineKeys.note, kept.id);
          moved = true;
        }
      }
      if (moved && !kept.spawned) {
        store.append(
          kept.id,
          NoteKeys.spawned,
          store.clock().toUtc().toIso8601String(),
        );
      }
      for (final id in linking) {
        if (store.mayChange(id)) _relink(id, gone, kept.id);
        for (final section in linkingSections[id] ?? const <Section>[]) {
          if (notes.mayEditSection(section.id)) {
            _relink(section.id, gone, kept.id);
          }
        }
      }
      for (final note in going) {
        notes.trash(note.id);
      }
    });
    return [for (final note in going) note.id];
  }

  /// Does what the group [group] proposes: moves its Notes to the Trash,
  /// in one batch. Each is read again first: one that holds something
  /// now, got a Routine, Reminder, Frog or Amend, was moved into a Shared
  /// Area, is in the trash or merged stays as it is. The ids of the Notes
  /// moved to the Trash, in the group's order.
  List<String> trashJunk(Junk group, {required WallClock wallClock}) {
    final notes = Notes(store);
    final read = _Read(store, const {});
    final now = notes.byIds([for (final note in group.notes) note.id]);
    final listed = [
      for (final note in group.notes)
        if (now[note.id] case final held? when read.takesPart(held)) held,
    ];
    if (listed.isEmpty) return const [];
    final contents = read.contents(listed, wallClock);
    final sections = notes.sectionsOf([for (final note in listed) note.id]);
    final busy = read.busy();
    final going = [
      for (final note in listed)
        if ((sections[note.id]?.isEmpty ?? true) &&
            contents[note.id]?.junk(busy.contains(note.id)) == group.kind)
          note.id,
    ];
    if (going.isEmpty) return const [];
    store.batch(() {
      for (final id in going) {
        notes.trash(id);
      }
    });
    return going;
  }

  /// Points every app link to a Note of [from] in the text of the Note or
  /// Section [id] at [to]: only in a formatted text this version may
  /// change, as only there a link is one; nothing is written when none
  /// is found.
  void _relink(String id, Set<String> from, String to) {
    final stored = StoredText.read(store.current(id, NoteKeys.text));
    if (!stored.editable || stored.format != TextFormats.markdown) return;
    final text = relinked(stored.text, from, to);
    if (text == stored.text) return;
    store.append(
      id,
      NoteKeys.text,
      StoredText.of(stored.format, text, stored.version).encode(),
    );
  }

  /// [text] with every app link to a Note of [from] pointing at the Note
  /// [to] instead, written as [AppLink.url] writes it: each run of
  /// characters from the app's scheme, in any case of ASCII letters, up
  /// to a blank, a control character or one of `"'()<>[]\|` and the
  /// backtick, read by [AppLink.parse]. Any other text stays as it is.
  static String relinked(String text, Set<String> from, String to) {
    final lower = String.fromCharCodes([
      for (final c in text.codeUnits) c >= 0x41 && c <= 0x5A ? c | 0x20 : c,
    ]);
    final out = StringBuffer();
    var at = 0;
    while (true) {
      final start = lower.indexOf(AppLink.scheme, at);
      if (start < 0) break;
      var end = start;
      while (end < text.length && !_endsLink(text.codeUnitAt(end))) {
        end++;
      }
      out.write(text.substring(at, start));
      final run = text.substring(start, end);
      final link = AppLink.parse(run);
      if (link != null &&
          link.kind == AppLinkKind.note &&
          from.contains(link.target)) {
        out.write(AppLink(AppLinkKind.note, to).url);
      } else {
        out.write(run);
      }
      at = end;
    }
    out.write(text.substring(at));
    return out.toString();
  }

  /// [text] as Grooming compares it: `\r\n` and `\r` made `\n`, and the
  /// blanks and control characters of ASCII at its ends gone.
  static String normal(String text) {
    final lines = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    var start = 0;
    var end = lines.length;
    while (start < end && lines.codeUnitAt(start) <= 0x20) {
      start++;
    }
    while (end > start && lines.codeUnitAt(end - 1) <= 0x20) {
      end--;
    }
    return lines.substring(start, end);
  }

  /// Whether [c] ends a link's run for [relinked].
  static bool _endsLink(int c) =>
      c <= 0x20 ||
      c == 0x7F ||
      c == 0x22 || // "
      c == 0x27 || // '
      c == 0x28 || // (
      c == 0x29 || // )
      c == 0x3C || // <
      c == 0x3E || // >
      c == 0x5B || // [
      c == 0x5C || // \
      c == 0x5D || // ]
      c == 0x60 || // `
      c == 0x7C; // |

  /// Whether the Notes [bucket], of the same content, are entries of a
  /// diary rather than duplicates: two of them lie in one place, an Area,
  /// a Topic or nowhere, and were captured on different days.
  static bool _diary(List<Note> bucket, WallClock wallClock) {
    final days = <String, Day>{};
    for (final note in bucket) {
      final day = Day.of(wallClock(note.captured));
      final place = note.place ?? '';
      final held = days[place];
      if (held != null && held != day) return true;
      days[place] = day;
    }
    return false;
  }

  /// The group of the Notes [bucket]: the one to keep is one in an Area
  /// of [locked] first, then the oldest, by id among equals.
  static Duplicates _duplicates(
    List<Note> bucket,
    _Read read,
    Set<String> locked,
  ) {
    bool isLocked(Note note) => switch (read.areaOf(note.place)) {
      final area? => locked.contains(area),
      null => false,
    };
    final keep =
        ([...bucket]..sort((a, b) {
              final byLock = (isLocked(a) ? 0 : 1).compareTo(
                isLocked(b) ? 0 : 1,
              );
              return byLock != 0 ? byLock : _byCapture(a, b);
            }))
            .first;
    final rest = [
      for (final note in bucket)
        if (note.id != keep.id) note,
    ]..sort(_byCapture);
    return Duplicates(keep: keep.id, notes: [keep, ...rest]);
  }

  /// Oldest capture first, by id among equals.
  static int _byCapture(Note a, Note b) {
    final byCapture = a.captured.compareTo(b.captured);
    return byCapture != 0 ? byCapture : a.id.compareTo(b.id);
  }

  /// The import Areas among the places of [notes]: an Area a Note of an
  /// Import names as the Area that Import made, as one of the user's own
  /// Devices wrote it, that holds Notes filed directly in it, by when it
  /// was made, by id among equals.
  List<ImportArea> _importAreas(List<Note> notes, _Read read) {
    final counts = <String, int>{};
    for (final note in notes) {
      if (note.place case final place?) {
        counts[place] = (counts[place] ?? 0) + 1;
      }
    }
    final own = <String, bool>{};
    final found = <ImportArea>[];
    for (final area in Places(store).areas()) {
      final count = counts[area.id];
      if (count == null) continue;
      final logged = store.loggedFieldsOf(
        store.everWith(ImportKeys.importArea, area.id),
        {ImportKeys.importArea},
      );
      final made = logged.values.any(
        (entries) =>
            store.latestByOwn(entries, ImportKeys.importArea, own) == area.id,
      );
      if (!made) continue;
      DateTime? since;
      for (final e in store.loggedHistory(area.id)) {
        if (e.field != PlaceKeys.type || e.value != PlaceKeys.typeArea) {
          continue;
        }
        if (since == null || e.date.isBefore(since)) since = e.date;
      }
      if (since == null) continue;
      found.add(
        ImportArea(
          areaId: area.id,
          name: area.name,
          count: count,
          since: since,
        ),
      );
    }
    found.sort((a, b) {
      final bySince = a.since.compareTo(b.since);
      return bySince != 0 ? bySince : a.areaId.compareTo(b.areaId);
    });
    return found;
  }
}

/// What a search or a Do it reads of the store, each part once.
class _Read {
  final Store store;

  /// The locked Areas not open now.
  final Set<String> closed;

  final Places places;

  /// The Area of each place asked about: the place itself for an Area,
  /// its Area for a Topic.
  final Map<String, String> _areas = {};

  _Read(this.store, this.closed) : places = Places(store);

  /// The Area [place] lies in, null for none.
  String? areaOf(String? place) {
    if (place == null) return null;
    return _areas[place] ??= places.topicById(place)?.areaId ?? place;
  }

  /// Whether [note] takes part: in the lists, and filed nowhere or in an
  /// Area that is neither shared nor in [closed].
  bool takesPart(Note note) {
    if (note.isTrashed || note.isMerged) return false;
    final area = areaOf(note.place);
    return area == null || (!closed.contains(area) && !store.isShared(area));
  }

  /// The ids of the Notes with a Routine or Reminder or an open Frog.
  Set<String> busy() {
    final routines = Routines(store);
    final frogs = Frogs(store);
    return {
      for (final routine in routines.all()) ?routines.note(routine)?.id,
      for (final frog in frogs.open()) ?frogs.note(frog)?.id,
    };
  }

  /// What each of [notes] holds, by id; none for a Tally, a Session and a
  /// kind this version does not know, which Grooming leaves alone.
  Map<String, _Content> contents(List<Note> notes, WallClock wallClock) {
    final tallies = Tallies(store);
    final sessions = Sessions(store);
    final kinds = <String, String>{};
    for (final note in notes) {
      if (tallies.isTally(note.id) || sessions.isSessionNote(note.id)) {
        continue;
      }
      final kind = switch (note.listKind) {
        null => 'plain',
        ChecklistKeys.checklist ||
        ShoppingKeys.shopping ||
        LoginKeys.login => note.listKind,
        _ => null,
      };
      if (kind != null) kinds[note.id] = kind;
    }
    List<String> ofKind(String kind) => [
      for (final note in notes)
        if (kinds[note.id] == kind) note.id,
    ];
    final checklists = Checklists(store)
        .ofNotes(ofKind(ChecklistKeys.checklist));
    final shopping = ofKind(ShoppingKeys.shopping);
    final shoppingLists = shopping.isEmpty
        ? const <String, ShoppingList>{}
        : ShoppingLists(store).ofNotes(shopping, wallClock);
    final logins = Logins(store);
    return {
      for (final note in notes)
        if (kinds[note.id] case final kind?)
          note.id: _Content.of(
            note,
            kind,
            lines: switch (kind) {
              ChecklistKeys.checklist => [
                for (final line in checklists[note.id]?.lines ?? const <Line>[])
                  (text: line.text, checked: line.checked, more: line.inGroup),
              ],
              ShoppingKeys.shopping => [
                for (final line
                    in shoppingLists[note.id]?.lines ?? const <ShoppingLine>[])
                  (
                    text: line.text,
                    checked: line.struck,
                    more: line.reappear.code,
                  ),
              ],
              _ => const [],
            },
            login: kind == LoginKeys.login ? logins.byNote(note.id) : null,
          ),
    };
  }
}

/// A Line as Grooming compares it: its text, whether it is checked or
/// struck, and on a Checklist whether it is in a group, on a Shopping
/// List its reappear time.
typedef _Line = ({String text, bool checked, Object more});

/// What a Note holds, as Grooming compares it.
class _Content {
  /// Equal for Notes of the same content: the kind, the format, the text
  /// as it shows with its line breaks made `\n` and the blanks at its
  /// ends gone, the photos, recordings and files, those removed whose
  /// text stays too, the Lines in their order and a Login's fields, its
  /// secrets among them, so that keeping one loses nothing.
  final String key;

  /// It holds nothing: no text as it reads, no photo, recording or file,
  /// no Line and no field of a Login.
  final bool empty;

  /// A Checklist with Lines, each of them checked.
  final bool allChecked;

  /// It has a photo, a recording or a file, or one removed whose text
  /// stays.
  final bool blobs;

  const _Content(this.key, this.empty, this.allChecked, this.blobs);

  factory _Content.of(
    Note note,
    String kind, {
    required List<_Line> lines,
    required Login? login,
  }) {
    List<String> sorted(Iterable<String> hashes) => hashes.toList()..sort();
    final blobs = [
      sorted(note.photos),
      sorted(note.recordings),
      sorted(note.attachments.map((a) => a.hash)),
      sorted(note.removedPhotos),
      sorted(note.removedRecordings),
      sorted(note.removedAttachments.map((a) => a.hash)),
    ];
    final loginFields = login == null
        ? null
        : [
            login.username,
            login.password,
            login.addresses,
            login.oneTimeCode,
            login.passkeys,
          ];
    final noLogin =
        login == null ||
        ((login.username ?? '').isEmpty &&
            login.password == null &&
            login.addresses.isEmpty &&
            login.oneTimeCode == null &&
            login.passkeys.isEmpty);
    final hasBlobs = blobs.any((hashes) => hashes.isNotEmpty);
    return _Content(
      jsonEncode([
        kind,
        note.textFormat,
        Grooming.normal(note.shownText),
        blobs,
        [
          for (final line in lines) [line.text, line.checked, line.more],
        ],
        loginFields,
      ]),
      Grooming.normal(note.visibleText).isEmpty &&
          !hasBlobs &&
          lines.isEmpty &&
          noLogin,
      kind == ChecklistKeys.checklist &&
          lines.isNotEmpty &&
          lines.every((line) => line.checked),
      hasBlobs,
    );
  }

  /// The kind of junk it is, given whether its Note is [busy] with a
  /// Routine, a Reminder or an open Frog; null when it is none. The
  /// Sections are asked apart.
  JunkKind? junk(bool busy) {
    if (busy || blobs) return null;
    if (empty) return JunkKind.empty;
    if (allChecked) return JunkKind.allChecked;
    return null;
  }
}
