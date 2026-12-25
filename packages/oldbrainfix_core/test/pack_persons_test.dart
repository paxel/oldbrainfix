import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;
import 'shared_areas_test.dart' show ticking;

DateTime _wall(DateTime utc) => utc;

/// The payload of the Pack file [bytes], as a text.
String _payloadOf(Uint8List bytes) =>
    (jsonDecode(utf8.decode(bytes)) as Map<String, Object?>)['pack']! as String;

/// The Pack file of the payload [json], unsigned, keys sorted as both
/// cores write them.
Uint8List _packOfJson(Map<String, Object?> json) => utf8.encode(
  jsonEncode({
    'pack': jsonEncode(sortedJson(json)),
    'type': 'oldbrainfix-pack',
  }),
);

/// Persons and the Accounts they hold in Packs (obf-1382, ADR 0092): a
/// Pack's file still carries a Person as a Plain Note, which names who
/// holds an Account it brings; a Backup's Notes taken back and a Legacy
/// space's Area taken over bring a Person back as a Person with its
/// fields.
void main() {
  const iban = 'DE89370400440532013000';
  late DateTime Function() clock;
  late Store ann;
  late Store ben;
  late String area;
  late String anna;
  late String picture;

  setUp(() {
    clock = ticking();
    ann = device(clock, 'Ann')..renameOwnProfile('Ann');
    ben = device(clock, 'Ben')..renameOwnProfile('Ben');
    area = Places(ann).addArea('People').id;
    final notes = Notes(ann);
    anna = notes
        .capture(
          'Anna Weber\nMet at the bakery',
          place: area,
          photos: [
            Uint8List.fromList(List<int>.generate(300, (i) => (i + 7) % 251)),
            Uint8List.fromList(List<int>.generate(300, (i) => (i + 9) % 251)),
          ],
        )
        .id;
    final persons = PersonNotes(ann)..make(anna);
    // The second photo her picture, so it is no first photo by default.
    picture = notes.byId(anna)?.photos.last ?? fail('no photo');
    persons
      ..setText(anna, PersonKeys.givenName, 'Anna')
      ..setText(anna, PersonKeys.familyName, 'Weber')
      ..setText(anna, PersonKeys.company, 'Bäckerei Weber')
      ..setPhones(anna, const [
        PersonPhone(label: 'mobile', number: '0171 5550199'),
      ])
      ..setEmails(anna, const [
        PersonEmail(label: 'home', address: 'anna.weber@example.org'),
      ])
      ..setAddresses(anna, const [
        PersonAddress(
          label: 'home',
          street: 'Lindenweg 4',
          postalCode: '10115',
          locality: 'Berlin',
          country: 'Germany',
        ),
      ])
      ..setBirthday(anna, Birthday.parse('1980-04-12'))
      ..setPhoto(anna, picture);
    AccountNotes(ann).addBankAccount(
      anna,
      name: 'Sparkasse',
      iban: iban,
      holder: 'Anna M. Weber',
    );
  });

  /// The Note of [pack] whose text starts with [text].
  int indexOf(Pack pack, String text) =>
      pack.notes.indexWhere((n) => n.text.startsWith(text));

  /// The Notes [added] made in [store], by their first lines.
  Map<String, String> copiesOf(Store store, PackAdded added) => {
    for (final n in Notes(store).inside(added.areas.single))
      n.text.split('\n').first: n.id,
  };

  /// The names of the holders of the Account [id] of [store].
  List<String> holders(Store store, String id) => [
    for (final h in AccountNotes(store).holdersOf(id)) h.name,
  ];

  /// The Person fields [store] holds on the Note [id].
  Map<String, String?> personFields(Store store, String id) => {
    for (final key in PersonKeys.all) key: ?store.current(id, key),
  };

  /// The Person [id] of [store] as a text to compare: its fields read.
  String personOf(Store store, String id) =>
      switch (PersonNotes(store).byNote(id)) {
        final p? => [
          p.givenName,
          p.familyName,
          p.company,
          p.birthday?.value,
          [for (final x in p.phones) x.toJson()],
          [for (final x in p.emails) x.toJson()],
          [for (final x in p.addresses) x.toJson()],
        ].toString(),
        null => 'no Person',
      };

  test('an Account received with the Plain Note of its Person names who '
      'holds it; without the Person, nobody', () {
    final pack = ann.packOf(area);
    // A Pack exported holds no Person whole, but as a Plain Note.
    expect(pack.notes.map((n) => n.person), everyElement(isNull));
    expect(pack.notes[indexOf(pack, 'Anna Weber')].kind, NoteKind.plain);
    final file = ann.writePack(pack, pack.allKeys());
    final opened = ben.openPack(file);
    PackAdded add(Set<String> ticks) => ben.addPack(
      opened,
      ticks,
      claim: true,
      wallClock: _wall,
      suffix: 'Pack',
      noArea: 'From a Pack',
    );
    final copies = copiesOf(ben, add(opened.pack.allKeys()));
    final (person, held) = (
      copies['Anna Weber'] ?? '',
      copies['Sparkasse'] ?? '',
    );
    expect(NoteKinds(ben).of(person), NoteKind.plain);
    expect(personFields(ben, person), isEmpty);
    expect(holders(ben, held), ['Anna Weber']);
    expect(
      [for (final h in AccountNotes(ben).holdersOf(held)) h.person.id],
      [person],
    );
    // A holder "Anna Weber" shows on the card, and the Person's
    // Accounts stay a Person's: her Plain copy offers no bank account.
    expect(AccountNotes(ben).mayAddBankAccount(person), isFalse);

    final ticks = opened.pack.tick(
      opened.pack.allKeys(),
      PackItemKeys.note(indexOf(opened.pack, 'Anna Weber')),
      false,
    );
    final again = copiesOf(ben, add(ticks));
    expect(again.keys.toList(), ['Sparkasse']);
    expect(holders(ben, again['Sparkasse'] ?? ''), isEmpty);
  });

  test('a Backup\'s Person comes back a Person with its fields and its '
      'picture, holding its Account', () async {
    final dir = Directory.systemTemp.createTempSync('pack-persons');
    addTearDown(() => dir.deleteSync(recursive: true));
    await setUpBackups(
      ann,
      'correct horse battery',
      kdf: const BackupKdf(memory: 64, iterations: 1),
    );
    final path = '${dir.path}/ann.$backupExtension';
    await writeBackup(ann, path);
    final opened = await openBackupNotes(
      ann,
      path,
      ann.backupKey ?? fail('no Backup key'),
    );
    var ticks = opened.pack.backupTicks();
    for (final text in ['Anna Weber', 'Sparkasse']) {
      ticks = opened.pack.tick(
        ticks,
        PackItemKeys.note(indexOf(opened.pack, text)),
        true,
      );
    }
    final added = await addBackupNotes(
      ann,
      opened,
      ticks,
      wallClock: _wall,
      suffix: 'Backup',
      noArea: 'From a Backup',
    );

    final copies = copiesOf(ann, added);
    final (person, held) = (
      copies['Anna Weber'] ?? '',
      copies['Sparkasse'] ?? '',
    );
    expect(NoteKinds(ann).of(person), NoteKind.person);
    expect(personFields(ann, person), personFields(ann, anna));
    expect(personOf(ann, person), personOf(ann, anna));
    expect(PersonNotes(ann).byNote(person)?.photo, picture);
    expect(holders(ann, held), ['Anna Weber']);
    expect(
      [for (final h in AccountNotes(ann).accountsHeldBy(person)) h.note.id],
      [held],
    );
  });

  test('a Person whose photo stays behind comes back without its '
      'picture', () {
    final pack = ann.packOfEverything().pack;
    final i = indexOf(pack, 'Anna Weber');
    final last = pack.notes[i].photos.length - 1;
    final ticks = pack.tick(
      pack.tick(pack.backupTicks(), PackItemKeys.note(i), true),
      PackItemKeys.photo(i, last),
      false,
    );
    final added = ann.addPack(
      OpenedPack(pack: pack),
      ticks,
      claim: true,
      wallClock: _wall,
      suffix: 'Backup',
      noArea: 'From a Backup',
    );
    final person = copiesOf(ann, added)['Anna Weber'] ?? '';
    expect(NoteKinds(ann).of(person), NoteKind.person);
    expect(ann.current(person, PersonKeys.photo), isNull);
    expect(personOf(ann, person), personOf(ann, anna));
  });

  test('a Person taken over from a Legacy space comes a Person with its '
      'fields', () {
    ann.setLocalSetting(Store.legacySpaceKey, 'ann');
    final added = takeOverArea(
      ben,
      ann,
      area,
      wallClock: _wall,
      suffix: 'taken over',
      noArea: 'No Area',
    );

    final copies = copiesOf(ben, added);
    final (person, held) = (
      copies['Anna Weber'] ?? '',
      copies['Sparkasse'] ?? '',
    );
    expect(NoteKinds(ben).of(person), NoteKind.person);
    expect(personFields(ben, person), personFields(ann, anna));
    expect(personOf(ben, person), personOf(ann, anna));
    expect(PersonNotes(ben).byNote(person)?.photo, picture);
    expect(holders(ben, held), ['Anna Weber']);
  });

  test('a Pack written of a Backup\'s or a Legacy space\'s Notes carries a '
      'Person as a Pack exported does', () {
    final everything = ann.packOfEverything().pack;
    final taken = ann.packOfArea(area);
    for (final pack in [everything, taken]) {
      final note = pack.notes[indexOf(pack, 'Anna Weber')];
      expect(note.kind, NoteKind.person);
      expect(note.person?.fields, hasLength(8));
      final file = ann.writePack(pack, pack.allKeys());
      final payload = _payloadOf(file);
      for (final leak in [
        '0171',
        'anna.weber@example.org',
        'Lindenweg',
        '10115',
        '1980-04-12',
        'Bäckerei',
        'person:',
        'given_name',
        PersonKeys.photo,
      ]) {
        expect(payload, isNot(contains(leak)), reason: leak);
      }
      final read = ben.openPack(file).pack;
      expect(read.notes.map((n) => n.person), everyElement(isNull));
      expect(read.notes[indexOf(read, 'Anna Weber')].kind, NoteKind.plain);
    }
    // The same bytes and size as the Area exported with its secrets.
    final exported = ann.packOf(area, secrets: true);
    expect(
      ann.writePack(taken, taken.allKeys()),
      ann.writePack(exported, exported.allKeys()),
    );
    expect(taken.size(taken.allKeys()), exported.size(exported.allKeys()));
  });

  test('a Pack\'s file makes no Person, whatever it says', () {
    final opened = ben.openPack(
      _packOfJson({
        'areas': const [],
        'notes': [
          {
            'format': 'plain',
            'kind': 'person',
            'person': {
              'fields': [
                ['person:given_name', 'Anna'],
              ],
              'given_name': 'Anna',
            },
            'text': 'Anna Weber',
          },
        ],
      }),
    );
    expect(opened.pack.notes.single.person, isNull);
    expect(opened.pack.notes.single.kind, NoteKind.plain);
    final added = ben.addPack(
      opened,
      opened.pack.allKeys(),
      claim: true,
      wallClock: _wall,
      suffix: 'Pack',
      noArea: 'From a Pack',
    );
    final person = copiesOf(ben, added)['Anna Weber'] ?? '';
    expect(NoteKinds(ben).of(person), NoteKind.plain);
    expect(personFields(ben, person), isEmpty);
  });
}
