import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'ask_tools_test.dart' show readNote, ticking;

void main() {
  late Store store;
  late Notes notes;
  late PersonNotes persons;

  setUp(() {
    store = ticking();
    notes = Notes(store);
    persons = PersonNotes(store);
  });

  group('a birthday', () {
    test('reads with and without its year', () {
      expect(
        Birthday.parse('1980-05-03'),
        const Birthday(year: 1980, month: 5, day: 3),
      );
      expect(Birthday.parse('--02-29'), const Birthday(month: 2, day: 29));
      expect(const Birthday(month: 2, day: 29).value, '--02-29');
      expect(const Birthday(year: 7, month: 1, day: 9).value, '0007-01-09');
    });

    test('is none for a day there is not', () {
      for (final value in [
        '1981-02-29',
        '--13-01',
        '--04-31',
        '0000-01-01',
        '1980-5-3',
        '05-03',
        '',
      ]) {
        expect(Birthday.parse(value), isNull, reason: value);
      }
    });
  });

  test('a Plain Note becomes a Person and back, its fields kept', () {
    final id = notes.capture('Anna Schmidt\nFrom yoga').id;
    expect(persons.mayMake(id), isTrue);
    persons.make(id);
    expect(NoteKinds(store).of(id), NoteKind.person);
    expect(notes.byId(id)!.text, 'Anna Schmidt\nFrom yoga');
    persons.setText(id, PersonKeys.company, ' Rosengarten ');
    persons.setPhones(id, const [PersonPhone(label: 'mobile', number: '0171')]);
    expect(persons.offersPeopleArea(id), isTrue);
    persons.toPlain(id);
    expect(persons.byNote(id), isNull);
    expect(Search(store).notes('rosengarten'), isEmpty);
    persons.make(id);
    final person = persons.byNote(id)!;
    expect(person.company, 'Rosengarten');
    expect(person.phones, const [PersonPhone(label: 'mobile', number: '0171')]);
    expect([for (final n in Search(store).notes('0171')) n.id], [id]);
  });

  test('a Person never merges', () {
    final a = notes.capture('Anna').id;
    final b = notes.capture('Anna').id;
    persons.make(a);
    persons.make(b);
    expect(notes.kindMerges(a), isFalse);
    expect(notes.mayMergeInto(a, b), isFalse);
  });

  test('the Area People is offered for the first Person and files it', () {
    final a = notes.capture('Anna').id;
    persons.make(a);
    final area = persons.makePeopleArea('People', noteId: a);
    expect(area.icon, PersonNotes.peopleIcon);
    expect(store.current(a, NoteKeys.place), area.id);
    final b = notes.capture('Ben').id;
    persons.make(b);
    expect(persons.offersPeopleArea(b), isFalse);
  });

  test('Ask reads a Person', () {
    final id = notes.capture('Anna').id;
    persons
      ..make(id)
      ..setText(id, PersonKeys.givenName, 'Anna')
      ..setBirthday(id, const Birthday(month: 5, day: 3));
    final read = readNote(store, id);
    expect(read['kind'], 'person');
    final person = read['person'] as Map<String, Object?>;
    expect(person['givenName'], 'Anna');
    expect(person['birthday'], '--05-03');
    expect(person['hasPhoto'], isFalse);
  });
}
