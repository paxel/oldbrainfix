import 'backlinks.dart';
import 'grooming.dart';
import 'hidden_from_ai.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'person_notes.dart';
import 'relations.dart';
import 'routines.dart';
import 'shared_areas.dart';
import 'store.dart';
import 'text_tags.dart';

/// What the user takes of a field two Persons hold differently when they
/// are joined (obf-1281): the kept Person's value, the other's, or both
/// where the field can hold two ([JoinFields.offersBoth]).
enum JoinPick { left, right, both }

/// The fields Join compares one by one (obf-1281), in the order its page
/// shows them: the Name and the Description of the Note, the picture,
/// then a Person's fields of one value. Phones, emails and postal
/// addresses are combined and never asked about.
abstract final class JoinFields {
  /// The Note's Name, its first line.
  static const name = 'name';

  /// The Note's Description, the rest of its text.
  static const description = 'description';

  /// The Person's picture (obf-1319), by the hash of its photo.
  static const picture = PersonKeys.photo;

  static const all = [
    name,
    description,
    picture,
    PersonKeys.prefix,
    PersonKeys.givenName,
    PersonKeys.middleName,
    PersonKeys.familyName,
    PersonKeys.suffix,
    PersonKeys.birthday,
    PersonKeys.company,
    PersonKeys.role,
    PersonKeys.website,
  ];

  /// Whether [field] can keep both values: the Name keeps the other
  /// name as the first line of the Description, the Description both
  /// texts, one after the other.
  static bool offersBoth(String field) => field == name || field == description;
}

/// A field two Persons hold differently (obf-1281): both have a value,
/// and they are not the same. [left] is the kept Person's, [right] the
/// other's; a birthday as stored, `YYYY-MM-DD` or `--MM-DD`.
class JoinDifference {
  final String field;
  final String left;
  final String right;

  const JoinDifference(this.field, this.left, this.right);

  bool get offersBoth => JoinFields.offersBoth(field);
}

/// One value a Join wrote: [entity]'s [field] held [before] and was
/// given [after].
class JoinWrite {
  final String entity;
  final String field;
  final String? before;
  final String? after;

  const JoinWrite(this.entity, this.field, this.before, this.after);
}

/// What a Join did (obf-1281), for its Undo: the Person kept, the one
/// moved to the trash, every value it wrote in order but the trash and
/// the birthday, and the kept Person's birthday before when the Join
/// changed it.
class JoinDone {
  final String keep;
  final String gone;
  final List<JoinWrite> writes;
  final bool birthdayChanged;
  final String? birthdayBefore;

  const JoinDone({
    required this.keep,
    required this.gone,
    required this.writes,
    this.birthdayChanged = false,
    this.birthdayBefore,
  });
}

/// Why two Persons may not be joined ([PersonJoin.refusal]).
enum JoinRefusal {
  /// The same Person twice.
  same,

  /// One of them is no Person, or one this Device may not change.
  mayNotChange,

  /// They sit in different Areas, one of them a Shared Area.
  sharedArea,

  /// One is Hidden from AI and the other is shared.
  hiddenFromAi,
}

/// Joining two Persons that are one into one, field by field (obf-1281,
/// ADR 0087), the same in both cores (`person_join.rs`). The kept
/// Person takes the values picked of the fields both hold differently,
/// the other's where it has none, and the phones, emails and postal
/// addresses of both, each once; the other moves to the trash, its
/// Routines and Reminders, its Relations and the app links to it moved
/// to the kept one first.
class PersonJoin {
  final Store store;

  PersonJoin(this.store);

  /// Whether this Device may join the Person [gone] into the Person
  /// [keep]: two Persons in the lists it may change ([PersonNotes.
  /// mayChange]), in one Area or neither in a Shared Area, and nothing
  /// Hidden from AI meeting a Shared Area, as Merge refuses it.
  bool mayJoin(String keep, String gone) => refusal(keep, gone) == null;

