import 'dart:convert';
import 'dart:typed_data';

import 'package:axt_protocol/axt_protocol.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:oldbrainfix_core/src/axt_types.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;
import 'shared_areas_test.dart' show ticking;

DateTime _utc(DateTime utc) => utc;

/// Another app, whose state lives on from file to file, so an unchanged
/// record keeps its version: its key is made from [first], its files
/// written at the hour `hour` of 20 November 2026 and later.
final class App {
  final Uint8List seed;
  final _state = Memory();

  App(int first)
    : seed = Uint8List.fromList(List.generate(32, (i) => (first - i) & 0xff));

  Uint8List get key => SigningKey.fromSeed(seed).publicKey;

  Future<Uint8List> write(int hour, List<OutgoingRecord> records) async {
    final node = await AxtNode.open(
      store: _state,
      signingSeed: seed,
      manifest: {
        'app_name': 'cat-a-log',
        'app_url': null,
        'formats': [1],
        'takes': <Object?>[],
        'any_type': null,
        'sends': null,
        'encryption_key': null,
        'relay': null,
      },
      clock: () => DateTime.utc(2026, 11, 20).add(Duration(hours: hour)),
    );
    return node.writeFile(records);
  }
}

final class Memory implements AxtStore {
  final _values = <String, Uint8List>{};

  @override
  Future<Uint8List?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, Uint8List value) async => _values[key] = value;

  @override
  Future<void> delete(String key) async => _values.remove(key);

  @override
  Future<List<String>> list(String prefix) async => [
    for (final k in _values.keys)
      if (k.startsWith(prefix)) k,
  ];

  @override
  Future<T> transaction<T>(Future<T> Function() body) => body();
}

Map<String, Object?> _field(String name, String label, Object kind) => {
  'name': name,
  'doc': 'A field.',
  'texts': label.isEmpty ? <String, Object?>{} : {'label': label},
  'kind': kind,
};

const _empty = <String, Object?>{};

/// The description of `org.example.v1.Visit`, a type no example of AXT
/// names, with a field of each kind the text shows, as the Rust test's.
final TypeDescription visitType = TypeDescription.fromJson({
  'name': 'visit',
  'doc': 'A visit.',
  'texts': {'label': 'Visit'},
  'kind': {
    'axt.ObjectField': {
      'name': 'org.example.v1.Visit',
      'version': 1,
      'title': 'title',
      'fields': [
        _field('title', 'Title', {'axt.StringField': _empty}),
        _field('day', 'Day', {'axt.DateField': _empty}),
        _field('since', 'Since', {'axt.DateField': _empty}),
        _field('starts', 'Starts', {
          'axt.DateTimeField': {'anchor': 'LOCAL'},
        }),
        _field('at', 'At', {'axt.TimeField': _empty}),
        _field('kind', 'Kind', {
          'axt.EnumField': {
            'name': 'VisitKind',
            'symbols': [
              {
                'symbol': 'CHECK',
                'texts': {'label': 'Check-up'},
              },
              {'symbol': 'SHOT', 'texts': _empty},
            ],
            'fallback': 'CHECK',
          },
        }),
        _field('paid', 'Paid', {'axt.BooleanField': _empty}),
        _field('weight', 'Weight', {'axt.DoubleField': _empty}),
        _field('took', 'Took', {'axt.DurationField': _empty}),
        _field('items', 'Items', {
          'axt.ListField': {
            'items': {
              'name': 'items',
              'doc': 'One item.',
              'texts': _empty,
              'kind': {
                'axt.ObjectField': {
                  'name': 'VisitItem',
                  'fields': [
                    _field('name', '', {'axt.StringField': _empty}),
                    _field('count', '', {'axt.IntField': _empty}),
                  ],
                },
              },
            },
          },
        }),
        _field('tags', 'Tags', {
          'axt.MapField': {
            'values': {
              'name': 'tags',
              'doc': 'A tag.',
              'texts': _empty,
              'kind': {'axt.StringField': _empty},
            },
          },
        }),
        _field('code', '', {'axt.LongField': _empty}),
        _field('notes', 'Notes', {
          'axt.StringField': {'multiline': true},
        }),
        _field('empty', 'Empty', {'axt.StringField': _empty}),
        _field('scan', 'Scan', {'axt.BytesField': _empty}),
        _field('links', 'Links', {'axt.RelationField': _empty}),
      ],
    },
  },
});

final TypeDescription personType = TypeDescription.fromJson(
  jsonDecode(axtPersonDescription),
);

final TypeDescription noteType = TypeDescription.fromJson(
  jsonDecode(axtNoteDescription),
);

final TypeDescription appointmentType = TypeDescription.fromJson(
  jsonDecode(axtAppointmentDescription),
);

/// AXT's `Pet` (`types/axt/example/v1/Pet.1.json`), its fields by their
/// names, labels and kinds, as cat(a)log sends it.
final TypeDescription petType = TypeDescription.fromJson({
  'name': 'pet',
  'doc': 'A pet.',
  'texts': {'label': 'Pet'},
  'kind': {
    'axt.ObjectField': {
      'name': AxtTypes.pet,
      'version': 1,
      'title': 'name',
      'fields': [
        _field('name', 'Name', {'axt.StringField': _empty}),
        _field('species', 'Species', {'axt.StringField': _empty}),
        _field('notes', 'Notes', {
          'axt.StringField': {'multiline': true},
        }),
        _field('relations', 'Relations', {'axt.RelationField': _empty}),
      ],
    },
  },
});

