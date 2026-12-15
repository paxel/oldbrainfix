import 'dart:convert';
import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'ask_tools_test.dart' show ticking;

void main() {
  test('a vCard 2.1 card of a phone reads into a card', () {
    final read = VCards.read(
      'BEGIN:VCARD\r\n'
      'VERSION:2.1\r\n'
      'N;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:M=C3=BCller;J=C3=BCrgen;;;\r\n'
      'TEL;CELL:0171 1\r\n'
      'BDAY:--0229\r\n'
      'END:VCARD\r\n',
    );
    final card = read.cards.single;
    expect(card.name, 'Jürgen Müller');
    expect(
      card.phones.single,
      const PersonPhone(label: 'mobile', number: '0171 1'),
    );
    expect(card.birthday, const Birthday(month: 2, day: 29));
  });

  test('a card naming nobody is skipped and counted', () {
    final read = VCards.read('BEGIN:VCARD\nNOTE:x\nEND:VCARD\n');
    expect(read.cards, isEmpty);
    expect(read.skipped, 1);
  });

  test('a label that is no vCard type goes out as X-ABLabel and back', () {
    const card = PersonCard(
      name: 'Anna',
      phones: [PersonPhone(label: 'Handy', number: '1')],
    );
    final written = VCards.write([card]);
    expect(written, contains('item1.TEL:1\r\nitem1.X-ABLabel:Handy\r\n'));
    expect(VCards.read(written).cards.single.phones, card.phones);
  });

  test('cards land in the Area for people with their birthday Routine', () {
    final store = ticking();
    final cards = PersonCards(store);
    final added = cards.add(const [
      PersonCard(name: 'Ben', birthday: Birthday(month: 3, day: 1)),
    ], 'People');
    final id = added.persons.single;
    expect(cards.peopleArea()?.id, added.areaId);
    expect(PersonNotes(store).birthdayRoutines(id), hasLength(1));
    expect(cards.cardOf(id)?.name, 'Ben');
    expect(cards.add(const [], 'People').areaId, isNull);
  });

  test('a picture that is no JPEG or PNG is left out', () {
    final read = VCards.read(
      'BEGIN:VCARD\nFN:A\nPHOTO;ENCODING=b:QUJD\nEND:VCARD\n',
    );
    expect(read.cards.single.photo, isNull);
    expect(VCards.decode(Uint8List.fromList([0xFC])), 'ü');
  });

  test('a Shared Area is never the Area for people', () {
    final store = ticking();
    final places = Places(store);
    final club = places.addArea('People');
    final shared = store.share(club.id);
    expect(store.isShared(shared), isTrue);
    final cards = PersonCards(store);
    expect(cards.peopleArea(), isNull);
    final added = cards.add(const [PersonCard(name: 'Ben')], 'People');
    expect(added.areaId, isNot(shared));
    expect(store.isShared(added.areaId!), isFalse);
  });

  test('adding cards tells how far it is and stops when asked', () {
    final store = ticking();
    final told = <(int, int)>[];
    var asked = 0;
    final added = PersonCards(store).add(
      const [
        PersonCard(name: 'Anna'),
        PersonCard(name: 'Ben'),
        PersonCard(name: 'Cleo'),
      ],
      'People',
      progress: (done, of) => told.add((done, of)),
      stop: () => ++asked > 2,
    );
    expect(added.persons, hasLength(1));
    expect(added.stopped, 3);
    expect(told, [(0, 3), (1, 3)]);
    final none = PersonCards(ticking())
        .add(const [PersonCard(name: 'Anna')], 'People', stop: () => true);
    expect((none.areaId, none.stopped), (null, 1));
  });

  test('a card reads in a time that grows with its picture, not faster', () {
    // obf-1266: each folded line was joined onto the whole line before
    // it, 1.8 s for 60 cards with pictures on a desktop and far longer on
    // a phone. Four times the picture took about sixteen times as long
    // then; read line by line it takes about four times as long. A ratio
    // holds on a slow or busy machine, where a time in milliseconds does
    // not.
    String cards(int kilobytes) {
      final bytes = List<int>.generate(kilobytes * 1024, (i) => i % 256);
      final base64 = base64Encode(bytes);
      final picture = StringBuffer();
      for (var i = 0; i < base64.length; i += 74) {
        picture.write(
          ' ${base64.substring(i, (i + 74).clamp(0, base64.length))}\r\n',
        );
      }
      final text = StringBuffer();
      for (var i = 0; i < 10; i++) {
        text
          ..write('BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Person $i\r\n')
          ..write('PHOTO;ENCODING=b;TYPE=JPEG:\r\n')
          ..write(picture)
          ..write('END:VCARD\r\n');
      }
      return text.toString();
    }

    int fastest(String text) {
      var best = 1 << 62;
      for (var round = 0; round < 3; round++) {
        final watch = Stopwatch()..start();
        expect(VCards.read(text).cards, hasLength(10));
        watch.stop();
        if (watch.elapsedMicroseconds < best) best = watch.elapsedMicroseconds;
      }
      return best;
    }

    final small = fastest(cards(100));
    final large = fastest(cards(400));
    expect(large / small, lessThan(8));
  });

  test('an Area with the people icon but another name is never taken', () {
    // obf-1269: the user's own "Society" with the icon took 60 People.
    final store = ticking();
    final places = Places(store);
    final society = places.addArea('Society');
    places.setIcon(society.id, PersonNotes.peopleIcon);
    final cards = PersonCards(store);
    expect(cards.peopleArea(), isNull);
    final added = cards.add(const [PersonCard(name: 'Ben')], 'People');
    expect(added.areaId, isNot(society.id));
    expect(places.areaById(added.areaId!)?.name, 'People');
    final again = cards.add(const [PersonCard(name: 'Cleo')], 'Personen');
    expect(again.areaId, added.areaId, reason: 'found by either name');
  });

  test('a card matching a Person already there gives it what it lacks', () {
    // obf-1270
    final store = ticking();
    final cards = PersonCards(store);
    final first = cards.add(const [
      PersonCard(
        name: 'Ben Berg',
        phones: [PersonPhone(number: '030 1234567')],
      ),
    ], 'People');
    final again = cards.add(const [
      PersonCard(
        name: 'Ben Berg',
        phones: [PersonPhone(number: '+49 30 1234567')],
        emails: [PersonEmail(address: 'ben@example.org')],
        company: 'Mill',
      ),
      PersonCard(
        name: 'Ben Berg',
        phones: [PersonPhone(number: '030 1234567')],
      ),
      PersonCard(
        name: 'Ben Berg',
        emails: [PersonEmail(address: 'x@y.z')],
      ),
    ], 'People');
    final ben = first.persons.single;
    expect(again.updated, [ben]);
    expect(again.persons, hasLength(1), reason: 'no number or email shared');
    final person = PersonNotes(store).byNote(ben)!;
    expect(person.phones, hasLength(1));
    expect(person.emails.single.address, 'ben@example.org');
    expect(person.company, 'Mill');
    expect(again.areaId, first.areaId);
  });

  test('a card of a number of the same digits gives it its form, the '
      'label kept', () {
    // obf-1320: the export had grouped it the American way.
    final store = ticking();
    final cards = PersonCards(store);
    final first = cards.add(const [
      PersonCard(
        name: 'Erika Muster',
        phones: [
          PersonPhone(label: 'Handy', number: '017 532 3235235'),
          PersonPhone(number: '0341 1234567'),
        ],
      ),
    ], 'People');
    final erika = first.persons.single;
    final again = cards.add(const [
      PersonCard(
        name: 'Erika Muster',
        phones: [PersonPhone(label: 'mobile', number: '0175 3232 35235')],
      ),
    ], 'People');
    expect(again.updated, [erika]);
    expect(PersonNotes(store).byNote(erika)!.phones, const [
      PersonPhone(label: 'Handy', number: '0175 3232 35235'),
      PersonPhone(number: '0341 1234567'),
    ]);
    final same = cards.add(const [
      PersonCard(
        name: 'Erika Muster',
        phones: [PersonPhone(number: '0175 3232 35235')],
      ),
    ], 'People');
    expect(same.updated, isEmpty, reason: 'nothing changed');
  });

  test('a card of an address in the same place gives it its fields, the '
      'label kept', () {
    // obf-1321: the house number had come before the street.
    final store = ticking();
    final cards = PersonCards(store);
    final first = cards.add(const [
      PersonCard(
        name: 'Erika Muster',
        addresses: [
          PersonAddress(
            label: 'Zuhause',
            street: '23 Holbeinstr.',
            postalCode: '04229',
            locality: 'Leipzig',
          ),
          PersonAddress(street: 'Am Hang 1', locality: 'Dresden'),
        ],
      ),
    ], 'People');
    final erika = first.persons.single;
    final again = cards.add(const [
      PersonCard(
        name: 'Erika Muster',
        addresses: [
          PersonAddress(
            label: 'home',
            street: 'Holbeinstr. 23',
            postalCode: '04229',
            locality: 'leipzig ',
          ),
        ],
      ),
    ], 'People');
    expect(again.updated, [erika]);
    expect(PersonNotes(store).byNote(erika)!.addresses, const [
      PersonAddress(
        label: 'Zuhause',
        street: 'Holbeinstr. 23',
        postalCode: '04229',
        locality: 'leipzig ',
      ),
      PersonAddress(street: 'Am Hang 1', locality: 'Dresden'),
    ]);
  });

  test('a card gives its picture to a Person that has none, and never '
      'replaces one', () {
    // obf-1319: after the copies were joined no Person had a picture.
    final store = ticking();
    final cards = PersonCards(store);
    final first = cards.add(const [PersonCard(name: 'Erika Muster')], 'People');
    final erika = first.persons.single;
    final picture = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1]);
    final again = cards.add([
      PersonCard(name: 'Erika Muster', photo: picture),
    ], 'People');
    expect(again.updated, [erika]);
    final hash = PersonNotes(store).byNote(erika)!.photo;
    expect(hash, isNotNull);
    final other = cards.add([
      PersonCard(
        name: 'Erika Muster',
        photo: Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 2]),
      ),
    ], 'People');
    expect(other.updated, isEmpty);
    expect(Notes(store).byId(erika)!.photos, [hash]);
  });

  test('one import holding a contact three times makes one Person', () {
    // obf-1268: 60 contacts came in as 180 Persons.
    const anna =
        'BEGIN:VCARD\r\nVERSION:2.1\r\nN:Schmidt;Anna;;;\r\nFN:Anna Schmidt\r\n'
        'TEL;CELL:0171 5550123\r\nEND:VCARD\r\n';
    const annaAbroad =
        'BEGIN:VCARD\r\nVERSION:2.1\r\nFN:anna  schmidt\r\n'
        'TEL;CELL:+49 171 5550123\r\nEMAIL:anna@example.org\r\nEND:VCARD\r\n';
    final store = ticking();
    final cards = PersonCards(store);
    final added = cards.add(
      VCards.read('$anna$anna$annaAbroad').cards,
      'People',
    );
    expect(added.persons, hasLength(1));
    expect(cards.persons(), hasLength(1));
    final person = PersonNotes(store).byNote(added.persons.single)!;
    expect(person.phones, hasLength(1), reason: 'the same number abroad');
    expect(person.emails.single.address, 'anna@example.org');
    expect(added.updated, isEmpty, reason: 'made in this import');
  });
}
