import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'ask_tools_test.dart' show ticking;
import 'people_test.dart' show device;
import 'shared_areas_test.dart' as shared show exchange, ticking;

void main() {
  late Store store;
  late Notes notes;
  late PersonNotes persons;
  late PersonJoin join;

  setUp(() {
    store = ticking();
    notes = Notes(store);
    persons = PersonNotes(store);
    join = PersonJoin(store);
  });

  String person(String text) {
    final id = notes.capture(text).id;
    persons.make(id);
    return id;
  }

  test('two Persons that are the same but for their lists differ in '
      'nothing, and their lists are combined, each once', () {
    final anna = person('Anna Schmidt');
    final copy = person('Anna Schmidt');
    persons
      ..setPhones(anna, const [PersonPhone(label: 'mobile', number: '0171 1')])
      ..setPhones(copy, const [
        PersonPhone(number: '01711'),
        PersonPhone(label: 'work', number: '030 2'),
      ])
      ..setEmails(copy, const [PersonEmail(address: 'Anna@Example.org')])
      ..setEmails(anna, const [PersonEmail(address: 'anna@example.org')]);
    expect(join.mayJoin(anna, copy), isTrue);
    expect(join.differences(anna, copy), isEmpty);
    join.join(anna, copy);
    final kept = persons.byNote(anna)!;
    expect(kept.phones, const [
      PersonPhone(label: 'mobile', number: '0171 1'),
      PersonPhone(label: 'work', number: '030 2'),
    ]);
    expect(kept.emails, const [PersonEmail(address: 'anna@example.org')]);
    expect(notes.byId(copy)!.isTrashed, isTrue);
  });

  test('the fields both hold differently are listed, and each takes its '
      'pick', () {
    final anna = person('Anna Schmidt\nYoga #friends');
    final other = person('Anni\nNeighbour #street');
    persons
      ..setText(anna, PersonKeys.company, 'Rosengarten')
      ..setText(other, PersonKeys.company, 'Gartenbau')
      ..setText(other, PersonKeys.role, 'Gärtnerin')
      ..setBirthday(other, const Birthday(month: 5, day: 3));
    expect(
      [for (final d in join.differences(anna, other)) d.field],
      [JoinFields.name, JoinFields.description, PersonKeys.company],
    );
    join.join(
      anna,
      other,
      picks: {
        JoinFields.name: JoinPick.both,
        JoinFields.description: JoinPick.left,
        PersonKeys.company: JoinPick.right,
      },
    );
    expect(
      notes.byId(anna)!.text,
      'Anna Schmidt\nAnni\nYoga #friends\n#street',
    );
    final kept = persons.byNote(anna)!;
    expect(kept.company, 'Gartenbau');
    expect(kept.role, 'Gärtnerin');
    expect(kept.birthday, const Birthday(month: 5, day: 3));
    expect(persons.birthdayRoutines(anna), hasLength(1));
  });

  test('Routines, Relations and app links move to the kept Person, and '
      'Undo takes all of it back', () {
    final anna = person('Anna');
    final other = person('Anna S.');
    persons.setBirthday(other, const Birthday(month: 1, day: 2));
    final routines = Routines(store);
    final call = routines.spawn(other, Schedule(start: Day(2026, 3, 1)));
    final relations = Relations(store);
    final tally = notes.capture('Coffee').id;
    relations.relate(tally, other, RelationKinds.met);
    final book = notes.capture('Book').id;
    relations.relate(other, book, RelationKinds.related);
    relations.relate(anna, other, RelationKinds.related);
    final linking = notes.capture('x').id;
    notes.setFormat(linking, TextFormats.markdown);
    notes.edit(linking, 'See [her](oldbrainfix://note/$other)');
    final before = notes.byId(linking)!.text;

    final done = join.join(anna, other);
    expect(routines.byId(call.id)!.noteId, anna);
    expect(
      [for (final r in relations.of(anna)) r.other.id]..sort(),
      [book, tally]..sort(),
    );
    expect(notes.byId(linking)!.text, contains('oldbrainfix://note/$anna'));
    expect(persons.byNote(anna)!.birthday, const Birthday(month: 1, day: 2));
    expect(persons.birthdayRoutines(anna), hasLength(1));
    expect(persons.birthdayRoutines(other), isEmpty);

    expect(join.mayUndo(done), isTrue);
    join.undo(done);
    expect(notes.byId(other)!.isTrashed, isFalse);
    expect(routines.byId(call.id)!.noteId, other);
    expect(notes.byId(linking)!.text, before);
    expect(persons.byNote(anna)!.birthday, isNull);
    expect(persons.birthdayRoutines(anna), isEmpty);
    expect(persons.birthdayRoutines(other), hasLength(1));
    expect([for (final r in relations.of(anna)) r.other.id], [other]);
    expect(
      [for (final r in relations.of(other)) r.other.id]..sort(),
      [anna, book, tally]..sort(),
    );
    expect(join.mayUndo(done), isFalse);
  });

  test('two pictures are a difference; the one picked is the picture and '
      'the other stays a photo of the kept Note; Undo takes it back', () {
    // obf-1319: the copies of a contact had different pictures.
    final anna = person('Anna Schmidt');
    final copy = person('Anna Schmidt');
    final mine = notes.addPhoto(
      anna,
      Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1]),
    );
    final theirs = notes.addPhoto(
      copy,
      Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 2]),
    );
    final picture = join.differences(anna, copy).single;
    expect(
      (picture.field, picture.left, picture.right),
      (JoinFields.picture, mine, theirs),
    );
    expect(picture.offersBoth, isFalse);
    final done = join.join(
      anna,
      copy,
      picks: const {JoinFields.picture: JoinPick.right},
    );
    expect(notes.byId(anna)!.photos, unorderedEquals([mine, theirs]));
    expect(persons.byNote(anna)!.photo, theirs);
    join.undo(done);
    expect(notes.byId(anna)!.photos, [mine]);
    expect(persons.byNote(anna)!.photo, mine);
  });

  test('Left keeps the kept picture, the other one a photo beside it; a '
      'picture only the other holds becomes the picture', () {
    final anna = person('Anna Schmidt');
    final copy = person('Anna Schmidt');
    final mine = notes.addPhoto(
      anna,
      Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1]),
    );
    final theirs = notes.addPhoto(
      copy,
      Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 2]),
    );
    join.join(anna, copy);
    expect(notes.byId(anna)!.photos, unorderedEquals([mine, theirs]));
    expect(persons.byNote(anna)!.photo, mine);

    final ben = person('Ben Berg');
    final benCopy = person('Ben Berg');
    final his = notes.addPhoto(
      benCopy,
      Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 3]),
    );
    expect(join.differences(ben, benCopy), isEmpty);
    join.join(ben, benCopy);
    expect(persons.byNote(ben)!.photo, his);
  });

  test('is refused for one Person and a Plain Note', () {
    final anna = person('Anna');
    final plain = notes.capture('Anna').id;
    expect(join.mayJoin(anna, anna), isFalse);
    expect(join.mayJoin(anna, plain), isFalse);
    expect(join.refusal(anna, anna), JoinRefusal.same);
    expect(join.refusal(anna, plain), JoinRefusal.mayNotChange);
    expect(() => join.join(anna, plain), throwsStateError);
  });

  test('is refused across a Shared Area and for a Person Hidden from AI '
      'in it', () {
    final clock = shared.ticking();
    final ann = device(clock, 'Ann')..renameOwnProfile('Ann');
    final ben = device(clock, 'Ben');
    final area = ann.share(Places(ann).addArea('Household').id);
    shared.exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
    final (notes, persons, join) = (
      Notes(ann),
      PersonNotes(ann),
      PersonJoin(ann),
    );
    String person(String text, {String? place}) {
      final id = notes.capture(text, place: place).id;
      persons.make(id);
      return id;
    }

    final anna = person('Anna', place: area);
    final anni = person('Anni');
    expect(join.refusal(anna, anni), JoinRefusal.sharedArea);
    expect(join.refusal(anni, anna), JoinRefusal.sharedArea);
    final annie = person('Annie', place: area);
    expect(join.refusal(anna, annie), isNull);
    // Marked before it was shared, as two own Devices apart could.
    ann.append(
      HiddenFromAiKeys.of(annie),
      HiddenFromAiKeys.hidden,
      HiddenFromAiKeys.on,
    );
    expect(join.refusal(anna, annie), JoinRefusal.hiddenFromAi);
    expect(join.refusal(annie, anna), JoinRefusal.hiddenFromAi);
    expect(() => join.join(anna, annie), throwsStateError);
    final diary = person('Diary');
    ann.setHiddenFromAi(diary, true);
    expect(join.refusal(anna, diary), JoinRefusal.hiddenFromAi);
    expect(join.refusal(diary, anna), JoinRefusal.hiddenFromAi);
    expect(join.refusal(diary, anni), isNull);
  });
}
