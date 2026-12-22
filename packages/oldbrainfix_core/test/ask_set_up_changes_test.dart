import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'ask_changes_test.dart' show change, refused, ticking, utc;

/// What the change tool [name] answered [args] with, read from its JSON.
Map<String, Object?> output(Store store, String name, Object? args) {
  final out = store.askTool(name, args, utc, mayChange: true);
  expect(out.isError, isFalse, reason: out.text);
  final json = jsonDecode(out.text) as Map<String, Object?>;
  expect(json['pending'], 'kept once the user accepts the AI Task');
  return json;
}

/// Accepts the AI Task waiting.
void accept(Store store) {
  final task = store.aiTask;
  expect(task, isNotNull);
  if (task != null) store.acceptPending(task);
}

/// A schedule of every day at 08:00 from 2026-01-01.
Schedule daily() => Schedule(
  start: Day(2026, 1, 1),
  times: [ClockTime(8, 0)],
  rule: Recurrence.parse('FREQ=DAILY'),
);

/// The change tools the phone's Ask got with obf-1355: every change tool
/// of the desktop's, word for word.
void main() {
  late Store store;
  late Notes notes;

  setUp(() {
    store = ticking();
    notes = Notes(store);
  });

  test('the phone offers every change tool of the desktop (obf-1355)', () {
    expect(askChangeToolNames, hasLength(65));
    expect([for (final t in askChangeTools()) t['name']], askChangeToolNames);
    for (final name in [
      'make_person',
      'set_person',
      'join_persons',
      'make_tally',
      'make_session',
      'make_list',
      'make_frog',
      'make_account',
      'set_account',
      'add_category',
      'relate_notes',
      'set_up_mailbox',
    ]) {
      expect(askChangeToolNames, contains(name));
    }
  });

  group('a Note\'s Code text', () {
    test('takes a language known here, only as code', () {
      final code = notes.capture('fn main() {}', format: TextFormats.code).id;
      change(store, 'set_code_language', {
        'id': code,
        'language': 'source.rust',
      });
      expect(
        refused(store, 'set_code_language', {
          'id': code,
          'language': 'source.nope',
        }),
        contains('no code language source.nope'),
      );
      final plain = notes.capture('Milk').id;
      expect(
        refused(store, 'set_code_language', {
          'id': plain,
          'language': 'source.rust',
        }),
        contains('is not code'),
      );
      accept(store);
      expect(notes.byId(code)?.codeLanguage, 'source.rust');
    });
  });

  group('Tallies and Sessions', () {
    test('a Tally is made with its fields, bar and sets, then tuned', () {
      final note = notes.capture('Workout').id;
      final made = output(store, 'make_tally', {
        'id': note,
        'fields': [
          {'name': 'Push-ups', 'target': 20},
          {'name': 'Stretched', 'check': true},
        ],
        'bar': 'week',
        'sets': 3,
      });
      final fields = made['fields'] as List<Object?>;
      expect(fields, hasLength(2));
      final pushUps = fields.first as String;
      expect(
        refused(store, 'make_tally', {
          'id': note,
          'fields': [
            {'name': 'Again'},
          ],
        }),
        contains('is a Tally already'),
      );
      change(store, 'rename_tally_field', {
        'id': note,
        'field': pushUps,
        'name': 'Push-ups each',
      });
      change(store, 'set_tally_field', {
        'id': note,
        'field': pushUps,
        'rule': 'max',
      });
      expect(
        refused(store, 'set_tally_field', {'id': note, 'field': pushUps}),
        contains('nothing to set'),
      );
      expect(
        refused(store, 'set_tally', {'id': note}),
        contains('nothing to set'),
      );
      expect(
        refused(store, 'set_tally', {'id': note, 'bar': 'decade'}),
        contains('bar is no day'),
      );
      accept(store);
      final tally = Tallies(store).byNote(note);
      expect(tally?.bar, TallyPeriod.week);
      expect(tally?.sets, 3);
      expect(tally?.field(pushUps)?.name, 'Push-ups each');
      expect(tally?.field(pushUps)?.rule, TallyRule.max);
      expect(
        [for (final f in tally?.fields ?? <TallyField>[]) f.check],
        [false, true],
      );
    });

    test('a field is added, refused when its kind is no flag', () {
      final note = notes.capture('Reading').id;
      expect(
        refused(store, 'make_tally', {'id': note, 'fields': <Object?>[]}),
        contains('fields needs at least one field'),
      );
      expect(
        refused(store, 'add_tally_field', {
          'id': note,
          'name': 'Pages',
          'check': 'yes',
        }),
        contains('check is no true or false'),
      );
      final field =
          output(store, 'add_tally_field', {
                'id': note,
                'name': 'Pages',
              })['field']
              as String;
      change(store, 'remove_tally_field', {'id': note, 'field': field});
      accept(store);
      expect(Tallies(store).byNote(note)?.field(field)?.hidden, isTrue);
    });

    test('a Session is made from a text with a Routine, then set', () {
      final tallies = Tallies(store);
      final squats = notes.capture('Squats').id;
      tallies.addField(squats, name: 'Reps');
      final plank = notes.capture('Plank').id;
      tallies.addField(plank, name: 'Seconds', unit: 's');
      final made = output(store, 'make_session', {
        'text': 'Morning workout',
        'pool': [squats, plank],
        'count': 1,
        'picking': 'random',
        'start': '2026-01-02',
        'times': ['07:00'],
      });
      final session = made['id'] as String;
      expect(made['routine'], isA<String>());
      change(store, 'set_session', {
        'id': session,
        'count': 2,
        'weekdayCounts': {'6': 1},
      });
      expect(
        refused(store, 'set_session', {'id': session}),
        contains('nothing to set'),
      );
      expect(
        refused(store, 'make_session', {'pool': <String>[]}),
        contains('a note or a text is needed'),
      );
      accept(store);
      final setup = Sessions(store).setupOf(session);
      expect(setup?.pool, [squats, plank]);
      expect(setup?.count, 2);
      expect(setup?.counts, {6: 1});
      expect(setup?.rule, SessionRule.random);
    });

    test('a Session keeps the Tallies Hidden from AI in its pool', () {
      final tallies = Tallies(store);
      final seen = notes.capture('Squats').id;
      tallies.addField(seen, name: 'Reps');
      final hidden = notes.capture('Weight').id;
      tallies.addField(hidden, name: 'kg', unit: 'kg');
      final lunges = notes.capture('Lunges').id;
      tallies.addField(lunges, name: 'Reps');
      final session = notes.capture('Workout').id;
      Sessions(store).make(
        session,
        pool: [seen, hidden],
        count: 1,
        rule: SessionRule.rolling,
      );
      store.setHiddenFromAi(hidden, true);
      change(store, 'set_session', {
        'id': session,
        'pool': [lunges],
      });
      accept(store);
      expect(Sessions(store).setupOf(session)?.pool, [lunges, hidden]);
    });
  });

  group('Checklists, Shopping Lists and Frogs', () {
    test('a Checklist is made of a text, its Lines changed', () {
      final note = notes.capture('Weekly:\nMilk\nEggs').id;
      change(store, 'make_list', {'id': note, 'list': 'checklist'});
      final line = output(store, 'add_line', {
        'id': note,
        'text': 'Bread',
      })['line'];
      expect(line, isA<String>());
      change(store, 'rename_line', {'id': line, 'text': 'Rye bread'});
      change(store, 'group_line', {'id': line, 'under': true});
      change(store, 'set_checklist_agenda', {'id': note, 'agenda': 'count'});
      expect(
        refused(store, 'set_checklist_agenda', {
          'id': note,
          'agenda': 'sometimes',
        }),
        contains('no way to show sometimes'),
      );
      expect(
        refused(store, 'set_reappear', {'id': line, 'reappear': 'once'}),
        contains('not a Line of a Shopping List'),
      );
      accept(store);
      final list = Checklists(store).byNote(note);
      expect(
        [for (final l in list?.lines ?? <Line>[]) l.text],
        ['Milk', 'Eggs', 'Rye bread'],
      );
      expect(list?.line('$line')?.inGroup, isTrue);
      expect(Checklists(store).onAgenda(note), ListOnAgenda.count);
    });

    test('a text with a checked line, or a checked list, is refused', () {
      final ticked = notes.capture('Trip:\n✓ Passport\nTickets').id;
      expect(
        refused(store, 'make_list', {'id': ticked, 'list': 'checklist'}),
        contains('lines marked'),
      );
      final note = notes.capture('Trip:\nPassport').id;
      final checklists = Checklists(store)..makeFromText(note);
      final passport = checklists.byNote(note)?.lines.first.id;
      expect(passport, isNotNull);
      if (passport != null) checklists.check(passport);
      expect(
        refused(store, 'switch_list', {'id': note}),
        contains('has checked Lines'),
      );
      final plain = notes.capture('Milk').id;
      expect(
        refused(store, 'list_to_plain', {'id': plain}),
        contains('neither a Checklist nor a Shopping List'),
      );
      expect(store.aiTask, isNull);
    });

    test("a Shopping List's Line gets its reappear time", () {
      final note = notes.capture('Shop:\nBread').id;
      ShoppingLists(store).makeFromText(note);
      final bread = ShoppingLists(store).byNote(note, utc)?.lines.first.id;
      change(store, 'set_reappear', {
        'id': bread,
        'reappear': 'after',
        'count': 2,
        'unit': 'week',
      });
      expect(
        refused(store, 'set_reappear', {
          'id': bread,
          'reappear': 'after',
          'count': 100,
          'unit': 'week',
        }),
        contains('is not from 1 to 99'),
      );
      change(store, 'set_shopping_agenda', {'id': note, 'agenda': 'lines'});
      accept(store);
      final list = ShoppingLists(store).byNote(note, utc);
      expect(list?.lines.first.reappear.code, '2w');
      expect(ShoppingLists(store).onAgenda(note), ListOnAgenda.lines);
    });

    test('a Frog is made and made plain again', () {
      final note = notes.capture('Tax return').id;
      expect(
        refused(store, 'frog_to_plain', {'id': note}),
        contains('no open Frog'),
      );
      final frog = output(store, 'make_frog', {'id': note})['frog'];
      expect(frog, isA<String>());
      accept(store);
      expect(Frogs(store).ofNote(note).where((f) => !f.isDone), hasLength(1));
      change(store, 'frog_to_plain', {'id': note});
      accept(store);
      expect(Frogs(store).open(), isEmpty);
    });
  });

  group('Persons (Q17)', () {
    test('a Person is made and given an address', () {
      final note = notes.capture('Ada Lovelace').id;
      change(store, 'make_person', {
        'id': note,
        'givenName': 'Ada',
        'familyName': 'Lovelace',
        'birthday': '1815-12-10',
        'phones': [
          {'label': 'mobile', 'number': '+44 20 1234'},
        ],
      });
      accept(store);
      change(store, 'set_person', {
        'id': note,
        'addresses': [
          {
            'label': 'home',
            'street': '12 St James Square',
            'locality': 'London',
          },
        ],
      });
      accept(store);
      final person = PersonNotes(store).byNote(note);
      expect(person?.givenName, 'Ada');
      expect(person?.familyName, 'Lovelace');
      expect(person?.birthday?.value, '1815-12-10');
      expect(person?.phones.single.number, '+44 20 1234');
      expect(person?.addresses.single.street, '12 St James Square');
      expect(person?.addresses.single.locality, 'London');
    });

    test('what set_person refuses', () {
      final plain = notes.capture('Milk').id;
      expect(
        refused(store, 'set_person', {'id': plain, 'givenName': 'x'}),
        contains('not a Person'),
      );
      final person = PersonNotes(store).add('Ada');
      expect(
        refused(store, 'make_person', {'id': person}),
        contains('is a Person already'),
      );
      expect(
        refused(store, 'set_person', {'id': person}),
        contains('nothing to set'),
      );
      expect(
        refused(store, 'set_person', {'id': person, 'birthday': 'soon'}),
        contains('no birthday'),
      );
      expect(
        refused(store, 'set_person', {'id': person, 'phones': 'x'}),
        contains('phones needs a list'),
      );
      expect(
        refused(store, 'set_person', {
          'id': person,
          'emails': ['ada@example.org'],
        }),
        contains('emails needs objects'),
      );
      expect(store.aiTask, isNull);
    });

    test('a Join moves the other\'s Routine and trashes it', () {
      final persons = PersonNotes(store);
      final keep = persons.add('Ada Lovelace');
      final gone = persons.add('Ada L.');
      final routine = Routines(store).spawn(gone, daily());
      expect(
        refused(store, 'join_persons', {
          'id': keep,
          'other': gone,
          'picks': {'phones': 'left'},
        }),
        contains('no field to pick: phones'),
      );
      expect(
        refused(store, 'join_persons', {
          'id': keep,
          'other': gone,
          'picks': {'prefix': 'both'},
        }),
        contains('prefix: left or right'),
      );
      change(store, 'join_persons', {
        'id': keep,
        'other': gone,
        'picks': {'name': 'left'},
      });
      accept(store);
      expect(notes.byId(gone)?.isTrashed, isTrue);
      expect(Routines(store).byId(routine.id)?.noteId, keep);
    });

    test("a Routine's Note is moved by a Join only", () {
      final persons = PersonNotes(store);
      final keep = persons.add('Ada Lovelace');
      final gone = persons.add('Ada L.');
      final routine = Routines(store).spawn(gone, daily());
      final task = store.openAiTask();
      expect(
        () => store.forAi(
          () => store.drafting(
            task,
            () => store.append(routine.id, RoutineKeys.note, keep),
          ),
        ),
        throwsA(isA<AiDraftRefused>()),
      );
    });

    test("a Person's picture is never written", () {
      final person = PersonNotes(store).add('Ada');
      final task = store.openAiTask();
      expect(
        () => store.drafting(
          task,
          () => store.append(person, PersonKeys.photo, 'abc'),
        ),
        throwsA(isA<AiDraftRefused>()),
      );
    });
  });

  group('Accounts, categories and import columns', () {
    test('an Account is made in a currency, written once', () {
      final note = notes.capture('Household').id;
      expect(
        refused(store, 'make_account', {'id': note, 'currency': 'euro'}),
        contains('no currency'),
      );
      change(store, 'make_account', {'id': note, 'currency': 'eur'});
      accept(store);
      expect(AccountNotes(store).byNote(note)?.currency, 'EUR');
      expect(
        refused(store, 'make_account', {'id': note, 'currency': 'USD'}),
        contains('is an Account already'),
      );
      final task = store.openAiTask();
      expect(
        () => store.drafting(
          task,
          () => store.append(note, AccountKeys.currency, 'USD'),
        ),
        throwsA(isA<AiDraftRefused>()),
      );
    });

    test('categories are added on top of each other, renamed, ruled', () {
      expect(
        output(store, 'add_category', {'name': ' Pets '})['category'],
        'Pets',
      );
      // The second reads the list with the first drafted.
      output(store, 'add_category', {'name': 'Garden'});
      expect(
        refused(store, 'add_category', {'name': 'pets'}),
        contains('not a new category'),
      );
      final renamed = output(store, 'rename_category', {
        'category': 'Pets',
        'name': 'Animals',
      });
      expect(renamed['category'], 'Pets');
      expect(
        refused(store, 'rename_category', {
          'category': 'Transfer',
          'name': 'Moved',
        }),
        contains('not a category of the list'),
      );
      final rule = output(store, 'set_payee_rule', {
        'payee': ' REWE ',
        'category': 'food',
      });
      expect(rule['category'], AccountCategoryKeys.food);
      expect(rule['payee'], 'rewe');
      expect(
        refused(store, 'set_payee_rule', {
          'payee': 'REWE',
          'category': 'Holidays',
        }),
        contains('not a category'),
      );
      accept(store);
      final categories = AccountCategories(store);
      final values = [for (final c in categories.categories()) c.value];
      expect(values, containsAll(['Pets', 'Garden']));
      expect(categories.nameOf('Pets'), 'Animals');
      expect(categories.categoryForPayee('REWE'), AccountCategoryKeys.food);
    });

    test("a category of the person's is never taken out", () {
      AccountCategories(store).addCategory('Pets');
      final task = store.openAiTask();
      expect(
        () => store.drafting(
          task,
          () => store.append(
            PersonSettingKeys.entity,
            AccountCategoryKeys.categories,
            '[]',
          ),
        ),
        throwsA(isA<AiDraftRefused>()),
      );
    });

    test('the import columns of an Account are set; of a hidden one not', () {
      final account = notes.capture('Giro').id;
      AccountNotes(store).make(account, 'EUR');
      final set = output(store, 'set_import_columns', {
        'note': account,
        'date': 'Datum',
        'amount': 'Betrag',
        'payeeOut': '',
        'payeeIn': 'Zahlungspflichtige*r',
        'text': ['Verwendungszweck', ' Umsatztyp '],
        'reference': 'Kundenreferenz',
      });
      expect(set['columns'], {
        'amount': 'Betrag',
        'date': 'Datum',
        'payeeIn': 'Zahlungspflichtige*r',
        'payeeOut': null,
        'reference': 'Kundenreferenz',
        'status': null,
        'text': ['Verwendungszweck', 'Umsatztyp'],
      });
      // The text is a list of header names.
      for (final text in [
        'Verwendungszweck',
        ['Verwendungszweck', 1],
      ]) {
        expect(
          refused(store, 'set_import_columns', {
            'note': account,
            'date': 'Datum',
            'amount': 'Betrag',
            'text': text,
          }),
          contains('text'),
        );
      }
      final plain = notes.capture('Milk').id;
      expect(
        refused(store, 'set_import_columns', {
          'note': plain,
          'date': 'Datum',
          'amount': 'Betrag',
        }),
        contains('not an Account'),
      );
      accept(store);
      expect(
        AccountStatements(store).importColumns(account),
        const ImportColumns(
          date: 'Datum',
          amount: 'Betrag',
          payeeIn: 'Zahlungspflichtige*r',
          text: ['Verwendungszweck', 'Umsatztyp'],
          reference: 'Kundenreferenz',
        ),
      );
      final hidden = notes.capture('Savings').id;
      AccountNotes(store).make(hidden, 'EUR');
      store.setHiddenFromAi(hidden, true);
      // Read outside the AI's view, where the Account is known: the
      // mark alone refuses it.
      final task = store.openAiTask();
      expect(
        () => store.drafting(
          task,
          () => store.append(
            PersonSettingKeys.entity,
            AccountStatementKeys.importColumns(hidden),
            const ImportColumns(date: 'Datum', amount: 'Betrag').encode(),
          ),
        ),
        throwsA(isA<AiDraftRefused>()),
      );
    });

    test('no other setting of the person is written', () {
      final task = store.openAiTask();
      expect(
        () => store.drafting(
          task,
          () => store.append(PersonSettingKeys.entity, 'dateStyle', 'ymd'),
        ),
        throwsA(isA<AiDraftRefused>()),
      );
      // Nor whether it reads the bank details (obf-1362, ADR 0090).
      expect(
        () => store.drafting(
          task,
          () => store.append(
            PersonSettingKeys.entity,
            AccountStatementKeys.aiReadsDetails,
            PersonSettingKeys.on,
          ),
        ),
        throwsA(isA<AiDraftRefused>()),
      );
    });
  });

  group('Relations and the mailbox', () {
    test('Notes are related, their Relation removed, parts ordered', () {
      final a = notes.capture('Trip').id;
      final b = notes.capture('Hotel').id;
      expect(
        refused(store, 'relate_notes', {
          'id': a,
          'other': b,
          'kind': 'x.friend',
        }),
        contains('not a kind of Relation'),
      );
      change(store, 'relate_notes', {
        'id': a,
        'other': b,
        'kind': RelationKinds.related,
        'note': 'booked',
      });
      accept(store);
      final relation = Relations(store).heldBy(a).single;
      expect(relation.target, b);
      expect(relation.note, 'booked');
      change(store, 'remove_relation', {'id': a, 'relation': relation.id});
      accept(store);
      expect(Relations(store).heldBy(a), isEmpty);

      final book = notes.capture('Book').id;
      final one = notes.capture('Chapter one').id;
      final two = notes.capture('Chapter two').id;
      final relations = Relations(store);
      for (final part in [one, two]) {
        relations.relate(part, book, RelationKinds.partOf);
      }
      change(store, 'order_parts', {
        'id': book,
        'parts': [two, one],
      });
      accept(store);
      expect(Relations(store).partsOrderOf(book), [two, one]);
    });

    test('no Relation reaches a Note Hidden from AI', () {
      final a = notes.capture('Trip').id;
      final hidden = notes.capture('Diary').id;
      store.setHiddenFromAi(hidden, true);
      refused(store, 'relate_notes', {
        'id': a,
        'other': hidden,
        'kind': RelationKinds.related,
      });
      final task = store.openAiTask();
      expect(
        () => store.forAi(
          () => store.drafting(
            task,
            () => store.append(
              a,
              RelationKeys.of('r1'),
              Relation.value(RelationKinds.related, hidden, ''),
            ),
          ),
        ),
        throwsA(isA<AiDraftRefused>()),
      );
    });

    test('the mailbox is set up, never its password', () {
      final made = output(store, 'set_up_mailbox', {
        'host': 'imap.example.org',
        'username': 'ada@example.org',
      });
      expect(made['port'], 993);
      expect(made['hasPassword'], isFalse);
      expect(
        refused(store, 'set_up_mailbox', {
          'host': 'imap.example.org',
          'username': 'ada@example.org',
          'port': '993',
        }),
        contains('port is a whole number'),
      );
      accept(store);
      final setup = Mail(store).setup;
      expect(setup?.host, 'imap.example.org');
      final task = store.openAiTask();
      expect(
        () => store.drafting(
          task,
          () => store.append(
            PersonSettingKeys.entity,
            MailKeys.mailboxPassword,
            jsonEncode({
              'host': 'imap.example.org',
              'password': 'x',
              'username': 'ada@example.org',
            }),
          ),
        ),
        throwsA(isA<AiDraftRefused>()),
      );
      // Mails filed into another Area than the mailbox has.
      expect(
        () => store.drafting(
          task,
          () => store.append(
            PersonSettingKeys.entity,
            MailKeys.mailbox,
            Mail.mailboxValue(
              host: 'imap.example.org',
              port: 993,
              username: 'ada@example.org',
              area: 'area:other',
            ),
          ),
        ),
        throwsA(isA<AiDraftRefused>()),
      );
    });
  });
}
