import 'dart:convert';
import 'dart:math' show max, min;

import 'app_link.dart';
import 'backlinks.dart';
import 'checklists.dart';
import 'findings.dart';
import 'frogs.dart';
import 'imports.dart';
import 'logins.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'person_notes.dart';
import 'places.dart';
import 'profiles.dart';
import 'routines.dart';
import 'schedule.dart';
import 'sessions.dart';
import 'shared_areas.dart';
import 'shopping_lists.dart';
import 'store.dart';
import 'tag_tree.dart';
import 'tallies.dart';
import 'text_format.dart';
import 'vcards.dart';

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

/// Why Notes are offered as versions of one Note (obf-1210), the first
/// that joined two of them in this order.
enum VersionWhy {
  /// One is named as a copy of the other: "(conflicted copy …)",
  /// "sync-conflict", "(1)", "Copy", "Kopie".
  copyName,

  /// One holds at least 80 % of the lines of the other.
  lines,
}

/// Why Notes are offered as one subject (obf-1210), the first that
/// joined two of them in this order.
enum SubjectWhy {
  /// The same title.
  title,

  /// The same tags.
  tags,

  /// Many rare words in common: no longer found (obf-1272), as such links
  /// chained hundreds of Notes into one group.
  words,
}

/// Notes Do it merges into one ([Grooming.mergeGroup], obf-1210): the
/// others become Sections of [keep].
sealed class MergeGroup extends GroomingGroup {
  const MergeGroup();

  /// The Note the others are merged into: one in a locked Area first,
  /// then the newest.
  String get keep;

  /// The Notes, the one kept first, the others oldest capture first.
  List<Note> get notes;
}

/// Older versions of one Note and its conflict copies: Do it merges
/// them into the one kept.
final class OlderVersions extends MergeGroup {
  @override
  final String keep;
  @override
  final List<Note> notes;
  final VersionWhy why;

  const OlderVersions({
    required this.keep,
    required this.notes,
    required this.why,
  });
}

/// Notes of one subject: Do it merges them into the one kept.
final class OneSubject extends MergeGroup {
  @override
  final String keep;
  @override
  final List<Note> notes;
  final SubjectWhy why;

  const OneSubject({
    required this.keep,
    required this.notes,
    required this.why,
  });
}

/// Persons that are one by the rule an import matches a card with a
/// Person by ([PersonCards.samePerson], obf-1282): Do it opens Join for
/// [keep] and the next of [notes], two at a time.
final class SamePerson extends GroomingGroup {
  /// The Person kept, Join's left: one in a locked Area first, then the
  /// oldest.
  final String keep;

  /// The Persons' Notes, the one kept first, the others oldest capture
  /// first.
  final List<Note> notes;

  const SamePerson({required this.keep, required this.notes});
}

/// Two Areas, or two Topics of one Area, of one name ([Places.nameKey],
/// obf-1221), as sync, a Shared Area, a Pack or an Import can bring
/// them: Do it merges [other] into [keep] ([Places.mergePlace]) where
/// [mergeable] says so, and the offer can be turned round; else the
/// clash is named and a Rename offered.
final class SameName extends GroomingGroup {
  /// The place kept: a help Area first, then the first written
  /// ([Places.byAge]).
  final String keep;

  /// The place merged into [keep].
  final String other;

  /// The Area of the two Topics; null for two Areas.
  final String? areaId;

  /// The name of [keep] as stored.
  final String name;

  /// Whether Do it may merge them, either way round: [Places.mayMerge]
  /// allows it, and for two Areas neither has an Area Lock.
  final bool mergeable;

  const SameName({
    required this.keep,
    required this.other,
    required this.areaId,
    required this.name,
    required this.mergeable,
  });
}

/// The Areas and Topics that hold no Note (obf-1250, ADR 0083): Do it
/// deletes those the person leaves ticked ([Grooming.deleteEmpty]).
final class EmptyPlaces extends GroomingGroup {
  /// The ids of the places, Areas by name: an empty Area, its Topics
  /// going with it, or the empty Topics of an Area that holds Notes, by
  /// name.
  final List<String> places;

  const EmptyPlaces({required this.places});
}

/// A section of Grooming (obf-1271): the kinds of groups ticked at its
/// top are the only ones searched and shown.
enum GroomingSection {
  /// Exact duplicates ([Duplicates]).
  duplicates,

  /// Junk ([Junk]).
  junk,

  /// The Areas an Import made ([ImportArea]).
  importAreas,

  /// Older versions ([OlderVersions]).
  versions,

  /// Notes of one subject ([OneSubject]).
  subjects,

  /// Persons that are one ([SamePerson], obf-1282).
  samePerson,

  /// Areas and Topics of one name ([SameName]).
  sameNames,

  /// Empty Areas and Topics ([EmptyPlaces]).
  emptyPlaces,
}

/// Two Notes found alike by their indexes in a list and why, as the
/// index of a [VersionWhy] or [SubjectWhy].
typedef _Edge = (int, int, int);