  /// Why the Person [gone] may not be joined into the Person [keep] here,
  /// or null when [mayJoin]: the reason the screens give.
  JoinRefusal? refusal(String keep, String gone) {
    if (keep == gone) return JoinRefusal.same;
    final persons = PersonNotes(store);
    if (!persons.mayChange(keep) || !persons.mayChange(gone)) {
      return JoinRefusal.mayNotChange;
    }
    // Hidden first: a hidden Note never goes to a Shared Area to meet
    // the other there.
    try {
      Notes(store).refuseHiddenMerge([gone], keep);
    } on HiddenFromAiRefused {
      return JoinRefusal.hiddenFromAi;
    }
    final (a, b) = (store.areaOf(keep), store.areaOf(gone));
    if (a != b &&
        ((a != null && store.isShared(a)) ||
            (b != null && store.isShared(b)))) {
      return JoinRefusal.sharedArea;
    }
    return null;
  }

  /// The fields the Persons [keep] and [gone] hold differently, in the
  /// order of [JoinFields.all]: those where both have a value and the
  /// values differ. Empty for two Persons that are the same but for
  /// their phones, emails and postal addresses, which a Join combines
  /// without asking.
  List<JoinDifference> differences(String keep, String gone) {
    final left = _values(keep);
    final right = _values(gone);
    return [
      for (final field in JoinFields.all)
        if ((left[field], right[field]) case (final l?, final r?) when l != r)
          JoinDifference(field, l, r),
    ];
  }

