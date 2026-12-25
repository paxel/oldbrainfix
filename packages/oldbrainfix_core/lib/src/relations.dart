import 'dart:convert';

import 'notes.dart';
import 'places.dart';
import 'shared_areas.dart';
import 'store.dart';

/// Where the Relations of a Note lie in the log (obf-1237, ADR 0072).
abstract final class RelationKeys {
  /// One field per Relation on the Note that holds it,
  /// `relation:<relation id>`, as AXT's relations of a record (AXT
  /// `spec/fields.md`, section 11): JSON of its [kind], its [note] and its
  /// [target], keys sorted; null once it was removed. A field of the
  /// Note, so it syncs and is judged as any edit of it (ADR 0013).
  static const prefix = 'relation:';

  static String of(String relationId) => '$prefix$relationId';

  /// The kind, a name in a namespace as AXT writes it ([RelationKinds]).
  static const kind = 'kind';

  /// The free text about the Relation; empty for none.
  static const note = 'note';

  /// The id of the Note it points at, `note:<id>`.
  static const target = 'target';

  /// The most bytes of a Relation's note and of its kind, and the most
  /// Relations one Note holds, as AXT's limits (`fields.relation_note`,
  /// `fields.relation_name`, `fields.relations`).
  static const maxNoteBytes = 4096;
  static const maxKindBytes = 256;
  static const maxPerNote = 256;

  /// The order of a Note's parts as one document shows them (obf-1238,
  /// ADR 0073), on the Note they are part of: their Note ids joined by
  /// `,`, as a Session's pool; null for none. A field of that Note, so it
  /// syncs and is judged as any edit of it. Not under [prefix]: it is no
  /// Relation.
  static const partsOrder = 'parts:order';
}

/// The kinds of Relations the app makes (obf-1237, Q23), each read from
/// the Note that holds it to the Note it points at. A kind from another
/// app that the app does not know is kept and shown by its name.
abstract final class RelationKinds {
  /// The two are related; AXT's own kind. The same both ways.
  static const related = 'axt.related';

  /// The holder is part of the target, which has it as a part.
  static const partOf = 'oldbrainfix.part_of';

  /// The holder is about the target, which is written about in it.
  static const about = 'oldbrainfix.about';

  /// The holder met the target; the same both ways.
  static const met = 'oldbrainfix.met';

  /// The holder follows the target, which is followed by it.
  static const follows = 'oldbrainfix.follows';

  /// The holder, a Person, holds the target, a bank account kept as an
  /// Account, which is held by it (obf-1363, ADR 0092).
  static const holds = 'oldbrainfix.holds';

  /// The kinds the app makes, in the order it offers and shows them.
  static const all = [related, partOf, about, met, follows, holds];

  /// Whether [kind] is a name AXT takes as a Relation's kind: names of
  /// ASCII letters, digits and `_`, each starting with a letter or `_`,
  /// at least two joined by `.`, at most [RelationKeys.maxKindBytes].
  static bool isName(String kind) {
    if (kind.length > RelationKeys.maxKindBytes || !kind.contains('.')) {
      return false;
    }
    return kind.split('.').every(_avroName.hasMatch);
  }

  static final _avroName = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
}

/// A Relation as the log holds it: [holder] points at [target] as
/// [kind], with [note].
class Relation {
  /// The Relation's own id, without [RelationKeys.prefix].
  final String id;
  final String holder;
  final String target;
  final String kind;
  final String note;

  const Relation({
    required this.id,
    required this.holder,
    required this.target,
    required this.kind,
    required this.note,
  });

  /// The value of its field ([RelationKeys.prefix]).
  static String value(String kind, String target, String note) => jsonEncode({
    RelationKeys.kind: kind,
    RelationKeys.note: note,
    RelationKeys.target: target,
  });

  /// The Relation [id] held by [holder] as [value] stores it, or null for
  /// a value that is none: not a JSON object, or without a [kind] or a
  /// [target] naming a Note. Keys it does not know are ignored; a [note]
  /// that is no text reads as none.
  static Relation? read(String holder, String id, String? value) {
    if (value == null) return null;
    final Object? json;
    try {
      json = jsonDecode(value);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, Object?>) return null;
    final kind = json[RelationKeys.kind];
    final target = json[RelationKeys.target];
    if (kind is! String || kind.isEmpty) return null;
    if (target is! String || !target.startsWith('note:') || target == holder) {
      return null;
    }
    final note = json[RelationKeys.note];
    return Relation(
      id: id,
      holder: holder,
      target: target,
      kind: kind,
      note: note is String ? note : '',
    );
  }
}

