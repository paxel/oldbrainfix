import 'dart:convert';
import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// The wall clock of these tests: UTC.
DateTime utc(DateTime t) => t;

/// A store on a clock that starts on 2026-01-01 at 10:00 UTC and moves
/// one second per read.
Store ticking() {
  var now = DateTime.utc(2026, 1, 1, 10);
  final store = Store.inMemory(
    clock: () => now = now.add(const Duration(seconds: 1)),
  );
  addTearDown(store.close);
  return store;
}

/// The text the tool [name] handed back for [args], read as JSON.
Object? read(Store store, String name, Object? args) {
  final out = store.askTool(name, args, utc);
  expect(out.isError, isFalse, reason: out.text);
  return jsonDecode(out.text);
}

Map<String, Object?> readNote(Store store, String id) =>
    read(store, 'read_note', {'id': id}) as Map<String, Object?>;

void main() {
  late Store store;
  late Notes notes;
  late Places places;

  setUp(() {
    store = ticking();
    notes = Notes(store);
    places = Places(store);
  });

  group('as the AI sees the store', () {
    test('a hidden Note has no history, fields or type there', () {
      final shown = notes.capture('Tax return').id;
      final hidden = notes.capture('Tax debts').id;
      store.setHiddenFromAi(hidden, true);
      expect(store.history(hidden), isNotEmpty);
      store.forAi(() {
        expect(store.history(hidden), isEmpty);
        expect(store.loggedHistory(hidden), isEmpty);
        expect(store.currentFields(hidden), isEmpty);
        expect(store.history(shown), isNotEmpty);
        expect(store.entitiesOfType(NoteKeys.typeNote), [shown]);
        expect(store.entitiesWithPrefix('note:'), [shown]);
        expect(store.historiesOf([shown, hidden]).keys, [shown]);
        expect(store.loggedHistoriesOf([shown, hidden]).keys, [shown]);
        expect(store.currentFieldsOf([shown, hidden]).keys, [shown]);
        expect(store.historiesFieldsOf([shown, hidden], {NoteKeys.text}).keys, [
          shown,
        ]);
        expect(store.loggedFieldsOf([shown, hidden], {NoteKeys.text}).keys, [
          shown,
        ]);
        expect(store.currentFieldsOfType(NoteKeys.typeNote).keys, [shown]);
        expect(Notes(store).byId(hidden), isNull);
      });
      // Outside it, everything reads as before.
      expect(
        store.entitiesOfType(NoteKeys.typeNote),
        unorderedEquals([shown, hidden]),
      );
      expect(Notes(store).byId(hidden)?.text, 'Tax debts');
    });

    test('a Note in a hidden Area and what lies on it are left out', () {
      final area = places.addArea('Diary').id;
      final filed = notes.capture('Kidney letter', place: area).id;
      final merged = notes.capture('Kidney, later').id;
      notes.merge(merged, filed);
      final left = notes.capture('Kidney beans').id;
      store.setHiddenFromAi(area, true);
      store.forAi(() {
        expect(store.entitiesOfType(NoteKeys.typeNote), [left]);
        expect([
          for (final (entity, _) in store.fieldsWithPrefix(NoteKeys.merged))
            entity,
        ], isEmpty);
        expect(Places(store).areas(), isEmpty);
      });
      expect(
        {
          for (final (entity, _) in store.fieldsWithPrefix(NoteKeys.merged))
            entity,
        },
        {merged},
      );
    });

    test('nothing worked out inside is kept, nor taken from what was', () {
      notes.capture('#garden');
      final hidden = notes.capture('#private').id;
      store.setHiddenFromAi(hidden, true);
      List<String> tags() => [for (final n in TagTree(store).tree()) n.name];
      // What is worked out inside is not kept for outside…
      expect(store.forAi(tags), ['garden']);
      expect(tags(), ['garden', 'private']);
      // …nor what was kept outside taken inside.
      expect(store.forAi(tags), ['garden']);
    });

    test('the scope ends with its body, also when it throws', () {
      final hidden = notes.capture('Diary').id;
      store.setHiddenFromAi(hidden, true);
      expect(
        () => store.forAi<void>(() => throw StateError('broke')),
        throwsStateError,
      );
      expect(store.readsForAi, isFalse);
      expect(store.history(hidden), isNotEmpty);
      store.forAi(() {
        store.forAi(() => expect(store.readsForAi, isTrue));
        expect(store.history(hidden), isEmpty);
      });
      expect(store.history(hidden), isNotEmpty);
    });
  });

  test('only the reading tools are offered and no other name writes', () {
    final note = notes.capture('Dentist');
    final area = places.addArea('Health');
    expect([for (final t in askTools()) t['name']], askToolNames);
    expect(store.askTool('read_note', {'id': note.id}, utc).isError, isFalse);
    // The write and set-up tools are gone (ADR 0058): each is refused as
    // a tool there is none of, and nothing is written.
    final logged = store.allEntries().length;
    for (final (gone, args) in [
      ('file_note', {'id': note.id, 'place': area.id}),
      ('edit_note', {'id': note.id, 'text': 'Changed'}),
      ('add_area', {'name': 'Attic'}),
      ('capture_note', {'text': 'New'}),
      ('read_photo', <String, Object?>{}),
    ]) {
      final out = store.askTool(gone, args, utc);
      expect(out.isError, isTrue, reason: gone);
      expect(out.text, 'no tool $gone');
    }
    expect(store.allEntries().length, logged);
    expect(notes.byId(note.id)?.place, isNull);
  });

  test('a tool hands out its keys sorted and without spaces', () {
    final note = notes.capture('Plain ☐ box');
    final out = store.askTool('read_note', {'id': note.id}, utc);
    final keys = (jsonDecode(out.text) as Map<String, Object?>).keys.toList();
    expect(keys, [...keys]..sort());
    expect(out.text, jsonEncode(sortedJson(jsonDecode(out.text))));
    expect(out.text, contains('"codeLanguage":null,"description":null'));
  });

  test('attached files are read with their texts but never their bytes', () {
    final long = 'Rent ' * 1000;
    NewFile file(String name, String bytes, int? pages) => NewFile(
      name: name,
      bytes: Uint8List.fromList(utf8.encode(bytes)),
      pages: pages,
    );
    final lease = notes.capture(
      '',
      files: [
        file('Lease.pdf', '%PDF-1.4 lease', 2),
        file('Scan.pdf', '%PDF-1.4 scan', 40),
        file('plan.dwg', 'dwg', null),
      ],
    );
    final [pdf, scan, dwg] = [for (final a in lease.attachments) a.hash];
    // A text beside the file, as versions before obf-1234 kept one.
    store.append(lease.id, NoteKeys.fileText(pdf), FileTexts.tidy(long));
    final note = readNote(store, lease.id);
    final files = note['attachments'] as List<Object?>;
    final first = files[0] as Map<String, Object?>;
    expect(first['name'], 'Lease.pdf');
    expect(first['type'], 'application/pdf');
    expect(first['size'], 14);
    expect(first['pages'], 2);
    expect(first['textState'], 'read');
    expect(first['textLength'], 4999);
    expect((first['text'] as String).length, attachmentTextChars);
    expect((files[1] as Map<String, Object?>)['textState'], 'fromComputer');
    expect((files[2] as Map<String, Object?>)['textState'], 'none');
    expect(jsonEncode(note), isNot(contains('%PDF')));
    expect(
      read(store, 'read_attachment_text', {
        'note': lease.id,
        'file': pdf,
        'from': 4990,
        'size': 100,
      }),
      {'file': pdf, 'from': 4990, 'text': 'Rent Rent', 'total': 4999},
    );
    for (final hash in [scan, dwg]) {
      final none = store.askTool('read_attachment_text', {
        'note': lease.id,
        'file': hash,
      }, utc);
      expect(none.isError, isTrue);
    }
  });

  test('the Areas list in the person\'s own order', () {
    final work = places.addArea('Work').id;
    places.addArea('Home');
    store.moveArea(work, 0);
    final listed =
        read(store, 'list_places', <String, Object?>{}) as List<Object?>;
    expect(
      [for (final a in listed) (a as Map<String, Object?>)['name']],
      ['Work', 'Home'],
    );
    expect((listed.first as Map<String, Object?>)['access'], 'owner');
  });

  test('the tags list by their levels', () {
    notes.capture('#Life/health/back and #life/work');
    notes.capture('#Life/health');
    notes.capture('#garten');
    final gone = notes.capture('#gone');
    notes.trash(gone.id);
    expect(read(store, 'list_tags', <String, Object?>{}), [
      {'children': <Object?>[], 'name': 'garten', 'notes': 1, 'tag': '#garten'},
      {
        'children': [
          {
            'children': [
              {
                'children': <Object?>[],
                'name': 'back',
                'notes': 1,
                'tag': '#Life/health/back',
              },
            ],
            'name': 'health',
            'notes': 2,
            'tag': '#Life/health',
          },
          {
            'children': <Object?>[],
            'name': 'work',
            'notes': 1,
            'tag': '#Life/work',
          },
        ],
        'name': 'Life',
        'notes': 2,
        'tag': '#Life',
      },
    ]);
  });

  test('a Line checked Once today reads struck and gone for the day', () {
    final shop = notes.capture('Shop\nMilk\nEggs');
    final lists = ShoppingLists(store);
    lists.make(shop.id);
    final eggs = lists.byNote(shop.id, utc)?.lines[1].id ?? '';
    lists.setReappear(eggs, Reappear.once);
    lists.check(eggs, utc);
    List<Object?> lines() => [
      for (final l in readNote(store, shop.id)['lines'] as List<Object?>)
        if (l case {'text': final t, 'struck': final s, 'gone': final g})
          (t, s, g),
    ];
    expect(lines(), [('Milk', false, false), ('Eggs', true, true)]);
    // Checked on a day before, it is gone from here too.
    store.append(eggs, ChecklistKeys.checked, '2025-12-31T10:00:00.000Z');
    expect(lines(), [('Milk', false, false)]);
  });

  test('Notes name their kind and parts', () {
    final plain = notes.capture('Plain ☐ box').id;
    final tallies = Tallies(store);
    final run = notes.capture('Run').id;
    final field = tallies.addField(run, name: 'Run', unit: 'km');
    tallies.setTarget(run, field, 5000);
    final trip = notes.capture('Trip\nBag\n Socks').id;
    Checklists(store).make(trip);
    final shop = notes.capture('Shop\nMilk').id;
    ShoppingLists(store).make(shop);
    final bank = notes.capture('Call the bank').id;
    final frog = Frogs(store).spawn(bank);
    final workout = Sessions(store).spawn(
      bank,
      Schedule(
        start: Day(2026, 1, 1),
        times: [ClockTime(8, 0)],
        rule: Recurrence.parse('FREQ=DAILY'),
      ),
      pool: [run],
      count: 1,
      rule: SessionRule.least,
    );
    Object? at(String id, List<Object> path) {
      Object? value = readNote(store, id);
      for (final step in path) {
        value = switch ((value, step)) {
          (final Map<String, Object?> m, final String k) => m[k],
          (final List<Object?> l, final int i) => l[i],
          _ => null,
        };
      }
      return value;
    }

    expect(at(plain, ['kind']), 'plain');
    expect(at(run, ['kind']), 'tally');
    expect(at(trip, ['kind']), 'checklist');
    expect(at(shop, ['kind']), 'shoppingList');
    expect(at(bank, ['kind']), 'session');
    expect(at(bank, ['frog']), frog.id);
    expect(at(bank, ['sessions']), [workout.id]);
    expect(at(run, ['tally', 'fields', 0, 'unit']), 'km');
    expect(at(run, ['tally', 'fields', 0, 'target']), 5.0);
    expect(at(trip, ['lines', 1, 'text']), 'Socks');
    expect(at(trip, ['lines', 1, 'group']), isA<String>());
    // A new Line is Once (obf-1356).
    expect(at(shop, ['lines', 0, 'reappear']), {'kind': 'once'});
    expect(at(shop, ['agenda']), 'count');
    expect(at(trip, ['name']), 'Trip');
    expect(at(trip, ['description']), '');
    expect(at(trip, ['agenda']), 'lines');
    expect(at(plain, ['name']), isNull);
    expect(at(plain, ['agenda']), isNull);
    expect(at(bank, ['frogs', 0, 'id']), frog.id);
    expect(at(bank, ['routines', 0, 'session', 'picking']), 'least');
    expect(at(bank, ['routines', 0, 'session', 'pool']), [run]);
    expect(at(bank, ['session', 'pool']), [run]);
    expect(at(bank, ['session', 'routines']), [workout.id]);
    expect(at(trip, ['session']), isNull);
    expect(at(plain, ['boxes', 0, 'state']), 'open');
  });

  test('a Tally Hidden from AI is left out of a Session\'s pool', () {
    final tallies = Tallies(store);
    final run = notes.capture('Run').id;
    tallies.addField(run, name: 'Run');
    final weight = notes.capture('Weight').id;
    tallies.addField(weight, name: 'Weight');
    final workout = notes.capture('Workout').id;
    Sessions(store).spawn(
      workout,
      Schedule(start: Day(2026, 1, 1), times: [ClockTime(8, 0)]),
      pool: [run, weight],
      count: 1,
      rule: SessionRule.random,
    );
    store.setHiddenFromAi(weight, true);
    final read = readNote(store, workout);
    expect((read['session'] as Map<String, Object?>)['pool'], [run]);
    expect(jsonEncode(read), isNot(contains(weight)));
  });

  test('the check-offs are read with their dates and by range', () {
    final pills = notes.capture('Pills').id;
    final routines = Routines(store);
    final routine = routines.spawn(
      pills,
      Schedule(
        start: Day(2026, 1, 1),
        times: [ClockTime(8, 0)],
        rule: Recurrence.parse('FREQ=DAILY'),
      ),
    );
    final first = Occurrence(Day(2026, 1, 1), ClockTime(8, 0));
    routines.markDone(routine.id, first);
    final offs = read(store, 'read_check_offs', {'note': pills});
    expect(offs, [
      {
        'at': isA<String>(),
        'day': '2026-01-01',
        'note': pills,
        'occurrence': first.key,
        'routine': routine.id,
      },
    ]);
    expect(read(store, 'read_check_offs', {'routine': routine.id}), offs);
    expect(
      read(store, 'read_check_offs', {'note': pills, 'from': '2026-01-02'}),
      isEmpty,
    );
    final bad = store.askTool('read_check_offs', {'from': 'October'}, utc);
    expect(bad.isError, isTrue);
    expect(bad.text, 'from is no day YYYY-MM-DD');
  });

  test('a Note is titled by its name, past the Extracted text header', () {
    final memo = notes.capture('-----8<--------\n# Extracted text\nHello');
    final trip = notes.capture('Trip to Rome');
    Relations(store).relate(trip.id, memo.id, RelationKinds.about);
    final out = read(store, 'find_notes', {
      'words': ['hello'],
    }) as Map<String, Object?>;
    final found =
        (out['notes'] as List<Object?>).single as Map<String, Object?>;
    expect(found['title'], 'Hello');
    final trips =
        read(store, 'read_note', {'id': trip.id}) as Map<String, Object?>;
    final relation =
        (trips['relations'] as List<Object?>).single as Map<String, Object?>;
    expect(relation['title'], 'Hello');
  });

  test('a Note without words is titled by the English word the app shows '
      '(obf-1364)', () {
    NewFile file(String name, int n) =>
        NewFile(name: name, bytes: Uint8List.fromList([n]));
    final photo = notes
        .capture(
          '',
          photos: [
            Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9, 1]),
          ],
        )
        .id;
    final memo = notes
        .capture(
          '',
          recordings: [
            Uint8List.fromList([0x52, 0x49, 0x46, 0x46, 1]),
          ],
        )
        .id;
    final lease = notes.capture('', files: [file('Lease.pdf', 1)]).id;
    final nameless = notes.capture('', files: [file('', 2)]).id;
    final socks = notes.capture('Socks\nTent').id;
    Checklists(store).makeFromText(socks);
    final milk = notes.capture('Milk').id;
    ShoppingLists(store).makeFromText(milk);
    final bank = notes.capture('user: x\npass: y').id;
    Logins(store).make(bank);
    final anna = notes.capture('').id;
    PersonNotes(store).make(anna);
    final giro = notes.capture('').id;
    AccountNotes(store).make(giro, 'EUR');
    // A Note that holds nothing (obf-1395).
    final empty = notes.capture('').id;
    final out =
        read(store, 'list_notes', <String, Object?>{}) as Map<String, Object?>;
    final titles = {
      for (final n in out['notes'] as List<Object?>)
        if (n case {'id': final String id, 'title': final Object? title})
          id: title,
    };
    expect(titles, {
      photo: 'Photo',
      memo: 'Voice recording',
      lease: 'Lease.pdf',
      nameless: 'Attachment',
      socks: 'Checklist',
      milk: 'Shopping List',
      bank: 'Login',
      anna: 'Person',
      giro: 'Account',
      empty: 'Plain Note',
    });
    // As a relation's other Note too.
    final trip = notes.capture('Trip to Rome').id;
    Relations(store).relate(trip, photo, RelationKinds.about);
    final trips =
        read(store, 'read_note', {'id': trip}) as Map<String, Object?>;
    final relation =
        (trips['relations'] as List<Object?>).single as Map<String, Object?>;
    expect(relation['title'], 'Photo');
  });

  test('find_notes ranks the Notes holding most words first', () {
    final one = notes.capture('Insurance: the bike is covered');
    final both = notes.capture(
      'Bike insurance letter\nThe policy number is 77-3',
    );
    notes.capture('Groceries');
    final gone = notes.capture('Bike trip insurance');
    notes.trash(gone.id);
    final out = read(store, 'find_notes', {
      'words': ['insurance', 'policy', '  '],
    }) as Map<String, Object?>;
    expect(out['found'], 2);
    final found = [
      for (final n in out['notes'] as List<Object?>) n as Map<String, Object?>,
    ];
    expect(found[0]['id'], both.id);
    expect(found[0]['title'], 'Bike insurance letter');
    expect(found[0]['words'], ['insurance', 'policy']);
    expect(found[1]['id'], one.id);
    expect(found[0]['excerpt'], contains('policy number is 77-3'));
    expect(found[0].containsKey('text'), isFalse);
    final limited = read(store, 'find_notes', {
      'words': ['insurance'],
      'limit': 1,
    }) as Map<String, Object?>;
    expect(limited['notes'], hasLength(1));
    expect(limited['found'], 2);
    final none = store.askTool('find_notes', {'words': <String>[]}, utc);
    expect(none.text, 'words holds no word');
    final odd = store.askTool('find_notes', {
      'words': ['bike', 1],
    }, utc);
    expect(odd.text, 'words holds no text: 1');
  });

  test('an excerpt counts characters, not code units', () {
    final note = notes.capture('🙂' * 100 + ' the key is under the mat');
    final out = read(store, 'find_notes', {
      'words': ['MAT'],
    }) as Map<String, Object?>;
    final excerpt =
        ((out['notes'] as List<Object?>).single
                as Map<String, Object?>)['excerpt']
            as String;
    // From 60 characters before "mat" on, after "…": 63 and the mark.
    expect(excerpt.runes.length, 64);
    expect(excerpt, startsWith('…🙂'));
    expect(excerpt, endsWith('under the mat'));
    expect(note.id, isNotEmpty);
  });

  test('list_new lists the Notes captured or amended since, newest first', () {
    final old = notes.capture('Old Note');
    notes.capture('Older Note');
    final fresh = notes.capture('Fresh Note');
    final since = fresh.captured.toUtc().toIso8601String();
    notes.amend(old.id, 'A new line');
    final out =
        read(store, 'list_new', {'since': since}) as Map<String, Object?>;
    expect(out['found'], 2);
    final listed = [
      for (final n in out['notes'] as List<Object?>) n as Map<String, Object?>,
    ];
    expect(listed[0]['id'], old.id);
    expect(listed[0]['amended'], isA<String>());
    expect(listed[1]['id'], fresh.id);
    expect(listed[1]['unsorted'], isTrue);
    expect(listed[1]['amended'], isNull);
    expect(
      (read(store, 'list_new', {'since': '2026-01-01'})
          as Map<String, Object?>)['found'],
      3,
    );
    expect(
      (read(store, 'list_new', {'since': '2026-01-02'})
          as Map<String, Object?>)['found'],
      0,
    );
    final bad = store.askTool('list_new', {'since': 'soon'}, utc);
    expect(bad.isError, isTrue);
    expect(bad.text, 'since is no day YYYY-MM-DD nor ISO 8601 time');
  });

  test('list_notes lists titles, kinds, places and times, never the text', () {
    final health = places.addArea('Health');
    final back = places.addTopic(health.id, 'Back');
    final diary = places.addArea('Diary');
    final dentist = notes.capture(
      'Dentist\nFriday at 9:00 with Dr. Kiwi',
      place: health.id,
    );
    final physio = notes.capture('Physio\nStretch twice daily', place: back.id);
    final loose = notes.capture('Loose thought\nbody-words-here');
    final hidden = notes.capture('Hidden tax\nprivate');
    store.setHiddenFromAi(hidden.id, true);
    final letter = notes.capture('Letter', place: diary.id);
    store.setHiddenFromAi(diary.id, true);
    notes.trash(notes.capture('Gone').id);
    final amend = notes.amend(dentist.id, 'Moved to Monday');
    Map<String, Object?> list(Map<String, Object?> args) =>
        read(store, 'list_notes', args) as Map<String, Object?>;
    List<Object?> ids(Map<String, Object?> out) => [
      for (final n in out['notes'] as List<Object?>)
        (n as Map<String, Object?>)['id'],
    ];
    final all = store.askTool('list_notes', <String, Object?>{}, utc);
    for (final secret in [
      'Kiwi',
      'Stretch',
      'body-words-here',
      'Monday',
      'private',
      hidden.id,
      letter.id,
      diary.id,
    ]) {
      expect(all.text, isNot(contains(secret)), reason: secret);
    }
    final listed = jsonDecode(all.text) as Map<String, Object?>;
    expect(listed['found'], 3);
    expect(ids(listed), [loose.id, physio.id, dentist.id]);
    final [first, second, third] = [
      for (final n in listed['notes'] as List<Object?>)
        n as Map<String, Object?>,
    ];
    expect(first, {
      'area': null,
      'captured': loose.captured.toUtc().toIso8601String(),
      'changed': null,
      'id': loose.id,
      'kind': 'plain',
      'place': null,
      'title': 'Loose thought',
      'topic': null,
      'unsorted': true,
    });
    expect(second['area'], {'id': health.id, 'name': 'Health'});
    expect(second['topic'], {'id': back.id, 'name': 'Back'});
    expect(second['kind'], 'plain');
    expect(third['title'], 'Dentist');
    expect(third['topic'], isNull);
    expect(third['changed'], amend.created.toUtc().toIso8601String());
    expect(ids(list({'place': health.id})), [physio.id, dentist.id]);
    expect(ids(list({'place': back.id})), [physio.id]);
    expect(ids(list({'unsorted': true, 'place': health.id})), [loose.id]);
    final page = list({'from': 1, 'limit': 1});
    expect(
      [page['found'], page['from'], ids(page)],
      [
        3,
        1,
        [physio.id],
      ],
    );
    // A hidden Area reads as one there is none of.
    for (final place in [diary.id, 'area:none']) {
      final out = store.askTool('list_notes', {'place': place}, utc);
      expect(out.isError, isTrue);
      expect(out.text, 'not an Area or Topic: $place');
    }
  });

  test('read_tally_entries reads the latest 200 entries, newest first', () {
    final tallies = Tallies(store);
    final run = notes.capture('Run').id;
    final laps = tallies.addField(run, name: 'Laps');
    final stretched = tallies.addField(run, name: 'Stretched', check: true);
    final start = DateTime.utc(2026, 1, 1);
    final added = [
      for (var i = 0; i < 202; i++)
        tallies.add(
          run,
          values: {laps: i.toDouble(), if (i.isEven) stretched: 1},
          line: i == 201 ? 'In the park' : '',
          at: start.add(Duration(hours: i)),
        ),
    ];
    final weight = notes.capture('Weight').id;
    final kilos = tallies.addField(weight, name: 'Weight', unit: 'kg');
    tallies.add(weight, values: {kilos: 80});
    store.setHiddenFromAi(weight, true);
    final logged = store.allEntries().length;
    final out = read(store, 'read_tally_entries', {
      'note': run,
    }) as Map<String, Object?>;
    expect(out['found'], 202);
    final entries = [
      for (final e in out['entries'] as List<Object?>)
        e as Map<String, Object?>,
    ];
    expect(entries.length, 200);
    expect(entries.first, {
      'at': '2026-01-09T09:00:00.000Z',
      'day': '2026-01-09',
      'id': added.last.id,
      'line': 'In the park',
      'sets': [
        {laps: 201.0},
      ],
      'values': [
        {'field': laps, 'name': 'Laps', 'unit': '', 'value': 201.0},
      ],
    });
    expect(entries[1]['values'], [
      {'field': laps, 'name': 'Laps', 'unit': '', 'value': 200.0},
      {'field': stretched, 'name': 'Stretched', 'unit': '', 'value': 1.0},
    ]);
    expect(entries.last['id'], added[2].id);
    final day = read(store, 'read_tally_entries', {
      'note': run,
      'from': '2026-01-02',
      'until': '2026-01-02',
    }) as Map<String, Object?>;
    expect(day['found'], 24);
    expect((day['entries'] as List<Object?>).length, 24);
    // A Tally Hidden from AI is none, and nothing is written.
    final hidden = store.askTool('read_tally_entries', {'note': weight}, utc);
    expect(hidden.isError, isTrue);
    expect(hidden.text, 'not a Tally: $weight');
    // The id is random and may hold "80" itself.
    expect(hidden.text.replaceAll(weight, ''), isNot(contains('80')));
    final bad = store.askTool('read_tally_entries', {
      'note': run,
      'from': 'soon',
    }, utc);
    expect([bad.isError, bad.text], [true, 'from is no day YYYY-MM-DD']);
    expect(store.allEntries().length, logged);
  });

  test('the asking tools leave out what is Hidden from AI', () {
    final area = places.addArea('Diary');
    final shown = notes.capture('Tax return 2026');
    final hidden = notes.capture('Tax debts, private');
    final filed = notes.capture("Tax adviser's letter", place: area.id);
    notes.amend(shown.id, 'tax receipts');
    store.setHiddenFromAi(hidden.id, true);
    store.setHiddenFromAi(area.id, true);
    for (final (name, args) in [
      (
        'find_notes',
        {
          'words': ['tax'],
        },
      ),
      ('list_new', {'since': '2026-01-01'}),
      ('list_notes', <String, Object?>{}),
    ]) {
      final out = store.askTool(name, args, utc);
      expect(
        (jsonDecode(out.text) as Map<String, Object?>)['found'],
        1,
        reason: name,
      );
      for (final secret in [hidden.id, filed.id, 'private', 'adviser']) {
        expect(out.text, isNot(contains(secret)), reason: name);
      }
    }
    for (final (name, args) in [
      ('read_note', {'id': hidden.id}),
      ('read_note', {'id': filed.id}),
    ]) {
      final out = store.askTool(name, args, utc);
      expect(out.isError, isTrue);
      expect(out.text, 'not a Note: ${args['id']}');
    }
    expect(read(store, 'list_places', <String, Object?>{}), isEmpty);
    // Outside the tools the Notes are there as ever.
    expect(Notes(store).byId(hidden.id), isNotNull);
  });

  test('an Import into a hidden Area names no Area', () {
    final area = places.addArea('Diary').id;
    final home = places.addArea('Home').id;
    final note = notes.capture('Garden', place: home).id;
    store.append(note, ImportKeys.source, 'Keep/Garden.json');
    store.append(note, ImportKeys.importArea, area);
    expect(readNote(store, note)['importedFrom'], {
      'importArea': area,
      'path': 'Keep/Garden.json',
    });
    store.setHiddenFromAi(area, true);
    expect(readNote(store, note)['importedFrom'], {
      'importArea': null,
      'path': 'Keep/Garden.json',
    });
  });
}
