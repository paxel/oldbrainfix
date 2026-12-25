import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'ask_changes_test.dart' show change, refused, ticking, utc;
import 'ask_set_up_changes_test.dart' show accept;
import 'ask_tools_test.dart' show readNote;

/// Bank accounts a Person holds (obf-1363, ADR 0092): an Account's IBAN,
/// BIC and holder, Mine, the Relation "holds", search by IBAN and the
/// AI's tools for them.
void main() {
  const valid = 'DE89370400440532013000';
  const spaced = 'DE89 3704 0044 0532 0130 00';
  late Store store;
  late Notes notes;
  late AccountNotes accounts;
  late PersonNotes persons;

  setUp(() {
    store = ticking();
    notes = Notes(store);
    accounts = AccountNotes(store);
    persons = PersonNotes(store);
  });

  group('an IBAN', () {
    test('is kept compact, in capitals, shown in groups of four', () {
      expect(
        AccountIbans.compact(' de89 3704\u00a00044\t0532 0130 00 '),
        valid,
      );
      expect(AccountIbans.grouped(valid), spaced);
      expect(AccountIbans.grouped('de89 3704 0044 0532 0130 00'), spaced);
      expect(AccountIbans.grouped('NO9386011117947'), 'NO93 8601 1117 947');
      expect(AccountIbans.grouped(''), '');
      // Other letters stay as they are.
      expect(AccountIbans.compact('dé 89'), 'Dé89');
    });

    test('passes ISO 13616 mod 97, a wrong one marked only', () {
      expect(AccountIbans.isValid(valid), isTrue);
      expect(AccountIbans.isValid('de89 3704 0044 0532 0130 00'), isTrue);
      expect(AccountIbans.isValid('GB82 WEST 1234 5698 7654 32'), isTrue);
      expect(AccountIbans.isValid('NO9386011117947'), isTrue);
      for (final wrong in [
        'DE88 3704 0044 0532 0130 00',
        'DE89 3704 0044 0532 0130 01',
        'DE89 3704',
        '89DE 3704 0044 0532 0130 00',
        'DE89 3704 0044 0532 0130 0é',
        '',
      ]) {
        expect(AccountIbans.isValid(wrong), isFalse, reason: wrong);
      }
      final giro = notes.capture('Giro').id;
      accounts.make(giro, 'EUR');
      accounts.setDetails(
        giro,
        iban: 'DE88 3704 0044 0532 0130 00',
        bic: ' cobadeffxxx ',
        holder: ' Anna Weber ',
      );
      final account = accounts.byNote(giro);
      expect(account?.iban, 'DE88370400440532013000');
      expect(account?.ibanValid, isFalse);
      expect(account?.bic, 'COBADEFFXXX');
      expect(account?.holder, 'Anna Weber');
      expect(
        () => accounts.setDetails(giro, iban: null, bic: null, holder: 'A\nB'),
        throwsArgumentError,
      );
      expect(accounts.byNote(giro)?.holder, 'Anna Weber');
      accounts.setDetails(giro, iban: ' ', bic: null, holder: null);
      expect(accounts.byNote(giro)?.iban, isNull);
      expect(store.current(giro, AccountKeys.iban), isNull);
    });
  });

  group('Mine', () {
    test('an Account made before, or in Finances, is Mine', () {
      final giro = notes.capture('Giro').id;
      accounts.make(giro, 'EUR');
      expect(store.current(giro, AccountKeys.mine), isNull);
      expect(accounts.isMine(giro), isTrue);
      expect(accounts.byNote(giro)?.isMine, isTrue);
      expect(accounts.accounts(), [giro]);
      // Only "false" is not Mine; another value from elsewhere is.
      store.append(giro, AccountKeys.mine, 'no');
      expect(accounts.isMine(giro), isTrue);
      expect(accounts.accounts(), [giro]);
    });

    test('one not Mine is left out of the list and every total', () {
      final giro = notes.capture('Giro').id;
      final other = notes.capture('Other').id;
      accounts
        ..make(giro, 'EUR')
        ..make(other, 'EUR');
      accounts.add(giro, date: Day(2026, 1, 2), amount: 100);
      accounts.add(other, date: Day(2026, 1, 2), amount: 5000);
      accounts.setMine(other, false);
      expect(store.current(other, AccountKeys.mine), AccountKeys.notMine);
      expect(accounts.accounts(), [giro]);
      expect(accounts.allAccounts(), [giro, other]..sort());
      final totals = accounts.totals([giro, other]);
      expect([for (final t in totals) (t.currency, t.balance)], [('EUR', 100)]);
      final month = accounts.monthTotals([giro, other], Day(2026, 1, 15));
      expect([for (final t in month) t.income], [100]);
      accounts.setMine(other, true);
      expect(store.current(other, AccountKeys.mine), isNull);
      expect(accounts.accounts(), [giro, other]..sort());
    });
  });

  group('Add bank account… of a Person', () {
    test('makes an Account where the Person is, held by it, not Mine and '
        'without a currency', () {
      final people = Places(store).addArea('People').id;
      final anna = persons.add('Anna Weber\nNeighbour', place: people);
      expect(accounts.mayAddBankAccount(anna), isTrue);
      final id = accounts.addBankAccount(
        anna,
        iban: 'de89 3704 0044 0532 0130 00',
        bic: 'COBADEFFXXX',
        holder: 'Anna Weber',
      );
      final note = notes.byId(id);
      expect(note?.text, spaced);
      expect(note?.place, people);
      final account = accounts.byNote(id);
      expect(account?.currency, isNull);
      expect(account?.isMine, isFalse);
      expect(account?.iban, valid);
      expect(account?.ibanValid, isTrue);
      expect(account?.bic, 'COBADEFFXXX');
      expect(account?.holder, 'Anna Weber');
      final held = Relations(store).heldBy(anna).single;
      expect((held.kind, held.target), (RelationKinds.holds, id));
      expect(accounts.accounts(), isEmpty);
      expect(accounts.allAccounts(), [id]);
      expect(
        [for (final h in accounts.holdersOf(id)) (h.person.id, h.name)],
        [(anna, 'Anna Weber')],
      );
      expect(
        [
          for (final a in accounts.accountsHeldBy(anna))
            (a.note.id, a.account.iban),
        ],
        [(id, valid)],
      );
      // A name typed is its text.
      final savings = accounts.addBankAccount(
        anna,
        name: 'Sparkasse',
        iban: valid,
      );
      expect(notes.byId(savings)?.text, 'Sparkasse');
      expect(accounts.accountsHeldBy(anna), hasLength(2));
    });

    test('refuses nothing to keep and a holder of two lines, writing '
        'nothing', () {
      final anna = persons.add('Anna Weber');
      final plain = notes.capture('Plain').id;
      final before = store.allEntries().length;
      expect(() => accounts.addBankAccount(anna), throwsArgumentError);
      expect(
        () => accounts.addBankAccount(anna, iban: valid, holder: 'Anna\nWeber'),
        throwsArgumentError,
      );
      expect(
        () => accounts.addBankAccount(plain, iban: valid),
        throwsStateError,
      );
      expect(accounts.mayAddBankAccount(plain), isFalse);
      expect(store.allEntries(), hasLength(before));
    });

    test('a currency is given once, one of two decimals while it holds '
        'Transactions', () {
      final anna = persons.add('Anna Weber');
      final id = accounts.addBankAccount(anna, iban: valid);
      expect(accounts.maySetCurrency(id), isTrue);
      expect(accounts.maySetCurrency(id, currency: 'JPY'), isTrue);
      accounts.setMine(id, true);
      accounts.add(id, date: Day(2026, 1, 2), amount: 250);
      expect(accounts.maySetCurrency(id, currency: 'JPY'), isFalse);
      expect(() => accounts.setCurrency(id, 'JPY'), throwsStateError);
      accounts.setCurrency(id, 'EUR');
      expect(accounts.byNote(id)?.currency, 'EUR');
      expect(accounts.maySetCurrency(id), isFalse);
      expect(() => accounts.setCurrency(id, 'CHF'), throwsStateError);
      expect(
        [
          for (final t in accounts.totals([id])) t.currency,
        ],
        ['EUR'],
      );
    });
  });

  test('a Person in the trash holds nothing shown', () {
    final anna = persons.add('Anna Weber');
    final id = accounts.addBankAccount(anna, iban: valid);
    notes.trash(anna);
    expect(accounts.holdersOf(id), isEmpty);
    expect(accounts.byNote(id)?.iban, valid);
  });

  group('search', () {
    test('finds an IBAN with or without spaces, in any case', () {
      final anna = persons.add('Anna Weber');
      final id = accounts.addBankAccount(anna, name: 'Sparkasse', iban: valid);
      for (final search in [Search(store), Search.scanning(store)]) {
        for (final query in [
          spaced,
          valid,
          'de89370400440532013000',
          'de89 3704 0044',
          '0532 0130',
          '05320130',
        ]) {
          expect(
            [for (final n in search.notes(query)) n.id],
            [id],
            reason: query,
          );
        }
        expect(search.notes('DE89 37040044'), isEmpty);
      }
    });

    test('an IBAN on a Plain Note is no Account\'s', () {
      final plain = notes.capture('Plain').id;
      store.append(plain, AccountKeys.iban, valid);
      expect(Search(store).notes(valid), isEmpty);
      expect(Search.scanning(store).notes(valid), isEmpty);
    });
  });

  group('the AI', () {
    test('reads the bank details and finds an Account by its IBAN', () {
      final anna = persons.add('Anna Weber');
      final id = accounts.addBankAccount(
        anna,
        name: 'Sparkasse',
        iban: spaced,
        bic: 'COBADEFFXXX',
        holder: 'Anna Weber',
      );
      expect(readNote(store, id)['account'], {
        'balance': '0.00',
        'bic': 'COBADEFFXXX',
        'card': null,
        'currency': null,
        'holder': 'Anna Weber',
        'iban': valid,
        'ibanValid': true,
        'mine': false,
        'transactions': 0,
      });
      final relations = readNote(store, anna)['relations'] as List<Object?>;
      expect(relations, hasLength(1));
      expect(relations.single, containsPair('kind', RelationKinds.holds));
      expect(relations.single, containsPair('holds', true));
      for (final words in [
        [spaced],
        ['de89370400440532013000'],
        ['DE89', '3704'],
      ]) {
        final out = store.askTool('find_notes', {'words': words}, utc);
        final found = jsonDecode(out.text) as Map<String, Object?>;
        expect(
          [
            for (final n in found['notes'] as List<Object?>)
              (n as Map<String, Object?>)['id'],
          ],
          [id],
          reason: '$words',
        );
      }
    });

    test('drafts an Account a Person holds, never Mine', () {
      final anna = persons.add('Anna Weber');
      final note = notes.capture('Refund to this account').id;
      expect(
        refused(store, 'make_account', {'id': note}),
        contains('currency is missing'),
      );
      expect(
        refused(store, 'make_account', {'id': note, 'person': note}),
        contains('not a Person'),
      );
      change(store, 'make_account', {
        'id': note,
        'person': anna,
        'iban': spaced,
        'holder': 'Anna Weber',
      });
      // Nothing reached the log before Accept.
      expect(accounts.isAccount(note), isFalse);
      accept(store);
      final account = accounts.byNote(note);
      expect(account?.isMine, isFalse);
      expect(account?.currency, isNull);
      expect(account?.iban, valid);
      expect(account?.holder, 'Anna Weber');
      expect([for (final h in accounts.holdersOf(note)) h.person.id], [anna]);
      change(store, 'set_account', {'id': note, 'bic': 'cobadeffxxx'});
      expect(
        refused(store, 'set_account', {'id': note}),
        contains('nothing to set'),
      );
      accept(store);
      expect(accounts.byNote(note)?.bic, 'COBADEFFXXX');
      expect(accounts.byNote(note)?.iban, valid);
      // The user's own Account, made with its details.
      final giro = notes.capture('Giro').id;
      change(store, 'make_account', {
        'id': giro,
        'currency': 'EUR',
        'iban': valid,
      });
      accept(store);
      expect(accounts.byNote(giro)?.isMine, isTrue);
      expect(accounts.byNote(giro)?.iban, valid);
    });

    test('never sets Mine of an Account there is', () {
      final giro = notes.capture('Giro').id;
      accounts.make(giro, 'EUR');
      final anna = persons.add('Anna Weber');
      final held = accounts.addBankAccount(anna, iban: valid);
      final task = store.openAiTask();
      for (final (id, value) in [
        (giro, AccountKeys.notMine),
        (giro, 'true'),
        (held, null),
        (held, 'true'),
      ]) {
        expect(
          () => store.drafting(
            task,
            () => store.append(id, AccountKeys.mine, value),
          ),
          throwsA(isA<AiDraftRefused>()),
          reason: '$id $value',
        );
      }
      // Not even while making one: only not Mine.
      final plain = notes.capture('Plain').id;
      expect(
        () => store.drafting(
          task,
          () => store.append(plain, AccountKeys.mine, 'true'),
        ),
        throwsA(isA<AiDraftRefused>()),
      );
    });
  });

  test('two Persons joined that hold one Account leave one Relation', () {
    final anna = persons.add('Anna Weber');
    final copy = persons.add('Anna Weber');
    final id = accounts.addBankAccount(anna, iban: valid);
    accounts.makeHeld(notes.capture('Second').id, copy);
    Relations(store).relate(copy, id, RelationKinds.holds);
    PersonJoin(store).join(anna, copy);
    expect([
      for (final r in Relations(store).heldBy(anna)) (r.kind, r.target),
    ], hasLength(2));
    expect(
      [
        for (final r in Relations(store).heldBy(anna))
          if (r.target == id) r.kind,
      ],
      [RelationKinds.holds],
    );
    expect([for (final h in accounts.holdersOf(id)) h.person.id], [anna]);
    expect(Relations(store).heldBy(copy), isEmpty);
  });
}