/// A Relation as one of its Notes shows it: [outgoing] when that Note
/// holds it, so it reads the kind's way from the holder, else the other
/// way; [other] is the Note at its other end.
class ShownRelation {
  final Relation relation;
  final bool outgoing;
  final Note other;

  const ShownRelation(this.relation, this.outgoing, this.other);
}

/// The Relations between Notes (obf-1237, ADR 0072), the same in both
/// cores (`relations.rs`). A Note holds its Relations as fields of its
/// own; both Notes show each one. Read from the log and kept until it
/// changes. A Relation is shown only while both of its Notes are neither
/// in the trash nor merged and this reader may see them: a Note of a
/// Shared Area it is no member of is none this store reads (ADR 0013),
/// one Hidden from AI none for the AI, and one filed into an Area of
/// `closed`, the locked Areas not open now, is left out, as from every
/// list (Area Locks).
class Relations {
  final Store store;

  Relations(this.store);

  /// The Relations of the Note [noteId] as it shows them: by the kind,
  /// those the app makes in the order of [RelationKinds.all], any other
  /// after them by its name; within one kind those it holds first, then
  /// the other Note's capture, newest first, then the Relation's id and
  /// its holder's.
  /// Empty for a Note in the trash, merged, or none this reader sees.
  List<ShownRelation> of(String noteId, {Set<String> closed = const {}}) {
    final notes = Notes(store);
    final note = notes.byId(noteId);
    if (note == null || note.isTrashed || note.isMerged) return const [];
    final index = _index();
    final found = [
      for (final r in index.held[noteId] ?? const <Relation>[]) (r, true),
      for (final r in index.pointing[noteId] ?? const <Relation>[]) (r, false),
    ];
    if (found.isEmpty) return const [];
    final others = notes.byIds([
      for (final (r, outgoing) in found) outgoing ? r.target : r.holder,
    ]);
    final places = Places(store);
    final out = <ShownRelation>[];
    for (final (r, outgoing) in found) {
      final other = others[outgoing ? r.target : r.holder];
      if (other == null || other.isTrashed || other.isMerged) continue;
      final place = other.place;
      if (place != null &&
          closed.contains(places.topicById(place)?.areaId ?? place)) {
        continue;
      }
      out.add(ShownRelation(r, outgoing, other));
    }
    out.sort((a, b) {
      final byKind = _kindRank(a.relation.kind, b.relation.kind);
      if (byKind != 0) return byKind;
      if (a.outgoing != b.outgoing) return a.outgoing ? -1 : 1;
      final byCapture = b.other.captured.compareTo(a.other.captured);
      if (byCapture != 0) return byCapture;
      final byId = a.relation.id.compareTo(b.relation.id);
      return byId != 0 ? byId : a.relation.holder.compareTo(b.relation.holder);
    });
    return out;
  }

  /// The parts of the Note [noteId] as one document shows them under it
  /// (obf-1238, ADR 0073): the Notes holding a Relation
  /// [RelationKinds.partOf] to it that [of] shows, each once, by its
  /// Relation of the lowest id. Those [RelationKeys.partsOrder] names
  /// come first in its order, the others after them by their capture,
  /// oldest first, then their id.
  List<ShownRelation> partsOf(String noteId, {Set<String> closed = const {}}) {
    final seen = <String>{};
    final parts = [
      for (final r in of(noteId, closed: closed))
        if (!r.outgoing &&
            r.relation.kind == RelationKinds.partOf &&
            seen.add(r.other.id))
          r,
    ];
    if (parts.length < 2) return parts;
    final rank = <String, int>{};
    for (final id in partsOrderOf(noteId)) {
      rank.putIfAbsent(id, () => rank.length);
    }
    parts.sort((a, b) {
      final ra = rank[a.other.id];
      final rb = rank[b.other.id];
      if (ra != null || rb != null) {
        if (ra == null) return 1;
        if (rb == null) return -1;
        return ra.compareTo(rb);
      }
      final byCapture = a.other.captured.compareTo(b.other.captured);
      return byCapture != 0 ? byCapture : a.other.id.compareTo(b.other.id);
    });
    return parts;
  }

  /// The Relations of the Note [noteId] that [of] shows apart from its
  /// parts ([partsOf]): what its "Related" row lists (obf-1238).
  List<ShownRelation> relatedOf(
    String noteId, {
    Set<String> closed = const {},
  }) => [
    for (final r in of(noteId, closed: closed))
      if (r.outgoing || r.relation.kind != RelationKinds.partOf) r,
  ];