  /// Joins the Person [gone] into the Person [keep], in one batch: each
  /// field of [JoinFields.all] takes what [picks] says, [JoinPick.left]
  /// where it says nothing, or the one value there is; the phones, emails
  /// and postal addresses are the kept Person's followed by the other's
  /// not among them, a phone number the same by its digits and `+`, an
  /// email address by its ASCII letters in either case, a postal address
  /// by all its parts but the label. A tag of either text that the
  /// joined text lacks goes on a last line of the Description. Then the
  /// other's Routines and Reminders but its birthday ones move to the
  /// kept Person where this Device may change them, the Relations it holds and those pointing at it are
  /// held by or point at the kept one, but those between the two and
  /// those the kept one holds already, every app link to it in the texts
  /// this Device may change points at the kept one, and the other moves
  /// to the trash with its birthday Routines. A changed birthday moves
  /// the kept Person's birthday Routine as entering it does. Throws a
  /// [StateError] unless [mayJoin].
  JoinDone join(
    String keep,
    String gone, {
    Map<String, JoinPick> picks = const {},
  }) {
    if (!mayJoin(keep, gone)) {
      throw StateError('$gone may not be joined into $keep here');
    }
    final notes = Notes(store);
    final persons = PersonNotes(store);
    final left = _values(keep);
    final right = _values(gone);
    String? pick(String field) {
      final (l, r) = (left[field], right[field]);
      if (l == null) return r;
      if (r == null || l == r) return l;
      return picks[field] == JoinPick.right ? r : l;
    }

    // The Name and the Description, the tags of both kept.
    final name = pick(JoinFields.name) ?? '';
    var description = switch ((
      left[JoinFields.description],
      right[JoinFields.description],
    )) {
      (final l?, final r?)
          when l != r && picks[JoinFields.description] == JoinPick.both =>
        '$l\n$r',
      _ => pick(JoinFields.description) ?? '',
    };
    if ((left[JoinFields.name], right[JoinFields.name])
        case (final l?, final r?)
        when l != r && picks[JoinFields.name] == JoinPick.both) {
      description = description.isEmpty ? r : '$r\n$description';
    }
    final keptNote = notes.byId(keep);
    final goneNote = notes.byId(gone);
    if (keptNote == null || goneNote == null) {
      throw StateError('$gone may not be joined into $keep here');
    }
    final have = {
      for (final t in TextTags.find(NoteKinds.join(name, description))) t.tag,
    };
    final missing = <String>[];
    for (final text in [keptNote.shownText, goneNote.shownText]) {
      for (final t in TextTags.find(text)) {
        if (have.add(t.tag)) missing.add(text.substring(t.start, t.end));
      }
    }
    if (missing.isNotEmpty) {
      final line = missing.join(' ');
      description = description.isEmpty ? line : '$description\n$line';
    }
    final text = NoteKinds.join(name, description);

    final a = persons.byNote(keep);
    final b = persons.byNote(gone);
    if (a == null || b == null) {
      throw StateError('$gone may not be joined into $keep here');
    }
    final writes = <JoinWrite>[];
    void track(String entity, String field, void Function() write) {
      final before = store.current(entity, field);
      write();
      final after = store.current(entity, field);
      if (after != before) writes.add(JoinWrite(entity, field, before, after));
    }

    void put(String entity, String field, String? value) =>
        track(entity, field, () => store.append(entity, field, value));

    final birthdayBefore = store.current(keep, PersonKeys.birthday);
    final birthday = pick(PersonKeys.birthday);
    final picture = pick(JoinFields.picture);
    final routines = Routines(store);
    final relations = Relations(store);
    final moving = [
      for (final routine in routines.ofNote(gone))
        if (store.current(routine.id, RoutineKeys.birthday) == null &&
            store.mayChangeRoutine(routine.id))
          routine.id,
    ]..sort();
    final heldByGone = relations.heldBy(gone);
    final pointing = [
      for (final r in relations.pointingAt(gone))
        if (r.holder != gone)
          (
            r,
            relations
                .heldBy(r.holder)
                .any((o) => o.kind == r.kind && o.target == keep),
          ),
    ];
    final held = {for (final r in relations.heldBy(keep)) (r.kind, r.target)};
    final linking = <String>{
      for (final note in Backlinks(store).to(gone))
        if (note.id != gone) note.id,
    }.toList()..sort();
    final linkingSections = notes.sectionsOf(linking);
    final grooming = Grooming(store);
    store.batch(() {
      if (text != keptNote.shownText) {
        track(keep, NoteKeys.text, () => notes.edit(keep, text));
      }
      for (final field in PersonKeys.lines) {
        track(keep, field, () => persons.setText(keep, field, pick(field)));
      }
      track(
        keep,
        PersonKeys.phones,
        () => persons.setPhones(keep, _phones(a.phones, b.phones)),
      );
      track(
        keep,
        PersonKeys.emails,
        () => persons.setEmails(keep, _emails(a.emails, b.emails)),
      );
      track(
        keep,
        PersonKeys.addresses,
        () => persons.setAddresses(keep, _addresses(a.addresses, b.addresses)),
      );
      if (birthday != birthdayBefore) {
        persons.setBirthday(keep, Birthday.parse(birthday));
      }

      // The other's picture goes along as a photo, the one picked the
      // picture (obf-1319).
      if (b.photo case final other? when !keptNote.photos.contains(other)) {
        put(keep, NoteKeys.photo(other), NoteKeys.photoAdded);
      }
      if (picture != null && b.photo != null) {
        track(keep, PersonKeys.photo, () => persons.setPhoto(keep, picture));
      }

      // The Routines and Reminders, but the birthday ones.
      for (final id in moving) {
        put(id, RoutineKeys.note, keep);
      }
      if (moving.isNotEmpty && !keptNote.spawned) {
        put(keep, NoteKeys.spawned, store.clock().toUtc().toIso8601String());
      }

      // The Relations it holds, and those pointing at it.
      for (final r in heldByGone) {
        if (r.target != keep && held.add((r.kind, r.target))) {
          put(
            keep,
            RelationKeys.of(r.id),
            Relation.value(r.kind, r.target, r.note),
          );
        }
        put(gone, RelationKeys.of(r.id), null);
      }
      for (final (r, already) in pointing) {
        if (r.holder == keep) {
          put(keep, RelationKeys.of(r.id), null);
          continue;
        }
        if (!store.mayChange(r.holder)) continue;
        put(
          r.holder,
          RelationKeys.of(r.id),
          already ? null : Relation.value(r.kind, keep, r.note),
        );
      }

      // The app links to it.
      for (final id in linking) {
        if (store.mayChange(id)) {
          track(id, NoteKeys.text, () => grooming.relink(id, {gone}, keep));
        }
        for (final section in linkingSections[id] ?? const <Section>[]) {
          if (notes.mayEditSection(section.id)) {
            track(
              section.id,
              NoteKeys.text,
              () => grooming.relink(section.id, {gone}, keep),
            );
          }
        }
      }
      routines.trashNote(gone);
    });
    return JoinDone(
      keep: keep,
      gone: gone,
      writes: writes,
      birthdayChanged: birthday != birthdayBefore,
      birthdayBefore: birthdayBefore,
    );
  }