/// AXT's `Measurement` (`types/axt/example/v1/Measurement.1.json`), as
/// cat(a)log sends it.
final TypeDescription measurementType = TypeDescription.fromJson({
  'name': 'measurement',
  'doc': 'A measurement.',
  'texts': {'label': 'Measurement'},
  'kind': {
    'axt.ObjectField': {
      'name': AxtTypes.measurement,
      'version': 1,
      'title': 'quantity',
      'fields': [
        _field('quantity', 'Quantity', {'axt.StringField': _empty}),
        _field('value', 'Value', {'axt.DoubleField': _empty}),
        _field('unit', 'Unit', {'axt.UcumField': _empty}),
        _field('subject', 'Subject', {'axt.StringField': _empty}),
        _field('relations', 'Relations', {'axt.RelationField': _empty}),
      ],
    },
  },
});

/// A Pet named [name], with [links].
Map<String, Object?> pet(
  String name, [
  List<Map<String, Object?>> links = const [],
]) => {'name': name, 'species': 'Cat', 'notes': '', 'relations': links};

/// A weight of [value] g of [subject], with [links].
Map<String, Object?> weight(
  double value,
  String subject, [
  List<Map<String, Object?>> links = const [],
]) => {
  'quantity': 'Weight',
  'value': value,
  'unit': 'g',
  'subject': subject,
  'relations': links,
};

/// AXT's `Measurement` with its time and notes, as cat(a)log sends it
/// (obf-1290).
final TypeDescription measuredType = TypeDescription.fromJson({
  'name': 'measurement',
  'doc': 'A measurement.',
  'texts': {'label': 'Measurement', 'emoji': '📈'},
  'kind': {
    'axt.ObjectField': {
      'name': AxtTypes.measurement,
      'version': 1,
      'title': 'quantity',
      'fields': [
        _field('quantity', 'Quantity', {'axt.StringField': _empty}),
        _field('value', 'Value', {'axt.DoubleField': _empty}),
        _field('unit', 'Unit', {'axt.UcumField': _empty}),
        _field('measured_at', 'Measured at', {
          'axt.DateTimeField': {'anchor': 'INSTANT'},
        }),
        _field('subject', 'Subject', {'axt.StringField': _empty}),
        _field('notes', 'Notes', {
          'axt.StringField': {'multiline': true},
        }),
        _field('relations', 'Relations', {'axt.RelationField': _empty}),
      ],
    },
  },
});

/// A floating time of 2026 at [hour]:30, on [day] of [month].
Map<String, Object?> floatingAt(int day, {int month = 11, int hour = 8}) => {
  'year': 2026,
  'month': month,
  'day': day,
  'hour': hour,
  'minute': 30,
  'second': 0,
  'millisecond': 0,
  'zone': null,
  'offset_seconds': null,
  'instant_ms': null,
};

/// A Measurement of [value] in [unit] of [subject] at [at], or at 8:30 on
/// [day] of November 2026.
Map<String, Object?> measure(
  double value,
  int day,
  String subject, {
  String quantity = 'Weight',
  String unit = 'g',
  String notes = '',
  Map<String, Object?>? at,
  List<Map<String, Object?>> links = const [],
}) => {
  'quantity': quantity,
  'value': value,
  'unit': unit,
  'measured_at': at ?? floatingAt(day),
  'subject': subject,
  'notes': notes,
  'relations': links,
};

/// A relation [id] of [kind] to the record [target] of [sender], the
/// file's own with null.
Map<String, Object?> relation(
  String id,
  String kind,
  String target, [
  Uint8List? sender,
]) => {
  'id': id,
  'kind': kind,
  'target': {'id': target, 'sender': sender, 'type': '', 'text': ''},
  'note': '',
  'start': null,
  'end': null,
  'attributes': <String, Object?>{},
};

/// A visit titled [title], with [links].
Map<String, Object?> visit(
  String title, [
  List<Map<String, Object?>> links = const [],
]) => {
  'title': title,
  'day': {'year': 2026, 'month': 12, 'day': 24},
  'since': {'year': null, 'month': 3, 'day': 15},
  'starts': {
    'year': 2026,
    'month': 12,
    'day': 3,
    'hour': 10,
    'minute': 30,
    'second': 0,
    'millisecond': 0,
    'zone': 'Europe/Berlin',
    'offset_seconds': 3600,
    'instant_ms': 1796290200000,
  },
  'at': {'hour': 9, 'minute': 45, 'second': 0, 'millisecond': 0},
  'kind': 'CHECK',
  'paid': true,
  'weight': 4.25,
  'took': {'months': 1, 'days': 2, 'millis': 10800000},
  'items': [
    {'name': 'Food', 'count': 2},
    {'name': 'Toy', 'count': null},
  ],
  'tags': {'size': 'small', 'colour': 'brown'},
  'code': 1234567890123,
  'notes': 'First line\r\nSecond line  ',
  'empty': '',
  'scan': Uint8List.fromList([1, 2, 3]),
  'links': links,
};

/// A visit without a title, of the symbol without a label, its other
/// fields none but a few.
Map<String, Object?> bareVisit() => {
  'title': '',
  'day': null,
  'since': null,
  'starts': null,
  'at': null,
  'kind': 'SHOT',
  'paid': false,
  'weight': 72.0,
  'took': {'months': 0, 'days': 0, 'millis': -900000},
  'items': <Object?>[],
  'tags': <String, Object?>{},
  'code': null,
  'notes': null,
  'empty': null,
  'scan': null,
  'links': <Object?>[],
};

/// The text the visit of [visit] shows.
const visitText =
    'Vet visit\n'
    'Day: 2026-12-24\n'
    'Since: --03-15\n'
    'Starts: 2026-12-03 10:30 Europe/Berlin\n'
    'At: 09:45\n'
    'Kind: Check-up\n'
    'Paid: yes\n'
    'Weight: 4.25\n'
    'Took: P1M2DT3H\n'
    'Items: Food, 2, Toy\n'
    'Tags: colour: brown, size: small\n'
    'code: 1234567890123\n'
    'Notes: First line\nSecond line';