  /// The Note ids [RelationKeys.partsOrder] of the Note [noteId] names,
  /// as its current value holds them, whether they are its parts or not.
  List<String> partsOrderOf(String noteId) =>
      readPartsOrder(store.current(noteId, RelationKeys.partsOrder));

  /// The Note ids a value of [RelationKeys.partsOrder] names, in its
  /// order; an empty name is none.
  static List<String> readPartsOrder(String? value) => [
    for (final id in (value ?? '').split(','))
      if (id.isNotEmpty) id,
  ];

  /// Whether this Device may set the order of the parts of the Note
  /// [noteId]: it is neither in the trash nor merged and this Device may
  /// change it.
  bool mayOrderParts(String noteId) {
    final note = Notes(store).byId(noteId);
    return note != null &&
        !note.isTrashed &&
        !note.isMerged &&
        store.mayChange(noteId);
  }

  /// Sets the order of the parts of the Note [noteId] to [order], Note
  /// ids of its parts ([partsOf]) as this reader sees them. The ids its
  /// order named before that [order] leaves out keep their places, so a
  /// part this reader does not see stays where it was; those of [order]
  /// take the places its ids had, in its order, and the rest of them go
  /// after. Writes nothing where that is the order already. Throws an
  /// [ArgumentError] for an id twice or one that is none of its parts,
  /// and where [mayOrderParts] says no.
  void orderParts(String noteId, List<String> order) {
    if (!mayOrderParts(noteId)) {
      throw ArgumentError.value(noteId, 'noteId', 'may not be changed');
    }
    final parts = {for (final r in partsOf(noteId)) r.other.id};
    final given = order.toSet();
    if (given.length != order.length || !parts.containsAll(given)) {
      throw ArgumentError.value(order, 'order', 'not its parts');
    }
    final before = partsOrderOf(noteId).toSet().toList();
    final out = <String>[];
    var next = 0;
    for (final id in before) {
      out.add(given.contains(id) ? order[next++] : id);
    }
    out.addAll(order.skip(next));
    final value = out.isEmpty ? null : out.join(',');
    if (value == store.current(noteId, RelationKeys.partsOrder)) return;
    store.append(noteId, RelationKeys.partsOrder, value);
  }

  /// The Relations the Note [noteId] holds as the log has them, whatever
  /// their other Note, by their id.
  List<Relation> heldBy(String noteId) =>
      _index().held[noteId] ?? const <Relation>[];

  /// The Relations held by any Note that point at the Note [noteId] as
  /// the log has them, by their id, then their holder's (obf-1281).
  List<Relation> pointingAt(String noteId) =>
      _index().pointing[noteId] ?? const <Relation>[];

  /// Whether the Note [noteId] may be given a Relation to the Note
  /// [otherId]: two Notes, neither in the trash nor merged, and this
  /// Device may change [noteId], which holds it, with room for one more.
  bool mayRelate(String noteId, String otherId) {
    if (noteId == otherId) return false;
    final notes = Notes(store);
    for (final id in [noteId, otherId]) {
      final note = notes.byId(id);
      if (note == null || note.isTrashed || note.isMerged) return false;
    }
    return store.mayChange(noteId) &&
        heldBy(noteId).length < RelationKeys.maxPerNote;
  }

  /// Gives the Note [noteId] a Relation of [kind] to the Note [otherId]
  /// with [note], and returns its id. Throws an [ArgumentError] for a
  /// kind that is no name ([RelationKinds.isName]), a note longer than
  /// [RelationKeys.maxNoteBytes], where [mayRelate] says no, and where
  /// [noteId] holds one of [kind] to [otherId] already.
  String relate(
    String noteId,
    String otherId,
    String kind, {
    String note = '',
  }) {
    if (!RelationKinds.isName(kind)) {
      throw ArgumentError.value(kind, 'kind', 'not a kind of Relation');
    }
    if (utf8.encode(note).length > RelationKeys.maxNoteBytes) {
      throw ArgumentError.value(note, 'note', 'too long');
    }
    if (!mayRelate(noteId, otherId)) {
      throw ArgumentError.value(otherId, 'otherId', 'may not be related');
    }
    if (heldBy(noteId).any((r) => r.target == otherId && r.kind == kind)) {
      throw ArgumentError.value(otherId, 'otherId', 'related so already');
    }
    final id = Store.newId();
    store.append(
      noteId,
      RelationKeys.of(id),
      Relation.value(kind, otherId, note),
    );
    return id;
  }

  /// Whether this Device may remove the Relations the Note [holder]
  /// holds: it may change that Note, whichever of the two shows it.
  bool mayRemove(String holder) {
    final note = Notes(store).byId(holder);
    return note != null && store.mayChange(holder);
  }

