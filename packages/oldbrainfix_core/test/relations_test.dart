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
}
