import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'ask_tools_test.dart' show readNote, utc;
import 'people_test.dart' show device;
import 'shared_areas_test.dart' show exchange, ticking;

/// Payment cards kept in an Account (obf-1379, ADR 0093): the number,
/// expiry, name on the card and security code, the number masked and
/// checked by Luhn, Search and the AI seeing only its last four digits.
void main() {
  const valid = '4111111111111111';
  const wrong = '4111111111111112';
  late DateTime Function() clock;
  late Store store;
  late Notes notes;
  late AccountNotes accounts;

  setUp(() {
    clock = ticking();
    store = device(clock, 'Ann');
    notes = Notes(store);
    accounts = AccountNotes(store);
  });

  /// A new Note of [text] made an Account in [currency].
  String account(String text, String currency, {String? place}) {
    final id = notes.capture(text, place: place).id;
    accounts.make(id, currency);
    return id;
  }

  group('a card number', () {
    test('is kept as digits, 12 to 19 of them', () {
      expect(AccountCards.numberOf(' 4111 1111-1111\u00a01111 '), valid);
      expect(AccountCards.numberOf('411111111111'), '411111111111');
      expect(
        AccountCards.numberOf('4111 1111 1111 1111 111'),
        '4111111111111111111',
      );
      for (final none in [
        '4111 1111 111',
        '4111 1111 1111 1111 1111',
        '4111 1111 1111 111O',
        '４１１１ 1111 1111 1111',
        '٤١١١ 1111 1111 1111',
        '4111.1111.1111.1111',
        '',
      ]) {
        expect(AccountCards.numberOf(none), isNull, reason: none);
      }
    });

    test('shows masked, in groups of four and by its last four', () {
      expect(AccountCards.masked(valid), '\u2022\u2022\u2022\u2022 1111');
      expect(AccountCards.lastFour('5555555555554444'), '4444');
      expect(AccountCards.grouped(valid), '4111 1111 1111 1111');
      expect(
        AccountCards.grouped('4111111111111111111'),
        '4111 1111 1111 1111 111',
      );
    });

    test('passes Luhn or is only marked', () {
      expect(AccountCards.isLuhnValid('4111 1111 1111 1111'), isTrue);
      expect(AccountCards.isLuhnValid('4012-8888-8888-1881'), isTrue);
      expect(AccountCards.isLuhnValid('5555 5555 5555 4444'), isTrue);
      expect(AccountCards.isLuhnValid('4111 1111 1111 1112'), isFalse);
      expect(AccountCards.isLuhnValid('4111'), isFalse);
      final visa = accounts.addCard('Visa', 'EUR', number: wrong);
      expect(accounts.byNote(visa)?.card?.number, wrong);
      expect(accounts.byNote(visa)?.card?.luhnValid, isFalse);
    });
  });

  group('an expiry', () {
    test('is read from MM/YY, MM/YYYY and YYYY-MM', () {
      for (final (typed, kept) in [
        ('05/27', '2027-05'),
        (' 5 / 27 ', '2027-05'),
        ('5/2027', '2027-05'),
        ('12/2030', '2030-12'),
        ('2027-05', '2027-05'),
        ('13/27', null),
        ('00/27', null),
        ('2027-13', null),
        ('05/7', null),
        ('05/027', null),
        ('005/27', null),
        ('05-27', null),
        ('May 2027', null),
        ('０５/27', null),
        ('', null),
      ]) {
        expect(AccountCards.expiryOf(typed), kept, reason: typed);
      }
      expect(AccountCards.shownExpiry('2027-05'), '05/27');
      expect(AccountCards.shownExpiry('soon'), 'soon');
    });

    test('holds through the last day of its month', () {
      expect(AccountCards.isExpired('2027-05', Day(2027, 5, 31)), isFalse);
      expect(AccountCards.isExpired('2027-05', Day(2027, 6, 1)), isTrue);
      expect(AccountCards.isExpired('2027-05', Day(2026, 12, 31)), isFalse);
      expect(AccountCards.isExpired('2027-05', Day(2028, 1, 1)), isTrue);
      expect(AccountCards.isExpired('none', Day(2028, 1, 1)), isFalse);
    });
  });

  group('Add card…', () {
    test('makes an Account of the person\'s own in a currency', () {
      final id = accounts.addCard(
        ' Visa ',
        'EUR',
        number: '4111 1111 1111 1111',
        expiry: '05/27',
        nameOnCard: ' ADA LOVELACE ',
        code: ' 123 ',
      );
      final note = notes.byId(id);
      expect(note?.text, 'Visa');
      final account = accounts.byNote(id);
      expect(account?.currency, 'EUR');
      expect(account?.isMine, isTrue);
      expect(accounts.accounts(), [id]);
      final card = account?.card;
      expect(card?.number, valid);
      expect(card?.expiry, '2027-05');
      expect(card?.nameOnCard, 'ADA LOVELACE');
      expect(card?.code, '123');
      expect(card?.masked, '\u2022\u2022\u2022\u2022 1111');
      expect(card?.luhnValid, isTrue);
      expect(store.current(id, AccountKeys.mine), isNull);
      // Out of Unsorted, as New Account in Finances.
      expect(notes.unsorted().map((n) => n.id), isNot(contains(id)));
    });

    test('names it by the masked number, never the whole of it', () {
      final id = accounts.addCard('', 'USD', number: '4012-8888-8888-1881');
      expect(notes.byId(id)?.text, '\u2022\u2022\u2022\u2022 1881');
      final named = accounts.addCard(' ', 'USD', nameOnCard: 'Ada');
      expect(notes.byId(named)?.text, 'Ada');
    });

    test('refuses what is no card, writing nothing', () {
      final before = store.allEntries().length;
      for (final add in <void Function()>[
        () => accounts.addCard('', 'EUR', code: '123'),
        () => accounts.addCard('Visa', 'eur'),
        () => accounts.addCard('Visa', 'EUR', number: '4111 1111 111'),
        () => accounts.addCard('Visa', 'EUR', expiry: '13/27'),
        () => accounts.addCard('Visa', 'EUR', nameOnCard: 'Ada\nLovelace'),
        () => accounts.addCard('Visa', 'EUR', code: '1\n2'),
      ]) {
        expect(add, throwsArgumentError);
      }
      expect(store.allEntries(), hasLength(before));
    });
  });

  group('setCard', () {
    test('sets, changes and removes the parts of any Account', () {
      final giro = account('Giro', 'EUR');
      expect(accounts.byNote(giro)?.card, isNull);
      expect(accounts.mayChangeCard(giro), isTrue);
      accounts.setCard(
        giro,
        number: '5555 5555 5555 4444',
        expiry: '2025-12',
        nameOnCard: 'Ann',
        code: '9876',
      );
      expect(accounts.byNote(giro)?.card?.lastFour, '4444');
      expect(store.current(giro, AccountKeys.cardNumber), '5555555555554444');
      expect(store.current(giro, AccountKeys.cardExpiry), '2025-12');
      final written = store.allEntries().length;
      // Only what differs is written; blank removes.
      accounts.setCard(
        giro,
        number: '5555-5555-5555-4444',
        expiry: '12/25',
        nameOnCard: 'Ann',
        code: ' ',
      );
      expect(store.allEntries(), hasLength(written + 1));
      expect(accounts.byNote(giro)?.card?.code, isNull);
      expect(
        () => accounts.setCard(
          giro,
          number: '5555',
          expiry: null,
          nameOnCard: null,
          code: null,
        ),
        throwsArgumentError,
      );
      accounts.setCard(
        giro,
        number: null,
        expiry: null,
        nameOnCard: null,
        code: null,
      );
      expect(accounts.byNote(giro)?.card, isNull);
      final plain = notes.capture('Plain').id;
      expect(accounts.mayChangeCard(plain), isFalse);
      expect(
        () => accounts.setCard(
          plain,
          number: valid,
          expiry: null,
          nameOnCard: null,
          code: null,
        ),
        throwsStateError,
      );
    });

    test('a value no app writes reads as none', () {
      final giro = account('Giro', 'EUR');
      store.append(giro, AccountKeys.cardNumber, '4111');
      store.append(giro, AccountKeys.cardExpiry, '2027-13');
      expect(accounts.byNote(giro)?.card, isNull);
      store.append(giro, AccountKeys.cardNumber, ' 4111 1111 1111 1111 ');
      expect(accounts.byNote(giro)?.card?.number, valid);
    });
  });

  group('search', () {
    test('finds a card by its last four digits only', () {
      final visa = accounts.addCard('Visa', 'EUR', number: valid, code: '737');
      for (final search in [Search(store), Search.scanning(store)]) {
        expect([for (final n in search.notes('1111')) n.id], [visa]);
        for (final query in [valid, '4111 1111 1111 1111', '41111111', '737']) {
          expect(search.notes(query), isEmpty, reason: query);
        }
      }
    });

    test('a card number on a Plain Note is no Account\'s', () {
      final plain = notes.capture('Plain').id;
      store.append(plain, AccountKeys.cardNumber, valid);
      expect(Search(store).notes('1111'), isEmpty);
      expect(Search.scanning(store).notes('1111'), isEmpty);
    });
  });

  group('the AI', () {
    test('reads the last four digits, never the number or the code', () {
      final visa = accounts.addCard(
        'Visa',
        'EUR',
        number: valid,
        expiry: '2025-12',
        nameOnCard: 'ADA LOVELACE',
        code: '8642',
      );
      final read = readNote(store, visa);
      expect((read['account'] as Map<String, Object?>)['card'], {
        'expired': true,
        'expiry': '2025-12',
        'hasCode': true,
        'last4': '1111',
        'luhnValid': true,
        'nameOnCard': 'ADA LOVELACE',
      });
      // Without the ids: a random id's 32 hex digits may hold any four
      // digits, the code among them, and that is no leak.
      final text = jsonEncode(read).replaceAll(RegExp(r'[0-9a-f]{32,}'), '');
      for (final leak in [valid, '4111 1111', '8642']) {
        expect(text, isNot(contains(leak)), reason: leak);
      }
      final found = store.askTool('find_notes', {
        'words': ['1111'],
      }, utc);
      expect(
        [
          for (final n
              in (jsonDecode(found.text) as Map<String, Object?>)['notes']
                  as List<Object?>)
            (n as Map<String, Object?>)['id'],
        ],
        [visa],
      );
      expect(found.text, isNot(contains(valid)));
      final whole = store.askTool('find_notes', {
        'words': [valid],
      }, utc);
      expect((jsonDecode(whole.text) as Map<String, Object?>)['found'], 0);
    });

    test('an Account without a card reads none', () {
      final giro = account('Giro', 'EUR');
      expect(
        (readNote(store, giro)['account'] as Map<String, Object?>)['card'],
        isNull,
      );
    });

    test('an AI Task never writes a card', () {
      final giro = account('Giro', 'EUR');
      final task = store.openAiTask();
      for (final key in [
        AccountKeys.cardNumber,
        AccountKeys.cardExpiry,
        AccountKeys.cardName,
        AccountKeys.cardCode,
      ]) {
        expect(
          () => store.drafting(task, () => store.append(giro, key, '1')),
          throwsA(isA<AiDraftRefused>()),
          reason: key,
        );
      }
    });
  });

  test('a card stays home when its Account goes into a Pack', () {
    final area = Places(store).addArea('Money').id;
    final visa = accounts.addCard(
      'Visa',
      'EUR',
      number: valid,
      expiry: '05/27',
      nameOnCard: 'ADA LOVELACE',
      code: '737',
    );
    notes.file(visa, area);
    final pack = store.packOf(area);
    expect(pack.notes.single.text, 'Visa');
    final file = jsonDecode(utf8.decode(store.writePack(pack, pack.allKeys())));
    final payload = (file as Map<String, Object?>)['pack']! as String;
    expect(pack.notes.single.account?.currency, 'EUR');
    for (final leak in [
      valid,
      'ADA LOVELACE',
      '737',
      '2027-05',
      AccountKeys.cardNumber,
      AccountKeys.cardCode,
    ]) {
      expect(payload, isNot(contains(leak)), reason: leak);
    }
  });

  group('in a Shared Area', () {
    late Store ben;
    late String area;

    setUp(() {
      ben = device(clock, 'Ben');
      area = store.share(Places(store).addArea('Household').id);
      exchange(ben, store, inviting: Invite(area, role: AreaRole.member));
    });

    test('only its author or a Manager changes a card, as a Login', () {
      final visa = accounts.addCard(
        'Visa',
        'EUR',
        number: valid,
        expiry: '05/27',
        code: '737',
      );
      notes.file(visa, area);
      exchange(ben, store);
      final his = AccountNotes(ben);
      // A Member reads the card, as a Login's password.
      expect(his.byNote(visa)?.card?.code, '737');
      expect(his.mayChangeCard(visa), isFalse);
      expect(
        () => his.setCard(
          visa,
          number: wrong,
          expiry: null,
          nameOnCard: null,
          code: null,
        ),
        throwsStateError,
      );
      // As a modified app would.
      final forged = [
        ben.append(visa, AccountKeys.cardNumber, '5555555555554444'),
        ben.append(visa, AccountKeys.cardCode, '000'),
      ];
      exchange(ben, store);
      final held = store.allEntries().map((e) => e.id).toSet();
      expect(held, containsAll(forged.map((e) => e.id)));
      expect(accounts.byNote(visa)?.card?.number, valid);
      expect(accounts.byNote(visa)?.card?.code, '737');
      // His own card there he changes, and so does she, a Manager.
      final own = Notes(ben).capture('Ben\'s card', place: area).id;
      his.make(own, 'EUR');
      his.setCard(
        own,
        number: wrong,
        expiry: null,
        nameOnCard: null,
        code: '111',
      );
      exchange(ben, store);
      expect(his.mayChangeCard(own), isTrue);
      expect(accounts.mayChangeCard(own), isTrue);
      accounts.setCard(
        own,
        number: wrong,
        expiry: '05/27',
        nameOnCard: null,
        code: '222',
      );
      exchange(ben, store);
      expect(his.byNote(own)?.card?.code, '222');
      expect(his.byNote(own)?.card?.expiry, '2027-05');
    });
  });

  group('autofill', () {
    test('offers every card with a number, those expired last', () {
      final old = accounts.addCard(
        'Old',
        'EUR',
        number: '5555 5555 5555 4444',
        expiry: '2025-12',
      );
      final visa = accounts.addCard(
        'Visa',
        'EUR',
        number: valid,
        expiry: '05/27',
        nameOnCard: 'ADA LOVELACE',
        code: '737',
      );
      accounts.addCard('No number', 'EUR', code: '123');
      final anna = PersonNotes(store).add('Anna Weber');
      final held = accounts.addBankAccount(
        anna,
        iban: 'DE89370400440532013000',
      );
      accounts.setCard(
        held,
        number: '4012 8888 8888 1881',
        expiry: null,
        nameOnCard: null,
        code: null,
      );
      final trashed = accounts.addCard('Gone', 'EUR', number: valid);
      notes.trash(trashed);
      final cards = Autofill.cards(store, today: Day(2026, 3, 1));
      expect([for (final c in cards) c.noteId], [held, visa, old]);
      final first = cards[1];
      expect(first.name, 'Visa');
      expect(first.number, valid);
      expect(first.expiryMonth, 5);
      expect(first.expiryYear, 2027);
      expect(first.nameOnCard, 'ADA LOVELACE');
      expect(first.code, '737');
      expect(first.expired, isFalse);
      expect(cards[2].expired, isTrue);
      expect(cards[0].expiryMonth, isNull);
    });
  });
}