  /// Removes the Relation [relationId] the Note [holder] holds. Throws an
  /// [ArgumentError] where it holds none such, or where [mayRemove] says
  /// no.
  void remove(String holder, String relationId) {
    if (!heldBy(holder).any((r) => r.id == relationId)) {
      throw ArgumentError.value(relationId, 'relationId', 'no such Relation');
    }
    if (!mayRemove(holder)) {
      throw ArgumentError.value(holder, 'holder', 'may not be changed');
    }
    store.append(holder, RelationKeys.of(relationId), null);
  }

  /// Whether this Device may change the kind and the note of the
  /// Relations the Note [holder] holds (obf-1352): as [mayRemove].
  bool mayEdit(String holder) => mayRemove(holder);

  /// Gives the Relation [relationId] the Note [holder] holds the kind
  /// [kind] and the note [note] (obf-1352); the Note it points at stays.
  /// Writes nothing where it is so already. Throws an [ArgumentError]
  /// where it holds none such, where [mayEdit] says no, for a new kind
  /// that is no name ([RelationKinds.isName]), a note longer than
  /// [RelationKeys.maxNoteBytes], and for a new kind of which [holder]
  /// holds another one to the same Note already. A kind another app
  /// wrote may stay as it is.
  void edit(String holder, String relationId, String kind, {String note = ''}) {
    final held = heldBy(holder);
    final relation = held.where((r) => r.id == relationId).firstOrNull;
    if (relation == null) {
      throw ArgumentError.value(relationId, 'relationId', 'no such Relation');
    }
    if (!mayEdit(holder)) {
      throw ArgumentError.value(holder, 'holder', 'may not be changed');
    }
    if (kind != relation.kind && !RelationKinds.isName(kind)) {
      throw ArgumentError.value(kind, 'kind', 'not a kind of Relation');
    }
    if (utf8.encode(note).length > RelationKeys.maxNoteBytes) {
      throw ArgumentError.value(note, 'note', 'too long');
    }
    if (kind != relation.kind &&
        held.any(
          (r) =>
              r.id != relationId &&
              r.target == relation.target &&
              r.kind == kind,
        )) {
      throw ArgumentError.value(kind, 'kind', 'related so already');
    }
    if (kind == relation.kind && note == relation.note) return;
    store.append(
      holder,
      RelationKeys.of(relationId),
      Relation.value(kind, relation.target, note),
    );
  }

  /// Every Relation of the log by the Note holding it and by the Note it
  /// points at, each list by the Relation's id: kept until the log
  /// changes.
  _Index _index() => store.workedOut<_Index>(Relations, () {
    final held = <String, List<Relation>>{};
    final pointing = <String, List<Relation>>{};
    final holders = {
      for (final (entity, _) in store.fieldsWithPrefix(RelationKeys.prefix))
        if (entity.startsWith('note:')) entity,
    };
    if (holders.isEmpty) return const _Index({}, {});
    final fieldsOf = store.currentFieldsOf(holders);
    for (final holder in holders.toList()..sort()) {
      final fields = fieldsOf[holder];
      if (fields == null || fields[NoteKeys.type] != NoteKeys.typeNote) {
        continue;
      }
      final mine = <Relation>[];
      for (final MapEntry(:key, :value) in fields.entries) {
        if (!key.startsWith(RelationKeys.prefix)) continue;
        final id = key.substring(RelationKeys.prefix.length);
        if (Relation.read(holder, id, value) case final r?) mine.add(r);
      }
      if (mine.isEmpty) continue;
      mine.sort((a, b) => a.id.compareTo(b.id));
      held[holder] = mine;
      for (final r in mine) {
        (pointing[r.target] ??= []).add(r);
      }
    }
    for (final list in pointing.values) {
      list.sort((a, b) {
        final byId = a.id.compareTo(b.id);
        return byId != 0 ? byId : a.holder.compareTo(b.holder);
      });
    }
    return _Index(held, pointing);
  });

  /// The order of two kinds as [of] shows them.
  static int _kindRank(String a, String b) {
    final ra = RelationKinds.all.indexOf(a);
    final rb = RelationKinds.all.indexOf(b);
    if (ra >= 0 || rb >= 0) {
      if (ra < 0) return 1;
      if (rb < 0) return -1;
      return ra.compareTo(rb);
    }
    return a.compareTo(b);
  }
}

class _Index {
  final Map<String, List<Relation>> held;
  final Map<String, List<Relation>> pointing;

  const _Index(this.held, this.pointing);
}
