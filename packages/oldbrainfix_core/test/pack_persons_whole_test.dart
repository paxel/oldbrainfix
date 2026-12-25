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

/// A Person brought back whole from a Backup and a Legacy space
/// (obf-1390, ADR 0092): its birthday Routine with the mark that ties it
/// to its birthday, the fields a Note that was a Person once holds
/// unseen, and its Relations of every kind to the Notes that come along;
/// none of it in a Pack's file.
void main() {
  late DateTime Function() clock;
  late Store ann;
  late Store ben;
  late String area;
  late String anna;
  late String bert;

  setUp(() {
    clock = ticking();
    ann = device(clock, 'Ann')..renameOwnProfile('Ann');
    ben = device(clock, 'Ben')..renameOwnProfile('Ben');
    final places = Places(ann);
    area = places.addArea('People').id;
    final notes = Notes(ann);
    final persons = PersonNotes(ann);
    // Anna, a Person with every field, her birthday Routine at nine and a
    // Routine of her own beside it.
    anna = notes
        .capture(
          'Anna Weber\nMet at the bakery',
          place: area,
          photos: [
            Uint8List.fromList(List<int>.generate(300, (i) => (i + 7) % 251)),
          ],
        )
        .id;
    persons.make(anna);
    final picture = notes.byId(anna)?.photos.single ?? fail('no photo');
    persons
      ..setText(anna, PersonKeys.prefix, 'Dr.')
      ..setText(anna, PersonKeys.givenName, 'Anna')
      ..setText(anna, PersonKeys.middleName, 'Maria')
      ..setText(anna, PersonKeys.familyName, 'Weber')
      ..setText(anna, PersonKeys.suffix, 'Jr.')
      ..setText(anna, PersonKeys.company, 'Bäckerei Weber')
      ..setText(anna, PersonKeys.role, 'Baker')
      ..setText(anna, PersonKeys.website, 'https://weber.example.org')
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
    final routines = Routines(ann);
    final birthday = persons.birthdayRoutines(anna).single;
    routines
      ..reschedule(
        birthday.id,
        Schedule(
          start: birthday.schedule.start,
          times: [ClockTime(9, 0)],
          rule: birthday.schedule.rule,
        ),
      )
      ..spawn(
        anna,
        Schedule(
          start: Day(2026, 3, 1),
          times: [ClockTime(8, 0)],
          rule: Recurrence.parse('FREQ=DAILY'),
        ),
      );
    // Carl, a Person she is related to; Bert, a Person once and a Plain
    // Note now, his fields kept unseen; a Note about her; and a Note in
    // another Area.
    final carl = persons.add('Carl Weber', place: area);
    bert = notes.capture('Bert', place: area).id;
    persons
      ..make(bert)
      ..setText(bert, PersonKeys.givenName, 'Bert')
      ..setPhones(bert, const [
        PersonPhone(label: 'work', number: '030 1234567'),
      ])
      ..toPlain(bert);
    final vet = notes.capture('Call the vet', place: area).id;
    final elsewhere = notes
        .capture('Elsewhere', place: places.addArea('Other').id)
        .id;
    Relations(ann)
      ..relate(anna, carl, RelationKinds.related, note: 'Her cousin')
      ..relate(vet, anna, RelationKinds.about, note: 'Her cat')
      ..relate(bert, anna, RelationKinds.follows)
      ..relate(anna, elsewhere, RelationKinds.related);
  });

  /// The Note of [pack] whose text starts with [text].
  int indexOf(Pack pack, String text) =>
      pack.notes.indexWhere((n) => n.text.startsWith(text));

  /// The Notes [added] made in [store], by their first lines.
  Map<String, String> copiesOf(Store store, PackAdded added) => {
    for (final a in added.areas)
      for (final n in Notes(store).inside(a)) n.text.split('\n').first: n.id,
  };

  /// The Person fields [store] holds on the Note [id], as stored.
  Map<String, String?> fieldsOf(Store store, String id) => {
    for (final key in PersonKeys.all) key: ?store.current(id, key),
  };

  /// The birthday Routines of the Note [id] of [store]: the mark, start,
  /// times and rule of each Routine of it that holds the mark.
  List<String> birthdayRoutinesOf(Store store, String id) => [
    for (final r in Routines(store).ofNote(id))
      if (store.current(r.id, RoutineKeys.birthday) case final mark?)
        '$mark ${r.schedule.start} ${r.schedule.times.join(',')} '
            '${r.schedule.rule?.format()}',
  ];

  /// The Relations the Note [id] of [store] holds: kind, note and the
  /// first line of the copy among [copies] it points at, sorted.
  List<String> relationsOf(Store store, String id, Map<String, String> copies) {
    final names = {for (final c in copies.entries) c.value: c.key};
    return [
      for (final r in Relations(store).heldBy(id))
        '${r.kind} "${r.note}" ${names[r.target] ?? 'no copy'}',
    ]..sort();
  }

  /// What a Person and the Notes about it keep, taken back or taken over
  /// into [store] as [copies]: every stored field compared with Ann's.
  void expectWhole(Store store, Map<String, String> copies) {
    final person = copies['Anna Weber'] ?? fail('no Anna');
    expect(NoteKinds(store).of(person), NoteKind.person);
    expect(fieldsOf(store, person), hasLength(PersonKeys.all.length));
    expect(fieldsOf(store, person), fieldsOf(ann, anna));
    // Her birthday Routine is hers again: marked, on her birthday from
    // this year, at nine as before.
    expect(birthdayRoutinesOf(store, person), birthdayRoutinesOf(ann, anna));
    expect(birthdayRoutinesOf(store, person).single, startsWith('1980-04-12 '));
    // Bert came a Plain Note with his fields unseen; a Person again, they
    // show.
    final plain = copies['Bert'] ?? fail('no Bert');
    expect(NoteKinds(store).of(plain), NoteKind.plain);
    expect(fieldsOf(store, plain), fieldsOf(ann, bert));
    expect(fieldsOf(store, plain), hasLength(2));
    PersonNotes(store).make(plain);
    expect(PersonNotes(store).byNote(plain)?.givenName, 'Bert');
    // Her Relations to the Notes that came along, each to the copy; the
    // one to a Note left behind stays behind.
    expect(relationsOf(store, person, copies), [
      '${RelationKinds.related} "Her cousin" Carl Weber',
    ]);
    expect(relationsOf(store, copies['Call the vet'] ?? '', copies), [
      '${RelationKinds.about} "Her cat" Anna Weber',
    ]);
    expect(relationsOf(store, copies['Bert'] ?? '', copies), [
      '${RelationKinds.follows} "" Anna Weber',
    ]);
    // A new birthday moves her birthday Routine; no second one is made.
    final persons = PersonNotes(store)
      ..setBirthday(person, Birthday.parse('1980-05-01'));
    expect(persons.birthdayRoutines(person), hasLength(1));
    expect(persons.birthdayRoutines(person).single.schedule.start.month, 5);
  }

  test('a Person taken back from a Backup comes back whole', () async {
    final dir = Directory.systemTemp.createTempSync('pack-persons-whole');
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
    for (final text in ['Anna Weber', 'Carl Weber', 'Bert', 'Call the vet']) {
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
    // Her own Routine comes too, as an ordinary one.
    expect(Routines(ann).ofNote(copies['Anna Weber'] ?? ''), hasLength(2));
    expectWhole(ann, copies);
  });

  test('a Person taken over from a Legacy space comes whole with its '
      'birthday Routine, the other Routines staying there', () {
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
    expect(Routines(ben).ofNote(copies['Anna Weber'] ?? ''), hasLength(1));
    expectWhole(ben, copies);
  });

  test('a Pack written of a Backup\'s or a Legacy space\'s Notes carries '
      'no birthday mark, unseen field or other Relation', () {
    final everything = ann.packOfEverything().pack;
    final taken = ann.packOfArea(area);
    expect(everything.wholeRelations, hasLength(4));
    expect(taken.wholeRelations, hasLength(3));
    for (final pack in [everything, taken]) {
      final routines = pack.notes[indexOf(pack, 'Anna Weber')].routines;
      expect([for (final r in routines) r.birthday], contains('1980-04-12'));
      final plain = pack.notes[indexOf(pack, 'Bert')];
      expect(plain.person?.isPerson, isFalse);
      expect(plain.kind, NoteKind.plain);
      final file = ann.writePack(pack, pack.allKeys());
      final payload = _payloadOf(file);
      for (final leak in [
        'birthday',
        '1980-04-12',
        'Her cousin',
        'Her cat',
        RelationKinds.related,
        RelationKinds.about,
        RelationKinds.follows,
        '030 1234567',
        'person:',
      ]) {
        expect(payload, isNot(contains(leak)), reason: leak);
      }
      final read = ben.openPack(file).pack;
      expect(read.wholeRelations, isEmpty);
      expect([
        for (final n in read.notes)
          for (final r in n.routines) r.birthday,
      ], everyElement(isNull));
      expect(read.notes.map((n) => n.person), everyElement(isNull));
    }
    // The same bytes and size as the Area exported with its secrets.
    final exported = ann.packOf(area, secrets: true);
    expect(
      ann.writePack(taken, taken.allKeys()),
      ann.writePack(exported, exported.allKeys()),
    );
    expect(taken.size(taken.allKeys()), exported.size(exported.allKeys()));
  });

  test('a Pack\'s file marks no birthday Routine and makes no other '
      'Relation, whatever it says', () {
    final pack = ann.packOf(area);
    final json = jsonDecode(
      _payloadOf(ann.writePack(pack, pack.allKeys())),
    ) as Map<String, Object?>;
    final notes = json['notes']! as List<Object?>;
    for (final n in notes.cast<Map<String, Object?>>()) {
      for (final r
          in (n['routines'] as List<Object?>? ?? const [])
              .cast<Map<String, Object?>>()) {
        r['birthday'] = '1980-04-12';
      }
    }
    final (a, c) = (indexOf(pack, 'Anna Weber'), indexOf(pack, 'Carl Weber'));
    json['relations'] = [
      {'from': a, 'kind': RelationKinds.related, 'note': 'Her cousin', 'to': c},
    ];
    json['wholeRelations'] = [
      {'from': a, 'kind': RelationKinds.related, 'to': c},
    ];
    final opened = ben.openPack(_packOfJson(json));
    expect(opened.pack.wholeRelations, isEmpty);
    final added = ben.addPack(
      opened,
      opened.pack.allKeys(),
      claim: true,
      wallClock: _wall,
      suffix: 'Pack',
      noArea: 'From a Pack',
    );
    final copies = copiesOf(ben, added);
    final person = copies['Anna Weber'] ?? fail('no Anna');
    expect(Routines(ben).ofNote(person), hasLength(2));
    expect(birthdayRoutinesOf(ben, person), isEmpty);
    expect([
      for (final r in Relations(ben).heldBy(person)) r.kind,
    ], isNot(contains(RelationKinds.related)));
  });
}
