import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// The Relations between Notes (obf-1237); the `relations` fixture
/// checks the Rust core reads them alike.
void main() {
  late Store store;
  late Notes notes;
  late Relations relations;
  var now = DateTime.utc(2026, 12, 6, 8);

  setUp(() {
    now = DateTime.utc(2026, 12, 6, 8);
    store = Store.inMemory(clock: () => now);
    notes = Notes(store);
    relations = Relations(store);
  });
  tearDown(() => store.close());

  String capture(String text, {String? place}) {
    now = now.add(const Duration(minutes: 1));
    return notes.capture(text, place: place).id;
  }

  List<(String, bool, String)> shown(String id, {Set<String>? closed}) => [
    for (final r in relations.of(id, closed: closed ?? const {}))
      (r.relation.kind, r.outgoing, r.other.id),
  ];

  test('both Notes show a Relation, each in its direction', () {
    final trip = capture('Trip');
    final day = capture('Day one');
    final id = relations.relate(
      day,
      trip,
      RelationKinds.partOf,
      note: 'The first day',
    );
    expect(shown(day), [(RelationKinds.partOf, true, trip)]);
    expect(shown(trip), [(RelationKinds.partOf, false, day)]);
    expect(relations.of(trip).single.relation.note, 'The first day');
    expect(
      store.current(day, RelationKeys.of(id)),
      '{"kind":"oldbrainfix.part_of","note":"The first day",'
      '"target":"$trip"}',
    );
    relations.remove(day, id);
    expect(shown(day), isEmpty);
    expect(shown(trip), isEmpty);
  });

  test('a Relation to a Note in the trash, merged or in a closed Area is '
      'not shown', () {
    final area = Places(store).addArea('Health').id;
    final trip = capture('Trip');
    final day = capture('Day one');
    final physio = capture('Physio', place: area);
    relations.relate(trip, day, RelationKinds.related);
    relations.relate(trip, physio, RelationKinds.about);
    expect(shown(trip, closed: {area}), [(RelationKinds.related, true, day)]);
    notes.trash(day);
    expect(shown(trip), [(RelationKinds.about, true, physio)]);
    notes.restore(day);
    notes.merge(day, physio);
    expect(shown(trip), [(RelationKinds.about, true, physio)]);
    expect(shown(day), isEmpty);
    notes.undoMerge(day);
    expect(shown(trip).length, 2);
  });

  test('a kind no app here knows is kept and shown by its name', () {
    final trip = capture('Trip');
    final pet = capture('Rex');
    store.append(
      trip,
      RelationKeys.of('x'),
      '{"kind":"org.example.pet","target":"$pet","more":1}',
    );
    store.append(trip, RelationKeys.of('y'), 'not json');
    expect(shown(pet), [('org.example.pet', false, trip)]);
  });

  test('what may not be related is refused', () {
    final trip = capture('Trip');
    final day = capture('Day one');
    relations.relate(day, trip, RelationKinds.partOf);
    for (final (note, other, kind) in [
      (day, trip, RelationKinds.partOf),
      (day, day, RelationKinds.related),
      (day, 'note:gone', RelationKinds.related),
      (day, trip, 'related'),
    ]) {
      expect(
        () => relations.relate(note, other, kind),
        throwsArgumentError,
        reason: '$note $other $kind',
      );
    }
    expect(
      () => relations.relate(
        trip,
        day,
        RelationKinds.related,
        note: 'x' * (RelationKeys.maxNoteBytes + 1),
      ),
      throwsArgumentError,
    );
    expect(RelationKinds.all.every(RelationKinds.isName), isTrue);
  });

  group('editing a Relation (obf-1352)', () {
    test('changes its kind and its note, its other Note staying', () {
      final trip = capture('Trip');
      final day = capture('Day one');
      final id = relations.relate(day, trip, RelationKinds.related);
      expect(relations.mayEdit(day), isTrue);
      relations.edit(day, id, RelationKinds.partOf, note: 'The first day');
      expect(
        store.current(day, RelationKeys.of(id)),
        '{"kind":"oldbrainfix.part_of","note":"The first day",'
        '"target":"$trip"}',
      );
      expect(shown(trip), [(RelationKinds.partOf, false, day)]);
      // The same again writes nothing.
      final length = store.allEntries().length;
      relations.edit(day, id, RelationKinds.partOf, note: 'The first day');
      expect(store.allEntries().length, length);
    });

    test('a kind another app wrote may keep its name', () {
      final trip = capture('Trip');
      final day = capture('Day one');
      store.append(
        day,
        RelationKeys.of('x1'),
        '{"kind":"Some kind","note":"","target":"$trip"}',
      );
      relations.edit(day, 'x1', 'Some kind', note: 'Kept');
      expect(relations.heldBy(day).single.kind, 'Some kind');
      expect(relations.heldBy(day).single.note, 'Kept');
      expect(
        () => relations.edit(day, 'x1', 'another kind'),
        throwsArgumentError,
      );
    });

    test('what may not be changed is refused', () {
      final trip = capture('Trip');
      final day = capture('Day one');
      final id = relations.relate(day, trip, RelationKinds.related);
      relations.relate(day, trip, RelationKinds.about);
      for (final (holder, relationId, kind, note) in [
        (day, 'gone', RelationKinds.met, ''),
        (trip, id, RelationKinds.met, ''),
        (day, id, RelationKinds.about, ''),
        (day, id, 'related', ''),
        (day, id, RelationKinds.met, 'x' * (RelationKeys.maxNoteBytes + 1)),
      ]) {
        expect(
          () => relations.edit(holder, relationId, kind, note: note),
          throwsArgumentError,
          reason: '$holder $relationId $kind',
        );
      }
      expect(
        relations.heldBy(day).firstWhere((r) => r.id == id).kind,
        RelationKinds.related,
      );
    });
  });

  group('parts as one document (obf-1238)', () {
    List<String> parts(String id) => [
      for (final r in relations.partsOf(id)) r.other.id,
    ];

    test('show oldest first until ordered, then in the order', () {
      final trip = capture('Trip');
      final day1 = capture('Day one');
      final day2 = capture('Day two');
      final anna = capture('Anna');
      relations.relate(day2, trip, RelationKinds.partOf);
      relations.relate(day1, trip, RelationKinds.partOf);
      relations.relate(trip, anna, RelationKinds.met);
      expect(parts(trip), [day1, day2]);
      expect([for (final r in relations.relatedOf(trip)) r.other.id], [anna]);
      relations.orderParts(trip, [day2, day1]);
      expect(parts(trip), [day2, day1]);
      expect(relations.partsOrderOf(trip), [day2, day1]);
      // A new part goes after those ordered.
      final day3 = capture('Day three');
      relations.relate(day3, trip, RelationKinds.partOf);
      expect(parts(trip), [day2, day1, day3]);
    });

    test('a part left out of an order keeps its place', () {
      final trip = capture('Trip');
      final a = capture('A');
      final b = capture('B');
      final c = capture('C');
      for (final part in [a, b, c]) {
        relations.relate(part, trip, RelationKinds.partOf);
      }
      relations.orderParts(trip, [c, a, b]);
      relations.orderParts(trip, [b, a]);
      expect(relations.partsOrderOf(trip), [c, b, a]);
      final length = store.allEntries().length;
      relations.orderParts(trip, [b, a]);
      expect(store.allEntries().length, length);
      expect(
        () => relations.orderParts(trip, [a, a]),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => relations.orderParts(trip, [trip]),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}