  /// Whether the Join [done] can still be undone here: the kept Person
  /// is one this Device may change and the other is in the trash.
  bool mayUndo(JoinDone done) =>
      PersonNotes(store).mayChange(done.keep) &&
      (Notes(store).byId(done.gone)?.isTrashed ?? false);

  /// Undoes the Join [done] in one batch, as far as it still can be: the
  /// other Person comes back from the trash with its birthday Routines,
  /// every value the Join wrote that still holds what it wrote goes back
  /// to what it held before, last first, and a birthday the Join changed
  /// goes back with its Routine. Does nothing unless [mayUndo].
  void undo(JoinDone done) {
    if (!mayUndo(done)) return;
    store.batch(() {
      Routines(store).restoreNote(done.gone);
      for (final w in done.writes.reversed) {
        if (store.current(w.entity, w.field) == w.after) {
          store.append(w.entity, w.field, w.before);
        }
      }
      if (done.birthdayChanged) {
        PersonNotes(store)
            .setBirthday(done.keep, Birthday.parse(done.birthdayBefore));
      }
    });
  }

  /// The values of the Person [noteId] Join compares, by field, each
  /// without the empty ones: its Name and Description, the hash of its
  /// picture, its fields of one line and its birthday as stored.
  Map<String, String> _values(String noteId) {
    final note = Notes(store).byId(noteId);
    final person = PersonNotes(store).byNote(noteId);
    if (note == null || person == null) return const {};
    final text = note.shownText;
    final values = <String, String?>{
      JoinFields.name: NoteKinds.name(text),
      JoinFields.description: NoteKinds.description(text),
      JoinFields.picture: person.photo,
      PersonKeys.prefix: person.prefix,
      PersonKeys.givenName: person.givenName,
      PersonKeys.middleName: person.middleName,
      PersonKeys.familyName: person.familyName,
      PersonKeys.suffix: person.suffix,
      PersonKeys.birthday: person.birthday?.value,
      PersonKeys.company: person.company,
      PersonKeys.role: person.role,
      PersonKeys.website: person.website,
    };
    return {
      for (final MapEntry(:key, :value) in values.entries)
        if (value != null && value.isNotEmpty) key: value,
    };
  }

  /// The phones of [a] followed by those of [b] whose number is not among
  /// them by its digits and `+` ([_digits]).
  static List<PersonPhone> _phones(List<PersonPhone> a, List<PersonPhone> b) {
    final seen = <String>{};
    return [
      for (final p in [...a, ...b])
        if (seen.add(_digits(p.number))) p,
    ];
  }

  static List<PersonEmail> _emails(List<PersonEmail> a, List<PersonEmail> b) {
    final seen = <String>{};
    return [
      for (final e in [...a, ...b])
        if (seen.add(_asciiLower(PersonNotes.trimmed(e.address)))) e,
    ];
  }

  static List<PersonAddress> _addresses(
    List<PersonAddress> a,
    List<PersonAddress> b,
  ) {
    final seen = <String>{};
    return [
      for (final x in [...a, ...b])
        if (seen.add(
          [
            PersonNotes.streetOf(x.street),
            for (final part in [x.postalCode, x.locality, x.region, x.country])
              PersonNotes.trimmed(part),
          ].join('\u0000'),
        ))
          x,
    ];
  }

  /// The digits and `+` of the phone number [number], or the number
  /// trimmed when it has none.
  static String _digits(String number) {
    final kept = String.fromCharCodes([
      for (final c in number.codeUnits)
        if ((c >= 0x30 && c <= 0x39) || c == 0x2B) c,
    ]);
    return kept.isEmpty ? PersonNotes.trimmed(number) : kept;
  }

  static String _asciiLower(String text) => String.fromCharCodes([
    for (final c in text.codeUnits) c >= 0x41 && c <= 0x5A ? c | 0x20 : c,
  ]);
}