/// Grooming (obf-1209, ADR 0067): finds exact duplicates, junk and the
/// Notes left in an import Area, and since obf-1210 older versions and
/// Notes of one subject, since obf-1221 Areas and Topics of one name
/// and since obf-1250 empty Areas and Topics, since obf-1282 Persons that
/// are one, only when asked, and does
/// what a group proposes. It reads the
/// user's own Notes: those filed nowhere and those of an Area neither
/// shared nor closed; a Shared Area is everyone's in it and is left
/// alone, but for its name. The same in both cores (`grooming.rs`).
class Grooming {
  final Store store;

  Grooming(this.store);

  /// The groups found, in this order: the duplicates by the capture of
  /// the Note kept, oldest first; the junk, empty Notes before Checklists
  /// with every Line checked; the import Areas by when they were made;
  /// the older versions, then the Notes of one subject, each by the
  /// capture of the Note kept, oldest first; the Persons that are one
  /// ([SamePerson]), by the capture of the Person kept; the places of one name
  /// ([SameName]); last the empty places ([EmptyPlaces]), one group or
  /// none. The Notes of an Area of [closed], the locked Areas not open
  /// now, are left out, and so are its Topics; a Note in an Area of
  /// [locked], the Areas with a lock, is the one a group keeps first, and
  /// such an Area is merged with none and never offered as empty. Days are the days of [wallClock].
  /// [stop] is asked between the Notes; once it says so, the search ends
  /// with null. Nothing is written. Only the groups of [shown] are
  /// searched and returned (obf-1271); a Note found as a duplicate or as
  /// junk is still no older version or subject when those are not shown.
  List<GroomingGroup>? search({
    required WallClock wallClock,
    Set<String> closed = const {},
    Set<String> locked = const {},
    Set<GroomingSection> shown = const {...GroomingSection.values},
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
    for (final bucket
        in shown.contains(GroomingSection.duplicates)
            ? alike
            : const <List<Note>>[]) {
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
    for (final kind
        in shown.contains(GroomingSection.junk)
            ? JunkKind.values
            : const <JunkKind>[]) {
      final listed = [
        for (final note in junk)
          if (plain(note) &&
              contents[note.id]?.junk(busy.contains(note.id)) == kind)
            note,
      ]..sort(_byCapture);
      if (listed.isNotEmpty) junkGroups.add(Junk(kind: kind, notes: listed));
    }

    // Exact duplicates, a diary's same entries and junk are never found
    // again as versions or subjects.
    final left = <String>{
      for (final note in junk) note.id,
      for (final bucket in alike)
        for (final note in bucket) note.id,
    };
    final merging =
        shown.contains(GroomingSection.versions) ||
            shown.contains(GroomingSection.subjects)
        ? _merging(notes, contents, left, read, locked, wallClock, stopped)
        : (versions: <OlderVersions>[], subjects: <OneSubject>[]);
    if (merging == null || stopped()) return null;
    final samePersons = shown.contains(GroomingSection.samePerson)
        ? _samePersons(notes, left, read, locked, stopped)
        : const <SamePerson>[];
    if (samePersons == null) return null;
    return [
      ...duplicates,
      ...junkGroups,
      if (shown.contains(GroomingSection.importAreas))
        ..._importAreas(notes, read),
      if (shown.contains(GroomingSection.versions)) ...merging.versions,
      if (shown.contains(GroomingSection.subjects)) ...merging.subjects,
      ...samePersons,
      if (shown.contains(GroomingSection.sameNames))
        ..._sameNames(closed, locked),
      if (shown.contains(GroomingSection.emptyPlaces))
        ?_emptyPlaces(closed, locked),
    ];
  }

  /// The Persons among [notes] that are one (obf-1282), those of [left]
  /// aside, as exact copies are offered as duplicates; null once
  /// [stopped] says so. Persons of one Name are joined two by two where
  /// [PersonCards.samePerson] says they are one, each group a set of
  /// Persons joined so, of at most [_mostNotes]; the one kept is one in
  /// an Area of [locked] first, then the oldest.
  List<SamePerson>? _samePersons(
    List<Note> notes,
    Set<String> left,
    _Read read,
    Set<String> locked,
    bool Function() stopped,
  ) {
    final persons = PersonNotes(store);
    final byName = <String, List<(Note, String, PersonNote)>>{};
    for (final note in notes) {
      if (stopped()) return null;
      if (left.contains(note.id) || read.kindOf(note) != PersonKeys.person) {
        continue;
      }
      final person = persons.byNote(note.id);
      if (person == null) continue;
      final name = NoteKinds.name(note.text);
      final key = PersonCards.matchedName(name);
      if (key.isEmpty) continue;
      (byName[key] ??= []).add((note, name, person));
    }
    final found = <SamePerson>[];
    for (final bucket in byName.values) {
      if (bucket.length < 2) continue;
      if (stopped()) return null;
      bucket.sort((a, b) => _byCapture(a.$1, b.$1));
      final edges = <_Edge>[
        for (var i = 0; i < bucket.length; i++)
          for (var j = i + 1; j < bucket.length; j++)
            if (PersonCards.samePerson(
              bucket[i].$2,
              bucket[i].$3,
              bucket[j].$2,
              bucket[j].$3,
            ))
              (i, j, 0),
      ];
      for (final (:members, why: _) in _components(bucket.length, edges)) {
        final group = _duplicates(
          [for (final i in members) bucket[i].$1],
          read,
          locked,
        );
        found.add(SamePerson(keep: group.keep, notes: group.notes));
      }
    }
    return found..sort((a, b) => _byCapture(a.notes.first, b.notes.first));
  }

  /// The empty places (obf-1250, ADR 0083), none when there are none: of
  /// the Areas Grooming may empty ([_mayEmpty]), by name, each Area that
  /// is empty with its Topics as one, else its empty Topics by name. A
  /// place is empty when no Note outside the trash names it as its place
  /// ([Notes.placesHeld]), a Note merged too, and for an Area none of its
  /// Topics either.
  EmptyPlaces? _emptyPlaces(Set<String> closed, Set<String> locked) {
    if (store.isLegacySpace) return null;
    final places = Places(store);
    final held = Notes(store).placesHeld();
    final people = PersonCards(store).peopleArea()?.id;
    final found = <String>[];
    for (final area in places.areas()) {
      if (!_mayEmpty(area.id, closed, locked, people)) continue;
      final topics = places.topics(area.id);
      if (_isEmpty(area.id, topics, held)) {
        found.add(area.id);
        continue;
      }
      for (final topic in topics) {
        if (!held.contains(topic.id)) found.add(topic.id);
      }
    }
    return found.isEmpty ? null : EmptyPlaces(places: found);
  }

  /// Whether Grooming may offer the Area [areaId] or its Topics as empty
  /// (obf-1250): it is neither in [closed], whose Notes are not read, nor
  /// in [locked], nor a help Area, whose Notes go to it by its id, nor
  /// the Area for people ([people]); and this Device manages it, so a
  /// Shared Area of someone else's is left alone.
  bool _mayEmpty(
    String areaId,
    Set<String> closed,
    Set<String> locked,
    String? people,
  ) =>
      !closed.contains(areaId) &&
      !locked.contains(areaId) &&
      !Places.isHelpArea(areaId) &&
      areaId != people &&
      store.mayManage(areaId);

  /// Whether the Area [areaId] with its [topics] is empty: neither it nor
  /// any of them is in [held].
  static bool _isEmpty(String areaId, List<Topic> topics, Set<String> held) =>
      !held.contains(areaId) && !topics.any((t) => held.contains(t.id));

  /// Does what the group [group] proposes (obf-1250): deletes the places
  /// of [ids] among its places, in its order, in one batch; an id it
  /// does not list is none of them. Each is read again first, with
  /// [closed] and [locked] as for [search]: one no longer there, holding
  /// a Note now, in an Area Grooming may not empty or in a Legacy space
  /// stays as it is. An Area is deleted with its Topics as Delete does,
  /// its Topics first; a Topic whose Area goes too goes with it, not on
  /// its own. A Note in the trash stays filed where it was. The ids of
  /// the places deleted, in the group's order.
  List<String> deleteEmpty(
    EmptyPlaces group,
    Iterable<String> ids, {
    Set<String> closed = const {},
    Set<String> locked = const {},
  }) {
    if (store.isLegacySpace) return const [];
    final asked = ids.toSet();
    final places = Places(store);
    final held = Notes(store).placesHeld();
    final people = PersonCards(store).peopleArea()?.id;
    final going = <String>[];
    final writes = <String>[];
    final areas = <String>{};
    for (final id in group.places) {
      if (!asked.contains(id)) continue;
      if (places.areaById(id) != null) {
        final topics = places.topics(id);
        if (!_mayEmpty(id, closed, locked, people) ||
            !_isEmpty(id, topics, held)) {
          continue;
        }
        areas.add(id);
        going.add(id);
        writes.addAll([for (final topic in topics) topic.id, id]);
      } else if (places.topicById(id) case final topic?) {
        if (areas.contains(topic.areaId) ||
            !_mayEmpty(topic.areaId, closed, locked, people) ||
            held.contains(id)) {
          continue;
        }
        going.add(id);
        writes.add(id);
      }
    }
    if (going.isEmpty) return const [];
    store.batch(() {
      for (final id in writes) {
        store.append(id, PlaceKeys.type, null);
      }
    });
    return going;
  }

  /// The places of one name (obf-1221): of the Areas, and of the Topics
  /// of each Area not in [closed], those whose names are one by
  /// [Places.nameKey], each with the one kept first ([Places.byAge]) in
  /// a group of its own. The Areas come first, then the Topics Area by
  /// Area, each in the order [Places.byAge] gives the places they are
  /// of, kept and merged. Two Areas are mergeable only when neither is
  /// in [locked].
  List<SameName> _sameNames(Set<String> closed, Set<String> locked) {
    final places = Places(store);
    final found = <SameName>[];
    void clash(Map<String, String> names, String? areaId) {
      final byName = <String, List<String>>{};
      for (final MapEntry(key: id, value: name) in names.entries) {
        (byName[Places.nameKey(name)] ??= []).add(id);
      }
      for (final ids in byName.values) {
        if (ids.length < 2) continue;
        final [keep, ...others] = places.byAge(ids);
        for (final other in others) {
          final unlocked =
              areaId != null ||
              (!locked.contains(keep) && !locked.contains(other));
          found.add(
            SameName(
              keep: keep,
              other: other,
              areaId: areaId,
              name: names[keep] ?? '',
              mergeable: unlocked && places.mayMerge(other, keep),
            ),
          );
        }
      }
    }

    final areas = places.areas();
    clash({for (final area in areas) area.id: area.name}, null);
    for (final area in areas) {
      if (closed.contains(area.id)) continue;
      clash({
        for (final topic in places.topics(area.id)) topic.id: topic.name,
      }, area.id);
    }
    if (found.isEmpty) return found;
    final rank = {
      for (final (i, id) in places.byAge({
        for (final same in found) ...[?same.areaId, same.keep, same.other],
      }).indexed)
        id: i,
    };
    int at(String? id) => id == null ? -1 : rank[id] ?? -1;
    found.sort((a, b) {
      for (final (x, y) in [
        (at(a.areaId), at(b.areaId)),
        (at(a.keep), at(b.keep)),
        (at(a.other), at(b.other)),
      ]) {
        if (x != y) return x.compareTo(y);
      }
      return 0;
    });
    return found;
  }

  /// The older versions and the Notes of one subject among [notes]
  /// (obf-1210, ADR 0067), those of [left] aside; null once [stopped]
  /// says so. Plain Notes are versions of one Note when one is named as
  /// a copy of another ([uncopied]) or holds at least 80 % of the lines
  /// of another of at least three; of the rest, those of the same title
  /// or the same tags, both with a few Notes only and the diary rule
  /// kept, are one subject; a Login is none (obf-1216). Each group is a
  /// set of Notes joined so, one Note in one group only, of at most
  /// [_mostNotes] (obf-1272).
  ({List<OlderVersions> versions, List<OneSubject> subjects})? _merging(
    List<Note> notes,
    Map<String, _Content> contents,
    Set<String> left,
    _Read read,
    Set<String> locked,
    WallClock wallClock,
    bool Function() stopped,
  ) {
    final plain = <Note>[];
    // A Login is never merged (obf-1216): merged, it fills nothing and
    // offers its passkeys no more (ADR 0068).
    for (final note in notes) {
      final content = contents[note.id];
      if (content == null || left.contains(note.id)) continue;
      if (content.kind == _plain && note.textEditable) plain.add(note);
    }
    if (stopped()) return null;
    final texts = [for (final note in plain) _Text.of(note)];

    // Versions: named as a copy, or most lines in another.
    final edges = <_Edge>[];
    final byTitle = <String, List<int>>{};
    final byLine = <String, List<int>>{};
    for (final (i, text) in texts.indexed) {
      if (text.title.isNotEmpty) (byTitle[text.title] ??= []).add(i);
      for (final line in text.lines) {
        (byLine[line] ??= []).add(i);
      }
    }
    for (final (i, text) in texts.indexed) {
      if (stopped()) return null;
      for (final key in text.copyOf) {
        // A title many Notes have names a kind of Note, no original.
        final named = byTitle[key] ?? const <int>[];
        if (named.length > _fewNotes) continue;
        for (final j in named) {
          if (j != i) edges.add((i, j, VersionWhy.copyName.index));
        }
      }
      final size = text.lines.length;
      if (size < _fewestLines) continue;
      // A line many Notes hold finds no candidates, but counts.
      var common = 0;
      final counts = <int, int>{};
      for (final line in text.lines) {
        final holders = byLine[line] ?? const <int>[];
        if (holders.length > _commonLine) {
          common++;
          continue;
        }
        for (final j in holders) {
          if (j != i) counts[j] = (counts[j] ?? 0) + 1;
        }
      }
      final need = (4 * size + 4) ~/ 5 - common;
      if (need <= 0) continue;
      for (final MapEntry(key: j, value: shared) in counts.entries) {
        final other = texts[j];
        if (shared < need || other.lines.length < size) continue;
        var held = 0;
        for (final line in text.lines) {
          if (other.lineSet.contains(line)) held++;
        }
        if (5 * held >= 4 * size) edges.add((i, j, VersionWhy.lines.index));
      }
    }
    final versions = <OlderVersions>[];
    final versioned = <int>{};
    for (final (:members, :why) in _components(texts.length, edges)) {
      versioned.addAll(members);
      final (keep, listed) = _newestKept(
        [for (final i in members) plain[i]],
        read,
        locked,
      );
      versions.add(
        OlderVersions(keep: keep, notes: listed, why: VersionWhy.values[why]),
      );
    }

    // One subject: the same title or the same tags; rare words in common
    // no longer join Notes, they chained hundreds into one (obf-1272).
    edges.clear();
    final subject = [
      for (var i = 0; i < texts.length; i++)
        if (!versioned.contains(i)) i,
    ];
    final titles = <String, List<int>>{};
    final tags = <String, List<int>>{};
    for (final i in subject) {
      final text = texts[i];
      if (text.lines.length > 1 && text.title.runes.length >= _shortestTitle) {
        (titles[text.title] ??= []).add(i);
      }
      if (text.tags case final key?) (tags[key] ??= []).add(i);
    }
    for (final (bucket, why) in [
      for (final bucket in titles.values) (bucket, SubjectWhy.title),
      for (final bucket in tags.values) (bucket, SubjectWhy.tags),
    ]) {
      if (stopped()) return null;
      if (bucket.length > _fewNotes) continue;
      for (var a = 0; a < bucket.length; a++) {
        for (var b = a + 1; b < bucket.length; b++) {
          final (x, y) = (bucket[a], bucket[b]);
          if (_diaryPair(plain[x], plain[y], wallClock)) continue;
          edges.add((x, y, why.index));
        }
      }
    }
    final subjects = <OneSubject>[];
    for (final (:members, :why) in _components(texts.length, edges)) {
      final (keep, listed) = _newestKept(
        [for (final i in members) plain[i]],
        read,
        locked,
      );
      subjects.add(
        OneSubject(keep: keep, notes: listed, why: SubjectWhy.values[why]),
      );
    }

    int byKept(MergeGroup a, MergeGroup b) =>
        _byCapture(a.notes.first, b.notes.first);
    return (versions: versions..sort(byKept), subjects: subjects..sort(byKept));
  }

  /// Does what the group [group] proposes (obf-1210): merges its other
  /// Notes into its Note to keep, in one batch, as Merge does, so each
  /// becomes a Section of it and its Routines, Reminders and Frogs show
  /// there. First every app link to one of them, in the texts of the
  /// Notes and Sections this Device may change, is pointed at the one
  /// kept, as [keepDuplicate] does. Each Note is read again first: one
  /// whose text changed since, of another kind now, moved into a Shared
  /// Area, in the trash, merged, or not this Device's to change stays as
  /// it is, and nothing is done when the one to keep is no longer there.
  /// The ids of the Notes merged, in the group's order.
  List<String> mergeGroup(MergeGroup group) {
    final notes = Notes(store);
    final read = _Read(store, const {});
    bool fits(Note note) =>
        read.takesPart(note) &&
        read.kindOf(note) == _plain &&
        note.textEditable;
    final now = notes.byIds([for (final note in group.notes) note.id]);
    final kept = now[group.keep];
    if (kept == null || !fits(kept)) return const [];
    final going = [
      for (final note in group.notes)
        if (note.id != kept.id)
          if (now[note.id] case final other?
              when fits(other) &&
                  other.textFormat == note.textFormat &&
                  other.shownText == note.shownText &&
                  store.mayChange(other.id))
            other.id,
    ];
    if (going.isEmpty) return const [];
    final gone = going.toSet();
    final linking = <String>{
      for (final id in going)
        for (final note in Backlinks(store).to(id)) note.id,
    }.toList()..sort();
    final linkingSections = notes.sectionsOf(linking);
    store.batch(() {
      for (final id in linking) {
        if (store.mayChange(id)) relink(id, gone, kept.id);
        for (final section in linkingSections[id] ?? const <Section>[]) {
          if (notes.mayEditSection(section.id)) {
            relink(section.id, gone, kept.id);
          }
        }
      }
      notes.mergeAll(going, kept.id);
    });
    return going;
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
        if (store.mayChange(id)) relink(id, gone, kept.id);
        for (final section in linkingSections[id] ?? const <Section>[]) {
          if (notes.mayEditSection(section.id)) {
            relink(section.id, gone, kept.id);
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
  /// is found. A Join of two Persons points them so too (obf-1281).
  void relink(String id, Set<String> from, String to) {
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
  static String relinked(String text, Set<String> from, String to) =>
      relinkedBy(text, (id) => from.contains(id) ? to : null);

  /// [text] with every app link to a Note that [to] gives another Note
  /// for pointing at that Note instead, the others as they are, the links
  /// found as [relinked] finds them: a Pack taken back from a Backup or
  /// taken over from a Legacy space points its links at the copies so
  /// (obf-1391).
  static String relinkedBy(String text, String? Function(String id) to) {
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
      final target = link != null && link.kind == AppLinkKind.note
          ? to(link.target ?? '')
          : null;
      if (target != null) {
        out.write(AppLink(AppLinkKind.note, target).url);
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

  /// The fewest different lines a Note has for another holding most of
  /// them to be a newer version of it.
  static const _fewestLines = 3;

  /// A line more Notes hold than this finds no Notes holding it.
  static const _commonLine = 20;

  /// The most Notes of one title or tags that are one subject; more are
  /// a kind of Note, as "Meeting" or "#work".
  static const _fewNotes = 5;

  /// The fewest characters of a title that names a subject.
  static const _shortestTitle = 4;

  /// The most Notes in one group of older versions or of one subject
  /// (obf-1272).
  static const _mostNotes = 10;

  /// The kind of a Plain Note, as [_Read.kindOf] names it.
  static const _plain = 'plain';

  /// Whether [a] and [b] are entries of a diary rather than one subject:
  /// they lie in one place, an Area, a Topic or nowhere, and were
  /// captured on different days.
  static bool _diaryPair(Note a, Note b, WallClock wallClock) =>
      (a.place ?? '') == (b.place ?? '') &&
      Day.of(wallClock(a.captured)) != Day.of(wallClock(b.captured));

  /// The groups [edges] join among [count] Notes by their indexes: each
  /// set of two or more joined, its indexes in order, with the reason
  /// most of its Notes share. The edges join in the order of their
  /// reason, the strongest first, then of their indexes, and an edge that
  /// would make a group of more than [_mostNotes] joins nothing (obf-1272).
  /// The reason shown is the one whose edges inside the group touch the
  /// most of its Notes, the stronger among as many.
  static List<({List<int> members, int why})> _components(
    int count,
    List<_Edge> edges,
  ) {
    final up = List<int>.generate(count, (i) => i);
    final size = List<int>.filled(count, 1);
    int root(int i) {
      var at = i;
      while (up[at] != at) {
        up[at] = up[up[at]];
        at = up[at];
      }
      return at;
    }

    final ordered = [...edges]
      ..sort((p, q) {
        final byWhy = p.$3.compareTo(q.$3);
        if (byWhy != 0) return byWhy;
        final byLow = min(p.$1, p.$2).compareTo(min(q.$1, q.$2));
        if (byLow != 0) return byLow;
        return max(p.$1, p.$2).compareTo(max(q.$1, q.$2));
      });
    for (final (a, b, _) in ordered) {
      final (x, y) = (root(a), root(b));
      if (x == y || size[x] + size[y] > _mostNotes) continue;
      final (low, high) = x < y ? (x, y) : (y, x);
      up[high] = low;
      size[low] += size[high];
    }
    final members = <int, List<int>>{};
    for (var i = 0; i < count; i++) {
      (members[root(i)] ??= []).add(i);
    }
    final touched = <int, Map<int, Set<int>>>{};
    for (final (a, b, reason) in edges) {
      final at = root(a);
      if (root(b) != at) continue;
      ((touched[at] ??= {})[reason] ??= {})
        ..add(a)
        ..add(b);
    }
    int why(int at) {
      var best = 0;
      var most = -1;
      final reasons = touched[at] ?? const <int, Set<int>>{};
      final byReason = reasons.entries.toList()
        ..sort((p, q) => p.key.compareTo(q.key));
      for (final MapEntry(key: reason, value: notes) in byReason) {
        if (notes.length > most) (best, most) = (reason, notes.length);
      }
      return best;
    }

    return [
      for (final MapEntry(key: at, value: list) in members.entries)
        if (list.length > 1) (members: list, why: why(at)),
    ];
  }

  /// The Note of [members] a merge keeps, one in an Area of [locked]
  /// first, then the newest capture, by id among equals, and [members]
  /// with it first, the others oldest capture first.
  static (String, List<Note>) _newestKept(
    List<Note> members,
    _Read read,
    Set<String> locked,
  ) {
    bool isLocked(Note note) => switch (read.areaOf(note.place)) {
      final area? => locked.contains(area),
      null => false,
    };
    final keep =
        ([...members]..sort((a, b) {
              final byLock = (isLocked(a) ? 0 : 1).compareTo(
                isLocked(b) ? 0 : 1,
              );
              if (byLock != 0) return byLock;
              final byCapture = b.captured.compareTo(a.captured);
              return byCapture != 0 ? byCapture : a.id.compareTo(b.id);
            }))
            .first;
    final rest = [
      for (final note in members)
        if (note.id != keep.id) note,
    ]..sort(_byCapture);
    return (keep.id, [keep, ...rest]);
  }

  /// [text] without the blanks and control characters of ASCII at its
  /// ends.
  static String _trimmed(String text) {
    var start = 0;
    var end = text.length;
    while (start < end && text.codeUnitAt(start) <= 0x20) {
      start++;
    }
    while (end > start && text.codeUnitAt(end - 1) <= 0x20) {
      end--;
    }
    return text.substring(start, end);
  }

  /// The name [name], already folded ([Findings.fold]), trimmed and
  /// without the marks of a copy at its end or start: "sync-conflict" and
  /// all after it; "(…)" at its end around a text with "conflict" or
  /// "konflikt", around a number of one or two digits, or around "copy"
  /// or "kopie" with or without such a number; "copy" or "kopie" at its
  /// end after a blank, "-", "_" or a dash, with or without such a
  /// number; "copy of " or "kopie von " at its start. Each mark is taken off again while one is
  /// found, up to four times. Null when it has none, or nothing is left.
  static String? uncopied(String name) {
    var s = _trimmed(name);
    var found = false;
    for (var round = 0; round < 4; round++) {
      final t = _uncopiedOnce(s);
      if (t == null || t.isEmpty) break;
      s = t;
      found = true;
    }
    return found ? s : null;
  }

  /// [s] with one mark of a copy taken off as [uncopied] says, null for
  /// none.
  static String? _uncopiedOnce(String s) {
    final sync = s.lastIndexOf('sync-conflict');
    if (sync > 0) return _cutEnd(s.substring(0, sync));
    if (s.endsWith(')')) {
      final open = s.lastIndexOf('(');
      if (open > 0) {
        final inner = _trimmed(s.substring(open + 1, s.length - 1));
        if (_copyMark(inner)) return _cutEnd(s.substring(0, open));
      }
    }
    var u = s;
    final space = s.lastIndexOf(' ');
    if (space > 0 && _number(s.substring(space + 1))) {
      u = _trimmed(s.substring(0, space));
    }
    for (final word in const ['copy', 'kopie']) {
      if (!u.endsWith(word) || u.length == word.length) continue;
      final before = u.codeUnitAt(u.length - word.length - 1);
      if (_separator(before)) {
        return _cutEnd(u.substring(0, u.length - word.length));
      }
    }
    for (final start in const ['copy of ', 'kopie von ']) {
      if (s.startsWith(start)) return _trimmed(s.substring(start.length));
    }
    return null;
  }

  /// Whether [inner], in brackets at a name's end, marks a copy.
  static bool _copyMark(String inner) {
    if (inner.contains('conflict') || inner.contains('konflikt')) return true;
    if (_number(inner)) return true;
    for (final word in const ['copy', 'kopie']) {
      if (inner == word) return true;
      if (inner.startsWith('$word ') &&
          _number(inner.substring(word.length + 1))) {
        return true;
      }
    }
    return false;
  }

  /// Whether [text] is a number of one or two ASCII digits, not zero.
  static bool _number(String text) =>
      (text.length == 1 || text.length == 2) &&
      text.codeUnits.every((c) => c >= 0x30 && c <= 0x39) &&
      text.codeUnits.any((c) => c != 0x30);

  /// Whether [c] parts a copy's mark from the name before it: a blank or
  /// control character of ASCII, `-`, `_`, an en or em dash.
  static bool _separator(int c) =>
      c <= 0x20 || c == 0x2D || c == 0x5F || c == 0x2013 || c == 0x2014;

  /// [text] without the separators ([_separator]) and dots at its end.
  static String _cutEnd(String text) {
    var end = text.length;
    while (end > 0 &&
        (_separator(text.codeUnitAt(end - 1)) ||
            text.codeUnitAt(end - 1) == 0x2E)) {
      end--;
    }
    return text.substring(0, end);
  }

  /// [text] without a date or time at its end, the ASCII digits and the
  /// blanks, `.`, `-`, `_`, `/` and `:` there, once a digit is among them
  /// and something is left before them; else [text].
  static String _undated(String text) {
    var end = text.length;
    var digit = false;
    while (end > 0) {
      final c = text.codeUnitAt(end - 1);
      final isDigit = c >= 0x30 && c <= 0x39;
      if (!isDigit &&
          c != 0x20 &&
          c != 0x2E &&
          c != 0x2D &&
          c != 0x5F &&
          c != 0x2F &&
          c != 0x3A) {
        break;
      }
      digit = digit || isDigit;
      end--;
    }
    final rest = _trimmed(text.substring(0, end));
    return digit && rest.isNotEmpty ? rest : text;
  }

  /// The words of [folded], a text folded ([Findings.fold]): each run of
  /// characters that are no ASCII other than its digits and small
  /// letters, none of Latin-1 below "À" nor "×" and "÷", and none of the
  /// punctuation, symbols, arrows and emoji (U+2000 to U+2BFF, U+3000 to
  /// U+303F, U+FE10 to U+FE6F, U+FF00 to U+FF0F, U+1F000 to U+1FAFF and
  /// U+FFFD). The same in both cores, so no table of Unicode decides it.
  static List<String> words(String folded) {
    final out = <String>[];
    final word = StringBuffer();
    for (final c in folded.runes) {
      if (_wordChar(c)) {
        word.writeCharCode(c);
      } else if (word.isNotEmpty) {
        out.add(word.toString());
        word.clear();
      }
    }
    if (word.isNotEmpty) out.add(word.toString());
    return out;
  }

  /// Whether [c] is part of a word for [words].
  static bool _wordChar(int c) {
    if (c < 0x80) {
      return (c >= 0x30 && c <= 0x39) || (c >= 0x61 && c <= 0x7A);
    }
    return c >= 0xC0 &&
        c != 0xD7 &&
        c != 0xF7 &&
        !(c >= 0x2000 && c <= 0x2BFF) &&
        !(c >= 0x3000 && c <= 0x303F) &&
        !(c >= 0xFE10 && c <= 0xFE6F) &&
        !(c >= 0xFF00 && c <= 0xFF0F) &&
        !(c >= 0x1F000 && c <= 0x1FAFF) &&
        c != 0xFFFD;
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

  late final Tallies _tallies = Tallies(store);
  late final Sessions _sessions = Sessions(store);

  /// The kind Grooming reads [note] as: `plain`, a Checklist, a Shopping
  /// List, a Login or a Person (obf-1274); null for a Tally, a Session and
  /// a kind this version does not know, which Grooming leaves alone.
  String? kindOf(Note note) {
    if (_tallies.isTally(note.id) || _sessions.isSessionNote(note.id)) {
      return null;
    }
    return switch (note.listKind) {
      null => Grooming._plain,
      ChecklistKeys.checklist ||
      ShoppingKeys.shopping ||
      LoginKeys.login ||
      PersonKeys.person => note.listKind,
      _ => null,
    };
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
    final kinds = <String, String>{};
    for (final note in notes) {
      if (kindOf(note) case final kind?) kinds[note.id] = kind;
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
    final persons = PersonNotes(store);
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
            person: kind == PersonKeys.person ? persons.byNote(note.id) : null,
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
  /// text stays too, the Lines in their order, a Login's fields, its
  /// secrets among them, and a Person's fields (obf-1274), so that keeping
  /// one loses nothing.
  final String key;

  /// It holds nothing: no text as it reads, no photo, recording or file,
  /// no Line and no field of a Login; a Person never does.
  final bool empty;

  /// A Checklist with Lines, each of them checked.
  final bool allChecked;

  /// It has a photo, a recording or a file, or one removed whose text
  /// stays.
  final bool blobs;

  /// Its kind, as [_Read.kindOf] names it.
  final String kind;

  const _Content(this.key, this.empty, this.allChecked, this.blobs, this.kind);

  factory _Content.of(
    Note note,
    String kind, {
    required List<_Line> lines,
    required Login? login,
    PersonNote? person,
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
    final personFields = person == null
        ? null
        : [
            person.prefix,
            person.givenName,
            person.middleName,
            person.familyName,
            person.suffix,
            person.birthday?.value,
            [for (final p in person.phones) p.toJson()],
            [for (final e in person.emails) e.toJson()],
            [for (final a in person.addresses) a.toJson()],
            person.company,
            person.role,
            person.website,
            person.photo,
          ];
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
        ?personFields,
      ]),
      Grooming.normal(note.visibleText).isEmpty &&
          !hasBlobs &&
          lines.isEmpty &&
          noLogin &&
          person == null,
      kind == ChecklistKeys.checklist &&
          lines.isNotEmpty &&
          lines.every((line) => line.checked),
      hasBlobs,
      kind,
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

/// What the older versions and the subjects read of a Plain Note's text
/// (obf-1210): its text as it reads ([Note.visibleText]).
class _Text {
  /// Its lines, each without the blanks and control characters of ASCII
  /// at its ends, those left empty and those said before left out.
  final List<String> lines;

  /// [lines] as a set.
  final Set<String> lineSet;

  /// Its first line folded ([Findings.fold]), its words ([Grooming.words])
  /// apart by one blank: what a title is compared by.
  final String title;

  /// The titles of the Notes its first line names it a copy of
  /// ([Grooming.uncopied]): as it is and, for a conflict's copy, without
  /// the date at its end, those left empty out; none when it is named as
  /// no copy.
  final List<String> copyOf;

  /// Its tags in lower case, sorted and apart by a blank, when it has two
  /// or more; else null.
  final String? tags;

  const _Text(this.lines, this.lineSet, this.title, this.copyOf, this.tags);

  factory _Text.of(Note note) {
    final visible = note.visibleText;
    final lines = <String>[];
    final lineSet = <String>{};
    for (final line
        in visible
            .replaceAll('\r\n', '\n')
            .replaceAll('\r', '\n')
            .split('\n')) {
      final trimmed = Grooming._trimmed(line);
      if (trimmed.isNotEmpty && lineSet.add(trimmed)) lines.add(trimmed);
    }
    final name = lines.isEmpty ? '' : Findings.fold(lines.first);
    final title = Grooming.words(name).join(' ');
    final copyOf = <String>[];
    if (Grooming.uncopied(name) case final base?) {
      // Only a conflict's copy has the date of the conflict at its end.
      final conflict = name.contains('conflict') || name.contains('konflikt');
      for (final stem in [base, if (conflict) Grooming._undated(base)]) {
        final key = Grooming.words(stem).join(' ');
        if (key.isNotEmpty && !copyOf.contains(key)) copyOf.add(key);
      }
    }
    final found = {
      for (final tag in TagTree.tagsIn(note.textFormat, note.shownText))
        tag.tag,
    };
    return _Text(
      lines,
      lineSet,
      title,
      copyOf,
      found.length < 2 ? null : (found.toList()..sort()).join(' '),
    );
  }
}