const bareVisitText = 'Visit\nKind: SHOT\nPaid: no\nWeight: 72\nTook: -PT15M';

/// A `Person` of [displayName], with [relations].
Map<String, Object?> person(
  String displayName, [
  List<Map<String, Object?>> relations = const [],
]) => {
  'display_name': displayName,
  'prefix': 'Dr.',
  'given_name': ' Ada ',
  'middle_name': '',
  'family_name': 'Lovelace\nByron',
  'suffix': '',
  'birthday': {'year': null, 'month': 12, 'day': 10},
  'phones': [
    {'label': 'mobile', 'number': ' 0171 555 '},
    {'label': 'work', 'number': ''},
  ],
  'emails': [
    {'label': '', 'address': 'ada@example.org'},
  ],
  'addresses': [
    {
      'label': 'home',
      'street': "12 St James's Square\n\n  Flat 2 ",
      'postal_code': 'SW1',
      'locality': 'London',
      'region': '',
      'country': 'GB',
    },
    {
      'label': 'empty',
      'street': '',
      'postal_code': '',
      'locality': '',
      'region': '',
      'country': '',
    },
  ],
  'notes': 'Met at the museum\n',
  'relations': relations,
  'extensions': <Object?>[],
};

/// A `Note` of [text].
Map<String, Object?> note(String text) => {
  'title': text.split('\n').first,
  'text': text,
  'format': 'PLAIN',
  'created': null,
  'updated': null,
  'tags': <Object?>[],
  'relations': <Object?>[],
  'extensions': <Object?>[],
};

void main() {
  late Store ben;

  setUp(() => ben = device(ticking(), 'Ben'));

  Future<AxtFile> read(Uint8List bytes) =>
      AxtFiles(ben).read(bytes, wallClock: _utc);

  test('the manifest takes four types with their sentences, and any '
      'other', () {
    final takes = axtManifest['takes']! as List<Object?>;
    expect(
      [for (final t in takes) (t! as Map<String, Object?>)['type']],
      [AxtTypes.appointment, AxtTypes.task, AxtTypes.note, AxtTypes.person],
    );
    expect(
      (takes[3]! as Map<String, Object?>)['purpose'],
      'A Person becomes a Person with its names, birthday, phone numbers, '
      'email and postal addresses.',
    );
    final any = axtManifest['any_type']! as Map<String, Object?>;
    expect(
      any['purpose'],
      'Any other type becomes a Note that shows its fields by their names, '
      'filed into Unsorted.',
    );
    expect(any['purpose_translations'], {
      'de':
          'Jeder andere Typ wird zu einer Notiz, die seine Felder mit ihren '
          'Namen zeigt, abgelegt in Unsortiert.',
    });
  });

  test('a type of its own shows its fields by their names', () async {
    final app = App(150);
    final file = await read(
      await app.write(0, [
        OutgoingRecord(
          '6a7b8c9d-0e1f-4a2b-8c3d-4e5f6a7b8c9d',
          visitType,
          visit('Vet visit'),
        ),
        OutgoingRecord(
          '7b8c9d0e-1f2a-4b3c-9d4e-5f6a7b8c9d0e',
          visitType,
          bareVisit(),
        ),
      ]),
    );
    final [first, second] = file.records;
    expect(first.kind, AxtRecordKind.newRecord);
    expect(first.type, 'org.example.v1.Visit');
    expect(first.draft!.text, visitText);
    expect(first.draft!.format, TextFormats.plain);
    expect(first.draft!.schedule, isNull);
    // No title: the type's label.
    expect(second.draft!.text, bareVisitText);
  });

  test('doubles and durations read the same in both cores', () {
    for (final (x, shown) in [
      (4.25, '4.25'),
      (72.0, '72'),
      (0.1, '0.1'),
      (-0.0, '-0'),
      (1e21, '1000000000000000000000'),
      (1.5e-7, '0.00000015'),
      (123456789.125, '123456789.125'),
      (double.nan, 'NaN'),
      (double.infinity, 'Infinity'),
      (double.negativeInfinity, '-Infinity'),
    ]) {
      expect(axtDouble(x), shown, reason: '$x');
    }
    Map<String, Object?> duration(int months, int days, int millis) => {
      'months': months,
      'days': days,
      'millis': millis,
    };
    for (final (value, shown) in [
      (duration(0, 0, 0), 'PT0S'),
      (duration(1, 2, 10800000), 'P1M2DT3H'),
      (duration(0, 0, -900000), '-PT15M'),
      (duration(0, -1, 0), '-P1D'),
      (duration(0, 0, 90000000), 'PT25H'),
      (duration(0, 0, 1500), 'PT1.5S'),
      (duration(0, 0, 5), 'PT0.005S'),
      (duration(0, 0, 3723004), 'PT1H2M3.004S'),
    ]) {
      expect(axtDuration(value), shown);
    }
  });

  test('a type of its own goes into Unsorted, and an update rewrites its '
      'text', () async {
    final vet = Places(ben).addArea('Vet');
    final app = App(150);
    const id = '6a7b8c9d-0e1f-4a2b-8c3d-4e5f6a7b8c9d';
    final file = await read(
      await app.write(0, [OutgoingRecord(id, visitType, visit('Vet visit'))]),
    );
    final made = AxtFiles(ben).take(file, [id], place: vet.id).single;
    expect(Notes(ben).byId(made)!.place, isNull);
    expect(Notes(ben).byId(made)!.text, visitText);
    // An update of a Note the person did not change rewrites its text
    // alone.
    final later = await read(
      await app.write(1, [OutgoingRecord(id, visitType, bareVisit())]),
    );
    expect(later.records.single.kind, AxtRecordKind.update);
    AxtFiles(ben).take(later, [id]);
    expect(Notes(ben).byId(made)!.text, bareVisitText);
    expect(AxtFiles(ben).from(made)!.version, later.records.single.version);
  });

  test(
    'a Person becomes a Person, and an update rewrites its fields',
    () async {
      final friends = Places(ben).addArea('Friends');
      final app = App(150);
      const id = '8c9d0e1f-2a3b-4c4d-8e5f-6a7b8c9d0e1f';
      final file = await read(
        await app.write(0, [
          OutgoingRecord(id, personType, person('  Ada Lovelace ')),
        ]),
      );
      expect(
        file.records.single.draft!.text,
        'Ada Lovelace\nMet at the museum',
      );
      final noteId = AxtFiles(ben).take(file, [id], place: friends.id).single;
      final note = Notes(ben).byId(noteId)!;
      expect(note.place, friends.id);
      expect(note.text, 'Ada Lovelace\nMet at the museum');
      expect(NoteKinds(ben).of(noteId), NoteKind.person);
      String? current(String field) => ben.current(noteId, field);
      expect(current(PersonKeys.prefix), 'Dr.');
      expect(current(PersonKeys.givenName), 'Ada');
      expect(current(PersonKeys.middleName), isNull);
      expect(current(PersonKeys.familyName), 'Lovelace Byron');
      expect(current(PersonKeys.birthday), '--12-10');
      expect(
        current(PersonKeys.phones),
        '[{"label":"mobile","number":"0171 555"}]',
      );
      expect(
        current(PersonKeys.emails),
        '[{"address":"ada@example.org","label":""}]',
      );
      expect(
        current(PersonKeys.addresses),
        '[{"country":"GB","label":"home","locality":"London",'
        '"postal_code":"SW1","region":"","street":"12 St James\'s Square\\n'
        'Flat 2"}]',
      );
      // Its birthday has its Routine, as the Person page sets it.
      final persons = PersonNotes(ben);
      expect(persons.birthdayRoutines(noteId), hasLength(1));

      // Its name parts as its name; the birthday taken off with its
      // Routine, the phones replaced.
      final later = await read(
        await app.write(1, [
          OutgoingRecord(id, personType, {
            ...person(''),
            'birthday': null,
            'notes': '',
            'phones': [
              {'label': '', 'number': '030 1234'},
            ],
          }),
        ]),
      );
      expect(later.records.single.kind, AxtRecordKind.update);
      AxtFiles(ben).take(later, [id]);
      final updated = Notes(ben).byId(noteId)!;
      expect(updated.text, 'Dr. Ada Lovelace Byron');
      expect(updated.place, friends.id);
      expect(current(PersonKeys.birthday), isNull);
      expect(persons.birthdayRoutines(noteId), isEmpty);
      expect(current(PersonKeys.phones), '[{"label":"","number":"030 1234"}]');
      expect(current(PersonKeys.givenName), 'Ada');
    },
  );

  test('relations become Relations of the Notes taken', () async {
    final app = App(150);
    const visitId = '6a7b8c9d-0e1f-4a2b-8c3d-4e5f6a7b8c9d';
    const adaId = '8c9d0e1f-2a3b-4c4d-8e5f-6a7b8c9d0e1f';
    const memoId = '9d0e1f2a-3b4c-4d5e-9f6a-7b8c9d0e1f2a';
    const lostId = '0e1f2a3b-4c5d-4e6f-8a7b-8c9d0e1f2a3b';
    const earlierId = '1f2a3b4c-5d6e-4f7a-9b8c-9d0e1f2a3b4c';
    // A Note taken from an earlier file of the same sender.
    final earlier = await read(
      await app.write(0, [
        OutgoingRecord(earlierId, noteType, note('Earlier')),
      ]),
    );
    final earlierNote = AxtFiles(ben).take(earlier, [earlierId]).single;
    final links = [
      // The Person later in the file.
      relation(
        'a1a1a1a1-0000-4000-8000-000000000001',
        'org.example.v1.patient',
        adaId,
      ),
      // The same kind and target again, under another id.
      relation(
        'a1a1a1a1-0000-4000-8000-000000000002',
        'org.example.v1.patient',
        adaId,
      ),
      // Of another sender, under the same id as a record here.
      relation(
        'a1a1a1a1-0000-4000-8000-000000000003',
        'axt.related',
        memoId,
        App(90).key,
      ),
      // Its own sender named.
      relation(
        'a1a1a1a1-0000-4000-8000-000000000004',
        'axt.related',
        memoId,
        app.key,
      ),
      // A record no Note was taken from, and itself.
      relation('a1a1a1a1-0000-4000-8000-000000000005', 'axt.related', lostId),
      relation('a1a1a1a1-0000-4000-8000-000000000006', 'axt.related', visitId),
      // A Note taken before.
      relation(
        'a1a1a1a1-0000-4000-8000-000000000007',
        'axt.related',
        earlierId,
      ),
      // A thing outside AXT.
      {
        ...relation('a1a1a1a1-0000-4000-8000-000000000008', 'axt.related', ''),
        'target': {'uri': 'https://example.org', 'text': ''},
      },
    ];
    final back = {
      ...relation(
        'b2b2b2b2-0000-4000-8000-000000000001',
        'axt.related',
        visitId,
      ),
      'note': 'Yearly',
    };
    final records = [
      // Its links go along, as they do between apps of one person.
      OutgoingRecord(
        visitId,
        visitType,
        visit('Vet visit', links),
        withLinks: true,
      ),
      OutgoingRecord(memoId, noteType, note('Memo')),
      OutgoingRecord(adaId, personType, person('Ada', [back])),
      OutgoingRecord(lostId, noteType, note('Not chosen')),
    ];
    final file = await read(await app.write(1, records));
    final relations = file.records.first.draft!.relations;
    expect(relations, hasLength(7), reason: 'the outside thing is none');
    expect(relations.first.id, 'a1a1a1a1000040008000000000000001');
    const chosen = [visitId, memoId, adaId];
    final mark = ben.currentSeq();
    final [visitNote, memoNote, adaNote] = AxtFiles(ben).take(file, chosen);
    List<(String, String, String, String)> held(String id) => [
      for (final r in Relations(ben).heldBy(id))
        (r.id, r.kind, r.target, r.note),
    ];
    // Each a part of the Note it links to (obf-1289); Ada's link back
    // keeps its kind, as the visit is a part of her already.
    expect(held(visitNote), [
      ('a1a1a1a1000040008000000000000001', RelationKinds.partOf, adaNote, ''),
      ('a1a1a1a1000040008000000000000004', RelationKinds.partOf, memoNote, ''),
      (
        'a1a1a1a1000040008000000000000007',
        RelationKinds.partOf,
        earlierNote,
        '',
      ),
    ]);
    expect(held(adaNote), [
      ('b2b2b2b2000040008000000000000001', 'axt.related', visitNote, 'Yearly'),
    ]);
    // The Notes first, then their Relations, then where each came from.
    final fields = [
      for (final e in ben.allEntries())
        if (e.seq > mark && e.entity.startsWith('note:')) e.field,
    ];
    int first(String prefix) => fields.indexWhere((f) => f.startsWith(prefix));
    int last(String prefix) =>
        fields.lastIndexWhere((f) => f.startsWith(prefix));
    expect(last('person:'), lessThan(first(RelationKeys.prefix)));
    expect(last(RelationKeys.prefix), lessThan(first(AxtKeys.from)));
    // The same file again: each Relation once.
    final before = ben.allEntries().length;
    final again = await read(await app.write(2, records));
    expect(
      again.records.every(
        (r) =>
            r.kind == AxtRecordKind.stale || r.kind == AxtRecordKind.newRecord,
      ),
      isTrue,
    );
    AxtFiles(ben).take(again, chosen);
    expect(held(visitNote), hasLength(3));
    expect(ben.allEntries().length, before);
  });

  test("a Pet's Measurements and vet visits become parts of its Note, as "
      'cat(a)log sends them (obf-1289)', () async {
    final app = App(150);
    const miaId = '2a3b4c5d-6e7f-4a8b-9c0d-1e2f3a4b5c6d';
    const leoId = '3b4c5d6e-7f8a-4b9c-8d0e-2f3a4b5c6d7e';
    const linkedId = '4c5d6e7f-8a9b-4c0d-9e1f-3a4b5c6d7e8f';
    const namedId = '5d6e7f8a-9b0c-4d1e-8f2a-4b5c6d7e8f9a';
    const strangerId = '6e7f8a9b-0c1d-4e2f-9a3b-5c6d7e8f9a0b';
    const visitId = '7f8a9b0c-1d2e-4f3a-8b4c-6d7e8f9a0b1c';
    Map<String, Object?> vetVisit(List<Map<String, Object?>> links) => {
      'title': 'Vet: Mia and Leo',
      'start': {
        'year': 2026,
        'month': 12,
        'day': 3,
        'hour': 10,
        'minute': 0,
        'second': 0,
        'millisecond': 0,
        'zone': null,
        'offset_seconds': null,
        'instant_ms': null,
      },
      'end': null,
      'all_day': false,
      'location': '',
      'notes': '',
      'reminders': <Object?>[],
      'relations': links,
      'extensions': <Object?>[],
    };
    final records = [
      OutgoingRecord(miaId, petType, pet('Mia')),
      // A kitten, linked to its mother.
      OutgoingRecord(
        leoId,
        petType,
        pet('Leo', [
          relation('c3c3c3c3-0000-4000-8000-000000000001', 'axt.parent', miaId),
        ]),
      ),
      // Linked to Mia, and named by its subject too: one part.
      OutgoingRecord(
        linkedId,
        measurementType,
        weight(4200, 'Mia', [
          relation(
            'c3c3c3c3-0000-4000-8000-000000000002',
            'axt.related',
            miaId,
          ),
        ]),
      ),
      // Named by its subject alone.
      OutgoingRecord(namedId, measurementType, weight(4300, ' Mia ')),
      // A subject no Pet or Person of the file is.
      OutgoingRecord(strangerId, measurementType, weight(5000, 'Tom')),
      // A vet visit for both.
      OutgoingRecord(
        visitId,
        appointmentType,
        vetVisit([
          relation(
            'c3c3c3c3-0000-4000-8000-000000000003',
            'axt.related',
            miaId,
          ),
          relation(
            'c3c3c3c3-0000-4000-8000-000000000004',
            'axt.related',
            leoId,
          ),
        ]),
      ),
    ];
    final file = await read(await app.write(0, records));
    AxtRelationDraft? subjectOf(String id) => file.records
        .firstWhere((r) => r.id == id)
        .draft!
        .relations
        .where((r) => r.id == id.replaceAll('-', ''))
        .firstOrNull;
    expect(subjectOf(namedId)?.target, miaId);
    expect(subjectOf(namedId)?.kind, RelationKinds.related);
    expect(subjectOf(linkedId)?.target, miaId);
    expect(subjectOf(strangerId), isNull);
    final [mia, leo, linked, named, stranger, visit] = AxtFiles(ben)
        .take(file, [for (final r in file.records) r.id]);
    List<String> parts(String id) => [
      for (final p in Relations(ben).partsOf(id)) p.other.id,
    ];
    expect(parts(mia), [leo, linked, named, visit]);
    expect(parts(leo), [visit]);
    expect(parts(stranger), isEmpty);
    expect(Relations(ben).heldBy(stranger), isEmpty);
    expect(Relations(ben).heldBy(linked), hasLength(1));
    // The same file again: nothing new.
    final before = ben.allEntries().length;
    final again = await read(await app.write(1, records));
    AxtFiles(ben).take(again, [for (final r in again.records) r.id]);
    expect(ben.allEntries().length, before);
    expect(parts(mia), [leo, linked, named, visit]);
  });

  test('a subject that names two Pets of the file is a part of neither, and '
      'a Pet named so by a Measurement of another file is none', () async {
    final app = App(150);
    const firstId = '2a3b4c5d-6e7f-4a8b-9c0d-1e2f3a4b5c6d';
    const secondId = '3b4c5d6e-7f8a-4b9c-8d0e-2f3a4b5c6d7e';
    const weightId = '4c5d6e7f-8a9b-4c0d-9e1f-3a4b5c6d7e8f';
    const laterId = '5d6e7f8a-9b0c-4d1e-8f2a-4b5c6d7e8f9a';
    final file = await read(
      await app.write(0, [
        OutgoingRecord(firstId, petType, pet('Mia')),
        OutgoingRecord(secondId, petType, pet('Mia')),
        OutgoingRecord(weightId, measurementType, weight(4200, 'Mia')),
      ]),
    );
    final [first, second, measured] = AxtFiles(ben)
        .take(file, [for (final r in file.records) r.id]);
    expect(Relations(ben).heldBy(measured), isEmpty);
    expect(Relations(ben).partsOf(first), isEmpty);
    expect(Relations(ben).partsOf(second), isEmpty);
    final later = await read(
      await app.write(1, [
        OutgoingRecord(laterId, measurementType, weight(4300, 'Mia')),
      ]),
    );
    final [alone] = AxtFiles(ben).take(later, [laterId]);
    expect(Relations(ben).heldBy(alone), isEmpty);
  });

  test('a type of its own is described by the emoji and help texts of its '
      'description (obf-1290)', () async {
    final car = TypeDescription.fromJson({
      'name': 'car',
      'doc': 'A car.',
      'texts': {
        'label': 'Car',
        'emoji': '🚗',
        'help': 'A car the user drives.',
      },
      'kind': {
        'axt.ObjectField': {
          'name': 'org.example.v1.Car',
          'version': 1,
          'title': 'name',
          'fields': [
            {
              ..._field('name', 'Name', {'axt.StringField': _empty}),
              'texts': {'label': 'Name', 'emoji': '🏷️'},
            },
            {
              ..._field('fuel', 'Fuel', {
                'axt.EnumField': {
                  'name': 'CarFuel',
                  'symbols': [
                    {
                      'symbol': 'PETROL',
                      'texts': {'label': 'Petrol', 'emoji': '⛽'},
                    },
                    {
                      'symbol': 'ELECTRIC',
                      'texts': {'emoji': '⚡'},
                    },
                  ],
                  'fallback': 'PETROL',
                },
              }),
              'texts': {'label': 'Fuel', 'emoji': '🔋', 'help': 'Its fuel.'},
            },
            _field('plate', 'Plate', {'axt.StringField': _empty}),
          ],
        },
      },
    });
    final app = App(150);
    final file = await read(
      await app.write(0, [
        OutgoingRecord('8c9d0e1f-2a3b-4c4d-8e5f-6a7b8c9d0e1f', car, {
          'name': 'Rosie',
          'fuel': 'ELECTRIC',
          'plate': 'B-OB 1',
        }),
      ]),
    );
    expect(
      file.records.single.draft?.text,
      '🚗 Rosie\nA car the user drives.\n🔋 Fuel: ⚡ ELECTRIC\nPlate: B-OB 1',
    );
    expect(file.records.single.draft?.measure, isNull);
  });

  test("a Pet's numeric Measurements become entries of a Tally of each "
      'unit, a part of her Note; taken again they add nothing, and a later '
      'one joins its Tally (obf-1290)', () async {
    final app = App(150);
    const miaId = '2a3b4c5d-6e7f-4a8b-9c0d-1e2f3a4b5c6d';
    const firstId = '4c5d6e7f-8a9b-4c0d-9e1f-3a4b5c6d7e8f';
    const secondId = '5d6e7f8a-9b0c-4d1e-8f2a-4b5c6d7e8f9a';
    const feverId = '6e7f8a9b-0c1d-4e2f-9a3b-5c6d7e8f9a0b';
    const tomId = '7f8a9b0c-1d2e-4f3a-8b4c-6d7e8f9a0b1c';
    const laterId = '8a9b0c1d-2e3f-4a4b-9c5d-7e8f9a0b1c2d';
    final petWithEmoji = TypeDescription.fromJson({
      'name': 'pet',
      'doc': 'A pet.',
      'texts': {'label': 'Pet', 'emoji': '🐾'},
      'kind': {
        'axt.ObjectField': {
          'name': AxtTypes.pet,
          'version': 1,
          'title': 'name',
          'fields': [
            _field('name', 'Name', {'axt.StringField': _empty}),
            _field('relations', 'Relations', {'axt.RelationField': _empty}),
          ],
        },
      },
    });
    final measured = measuredType;
    final mia = OutgoingRecord(miaId, petWithEmoji, {
      'name': 'Mia',
      'relations': <Object?>[],
    });
    final records = [
      mia,
      // Linked to Mia.
      OutgoingRecord(
        firstId,
        measured,
        measure(
          4200,
          1,
          'Mia',
          links: [
            relation(
              'c3c3c3c3-0000-4000-8000-000000000002',
              'axt.related',
              miaId,
            ),
          ],
        ),
      ),
      // Named by its subject alone, with notes.
      OutgoingRecord(
        secondId,
        measured,
        measure(4350, 15, 'Mia', notes: 'After the vet\nshe ate well'),
      ),
      // Another unit: a Tally of its own.
      OutgoingRecord(
        feverId,
        measured,
        measure(38.6, 15, 'Mia', quantity: 'Temperature', unit: 'Cel'),
      ),
      // A subject no Pet of the file is: a Note, as before.
      OutgoingRecord(tomId, measured, measure(5100, 15, 'Tom')),
    ];
    final file = await read(await app.write(0, records));
    final first = file.records.firstWhere((r) => r.id == firstId);
    expect(first.draft?.measure?.quantity, 'Weight');
    expect(first.draft?.measure?.unit, 'g');
    expect(first.draft?.measure?.value, '4.2');
    expect(first.draft?.measure?.at, DateTime.utc(2026, 11, 1, 8, 30));
    String entryOf(String id) => 'tallyEntry:${id.replaceAll('-', '')}';
    // The Notes, then the entries: one for each record taken.
    final [miaNote, tomNote, ...entries] = AxtFiles(ben)
        .take(file, [for (final r in file.records) r.id]);
    expect(entries, [
      for (final id in [firstId, secondId, feverId]) entryOf(id),
    ]);
    expect(Notes(ben).byId(miaNote)?.text.split('\n').first, '🐾 Mia');
    List<String> parts(String id) => [
      for (final p in Relations(ben).partsOf(id)) p.other.id,
    ];
    final [weights, fevers] = parts(miaNote);
    expect(Notes(ben).byId(weights)?.text, 'Weight');
    final tallies = Tallies(ben);
    final [weight] = tallies.byNote(weights)?.fields ?? <TallyField>[];
    expect((weight.name, weight.unit), ('Weight', 'g'));
    final [fever] = tallies.byNote(fevers)?.fields ?? <TallyField>[];
    expect((fever.name, fever.unit), ('Temperature', '°C'));
    final firstEntry = tallies.entryById(entryOf(firstId));
    expect(firstEntry?.noteId, weights);
    expect(firstEntry?.at, DateTime.utc(2026, 11, 1, 8, 30));
    expect(firstEntry?.values, {weight.id: 4.2});
    expect(
      tallies.entryById(entryOf(secondId))?.line,
      'After the vet she ate well',
    );
    expect(tallies.entryById(entryOf(feverId))?.values, {fever.id: 38.6});
    expect(tallies.entries(weights), hasLength(2));
    // Tom's weight stays a Note of its own, a part of nothing.
    expect(tallies.byNote(tomNote), isNull);
    expect(Relations(ben).heldBy(tomNote), isEmpty);
    expect(tallies.entryById(entryOf(tomId)), isNull);
    // The same file again: the entries are what it holds, nothing new.
    final before = ben.allEntries().length;
    final again = await read(await app.write(1, records));
    final entered = again.records.firstWhere((r) => r.id == firstId);
    expect(entered.kind, AxtRecordKind.stale);
    expect(entered.noteId, weights);
    expect(
      AxtFiles(ben).take(again, [for (final r in again.records) r.id]),
      isEmpty,
    );
    expect(ben.allEntries().length, before);
    // A later weight joins her Tally of grams.
    final later = await read(
      await app.write(2, [
        mia,
        OutgoingRecord(laterId, measured, measure(4400, 22, 'Mia')),
      ]),
    );
    expect(AxtFiles(ben).take(later, [for (final r in later.records) r.id]), [
      entryOf(laterId),
    ]);
    expect(tallies.entries(weights), hasLength(3));
    expect(tallies.entryById(entryOf(laterId))?.values, {weight.id: 4.4});
    expect(parts(miaNote), [weights, fevers]);
  });

  test('a new Tally is filed where the Note it is a part of is, and stays '
      'in Unsorted with one there (obf-1290)', () async {
    final app = App(150);
    final pet = TypeDescription.fromJson({
      'name': 'pet',
      'doc': 'A pet.',
      'texts': {'label': 'Pet'},
      'kind': {
        'axt.ObjectField': {
          'name': AxtTypes.pet,
          'version': 1,
          'title': 'name',
          'fields': [
            _field('name', 'Name', {'axt.StringField': _empty}),
          ],
        },
      },
    });
    const miaId = '2a3b4c5d-6e7f-4a8b-9c0d-1e2f3a4b5c6d';
    const leoId = '3b4c5d6e-7f8a-4b9c-8d0e-2f3a4b5c6d7e';
    final mia = OutgoingRecord(miaId, pet, {'name': 'Mia'});
    final leo = OutgoingRecord(leoId, pet, {'name': 'Leo'});
    final first = await read(await app.write(0, [mia, leo]));
    final [miaNote, leoNote] = AxtFiles(ben).take(first, [miaId, leoId]);
    final pets = Places(ben).addArea('Pets');
    Notes(ben).file(miaNote, pets.id);
    final later = await read(
      await app.write(1, [
        mia,
        leo,
        OutgoingRecord(
          '4c5d6e7f-8a9b-4c0d-9e1f-3a4b5c6d7e8f',
          measuredType,
          measure(4200, 1, 'Mia'),
        ),
        OutgoingRecord(
          '5d6e7f8a-9b0c-4d1e-8f2a-4b5c6d7e8f9a',
          measuredType,
          measure(900, 1, 'Leo'),
        ),
      ]),
    );
    AxtFiles(ben).take(later, [for (final r in later.records) r.id]);
    final [miaTally] = Relations(ben).partsOf(miaNote);
    expect(miaTally.other.place, pets.id);
    expect(miaTally.other.isUnsorted, isFalse);
    final [leoTally] = Relations(ben).partsOf(leoNote);
    expect(leoTally.other.place, isNull);
    expect(leoTally.other.isUnsorted, isTrue);
    expect(Tallies(ben).byNote(leoTally.other.id)?.fields, hasLength(1));
  });

  test("a Measurement's entry counts at its time on this Device's wall "
      'clock, a count has no unit, and one beyond what a field holds has '
      'none (obf-1290)', () async {
    // Central European time: summer time until 01:00 UTC on 25 October.
    DateTime berlin(DateTime utc) => utc.add(
      Duration(hours: utc.isBefore(DateTime.utc(2026, 10, 25, 1)) ? 2 : 1),
    );
    final app = App(150);
    final records = [
      (
        '1a1a1a1a-0000-4000-8000-000000000001',
        measure(4200, 24, 'Mia', at: floatingAt(24, month: 10)),
      ),
      (
        '1a1a1a1a-0000-4000-8000-000000000002',
        measure(4200, 25, 'Mia', at: floatingAt(25, month: 10)),
      ),
      (
        '1a1a1a1a-0000-4000-8000-000000000003',
        measure(4200, 25, 'Mia', at: floatingAt(25, month: 10, hour: 0)),
      ),
      (
        '1a1a1a1a-0000-4000-8000-000000000004',
        measure(3, 1, 'Mia', unit: '1', quantity: 'Treats'),
      ),
      (
        '1a1a1a1a-0000-4000-8000-000000000005',
        measure(
          38.6,
          1,
          'Mia',
          unit: 'Cel',
          at: {
            ...floatingAt(3, month: 12, hour: 10),
            'zone': 'Europe/Berlin',
            'offset_seconds': 3600,
            'instant_ms': 1796290200000,
          },
        ),
      ),
      ('1a1a1a1a-0000-4000-8000-000000000006', measure(2e12, 1, 'Mia')),
    ];
    final file = await AxtFiles(ben).read(
      await app.write(0, [
        for (final (id, value) in records)
          OutgoingRecord(id, measuredType, value),
      ]),
      wallClock: berlin,
    );
    final [summer, winter, early, treats, zoned, huge] = [
      for (final r in file.records) r.draft?.measure,
    ];
    expect(summer?.at, DateTime.utc(2026, 10, 24, 6, 30));
    expect(winter?.at, DateTime.utc(2026, 10, 25, 7, 30));
    expect(early?.at, DateTime.utc(2026, 10, 24, 22, 30));
    expect(
      (treats?.quantity, treats?.unit, treats?.value),
      ('Treats', '', '3'),
    );
    expect(
      zoned?.at,
      DateTime.fromMillisecondsSinceEpoch(1796290200000, isUtc: true),
    );
    expect((zoned?.unit, zoned?.value), ('°C', '38.6'));
    // NaN and infinities are left out: the library does not read them.
    expect(huge, isNull);
  });

  test('a Measurement taken as a Note before stays that Note when its Pet '
      'comes later (obf-1290)', () async {
    final app = App(150);
    const miaId = '2a3b4c5d-6e7f-4a8b-9c0d-1e2f3a4b5c6d';
    const weightId = '4c5d6e7f-8a9b-4c0d-9e1f-3a4b5c6d7e8f';
    final petWithName = TypeDescription.fromJson({
      'name': 'pet',
      'doc': 'A pet.',
      'texts': {'label': 'Pet'},
      'kind': {
        'axt.ObjectField': {
          'name': AxtTypes.pet,
          'version': 1,
          'title': 'name',
          'fields': [
            _field('name', 'Name', {'axt.StringField': _empty}),
          ],
        },
      },
    });
    final records = [
      OutgoingRecord(miaId, petWithName, {'name': 'Mia'}),
      OutgoingRecord(weightId, measuredType, measure(4200, 1, 'Mia')),
    ];
    // The weight alone, its Pet unticked: a Note, as it links to none.
    final file = await read(await app.write(0, records));
    final [weightNote] = AxtFiles(ben).take(file, [weightId]);
    expect(Notes(ben).byId(weightNote)?.text.split('\n').first, '📈 Weight');
    // The whole file later: the Pet comes, the weight stays that Note.
    final again = await read(await app.write(1, records));
    expect(again.records.last.kind, AxtRecordKind.stale);
    expect(again.records.last.noteId, weightNote);
    final [miaNote] = AxtFiles(ben)
        .take(again, [for (final r in again.records) r.id]);
    expect(Tallies(ben).all(), isEmpty);
    expect(
      Tallies(ben).entryById('tallyEntry:${weightId.replaceAll('-', '')}'),
      isNull,
    );
    expect(Relations(ben).partsOf(miaNote), isEmpty);
  });

  test("a relation to a record another person's Device says a Note came "
      'from is left out', () async {
    final app = App(150);
    const memoId = '9d0e1f2a-3b4c-4d5e-9f6a-7b8c9d0e1f2a';
    const visitId = '6a7b8c9d-0e1f-4a2b-8c3d-4e5f6a7b8c9d';
    // As a modified app in a Shared Area would: Cy's Device writes that a
    // Note of Ben's came from the record the visit names.
    final own = Notes(ben).capture('Milk').id;
    final cy = device(ticking(), 'Cy');
    final forged = AxtFrom(
      sender: hex(app.key),
      id: memoId,
      type: AxtTypes.note,
      version: 1,
    ).encode();
    ben.insert(cy.append(own, AxtKeys.from, forged));
    final file = await read(
      await app.write(0, [
        OutgoingRecord(
          visitId,
          visitType,
          visit('Vet visit', [
            relation(
              'a1a1a1a1-0000-4000-8000-000000000001',
              'axt.related',
              memoId,
            ),
          ]),
          withLinks: true,
        ),
      ]),
    );
    expect(file.records.single.draft!.relations, hasLength(1));
    final visitNote = AxtFiles(ben).take(file, [visitId]).single;
    expect(Relations(ben).heldBy(visitNote), isEmpty);
  });
}
