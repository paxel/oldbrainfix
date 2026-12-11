import 'dart:convert';
import 'dart:math';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'ask_tools_test.dart' show readNote, ticking, utc;

void main() {
  late Store store;
  late Notes notes;
  late Logins logins;

  setUp(() {
    store = ticking();
    notes = Notes(store);
    logins = Logins(store);
  });

  group('a text read as a Login', () {
    test('its labelled lines and its address fill the fields', () {
      final made = loginOfText(
        'Amazon\nuser: emil@example.org\nPass: geheim 42\n'
        'https://www.amazon.de/login\nCustomer 123',
      );
      expect(made.name, 'Amazon');
      expect(made.username, 'emil@example.org');
      expect(made.password, 'geheim 42');
      expect(made.addresses, ['https://www.amazon.de/login']);
      expect(made.oneTimeCode, isNull);
      expect(made.description, 'Customer 123');
    });

    test('several labels share a line, a comma before each', () {
      final made = loginOfText(
        'Mail\nuser: emil, pass: link->locked/emailpass.md',
      );
      expect(made.username, 'emil');
      expect(made.password, 'link->locked/emailpass.md');
      expect(made.description, '');
      // A comma before words that are no label stays in the value.
      expect(loginOfText('X\npw: a, b, c').password, 'a, b, c');
    });

    test('German labels, an app and a one-time code link', () {
      final made = loginOfText(
        'Bank\nBenutzername: 4711\nKENNWORT: x y\napp: de.bank.app\n'
        'url: bank.de\notpauth://totp/Bank?secret=ABC',
      );
      expect(made.username, '4711');
      expect(made.password, 'x y');
      expect(made.addresses, ['androidapp://de.bank.app', 'bank.de']);
      expect(made.oneTimeCode, 'otpauth://totp/Bank?secret=ABC');
    });

    test('a second value, an empty one and other lines stay as written', () {
      final made = loginOfText(
        'X\n\npass: one\nnote: two\npass: two\nuser:\n'
        'user: a, pass: b\n\n',
      );
      expect(made.password, 'one');
      expect(made.username, isNull);
      expect(made.description, 'note: two\npass: two\nuser:\nuser: a, pass: b');
    });

    test('without a name line it is named by its first web address', () {
      final made = loginOfText(
        'androidapp://org.example\nhttps://user@WWW.example.org:8080/a?b\n'
        'user: x',
      );
      expect(made.name, 'example.org');
      expect(made.description, '');
      expect(loginOfText('user: x').name, '');
    });

    test('a formatted text is read as it shows', () {
      final made = loginOfText(
        '# Shop\n**pass:** ||a\\*b||\n- user: emil\n> https://shop.example',
        markdown: true,
      );
      expect(made.name, '# Shop');
      expect(made.password, 'a*b');
      expect(made.username, 'emil');
      expect(made.addresses, ['https://shop.example']);
    });
  });

  group('making a Login', () {
    test('takes its fields out of the text and keeps the rest', () {
      final id = notes
          .capture('Amazon\nuser: emil\npass: geheim\nhttps://amazon.de\nNote')
          .id;
      expect(logins.mayMake(id), isTrue);
      logins.make(id);
      expect(NoteKinds(store).of(id), NoteKind.login);
      expect(notes.byId(id)?.text, 'Amazon\nNote');
      expect(notes.byId(id)?.spawned, isTrue);
      final login = logins.byNote(id);
      expect(login?.username, 'emil');
      expect(login?.password, 'geheim');
      expect(login?.addresses, ['https://amazon.de']);
      // No list, Tally, Session or Login is made of it now.
      expect(logins.mayMake(id), isFalse);
      expect(Checklists(store).mayMake(id), isFalse);
      expect(ShoppingLists(store).mayMake(id), isFalse);
      expect(() => logins.make(id), throwsStateError);
    });

    test('Make a Login offers every line, as it shows, once (obf-1287)', () {
      expect(
        loginLines('Amazon\n\n user: emil \nAmazon\nhttps://amazon.de\n'),
        ['Amazon', 'user: emil', 'https://amazon.de'],
      );
      expect(loginLines('# Shop\n**pass:** ||a\\*b||', markdown: true), [
        'Shop',
        'pass: a*b',
      ]);
    });

    test('a line picked gives the value its label fills (obf-1287)', () {
      expect(loginLineValue('user: bob', LoginKeys.username), 'bob');
      expect(
        loginLineValue('user: emil, pass: geheim', LoginKeys.password),
        'geheim',
      );
      expect(loginLineValue('url: bank.de', LoginKeys.addresses), 'bank.de');
      expect(
        loginLineValue('app: de.bank', LoginKeys.addresses),
        'androidapp://de.bank',
      );
      // Another field's line, or one without a label, goes as it is.
      expect(loginLineValue('user: bob', LoginKeys.password), 'user: bob');
      expect(loginLineValue('s3cret', LoginKeys.password), 's3cret');
    });

    test('Make a Login as it starts is the Kind badge (obf-1287)', () {
      const text =
          'Amazon\nuser: emil\npass: geheim\nhttps://amazon.de\n'
          'url: amazon.com\nNote';
      final badge = notes.capture(text).id;
      final wizard = notes.capture(text).id;
      logins.make(badge);
      final made = loginOfText(text);
      logins.makeWith(
        wizard,
        username: made.username ?? '',
        password: made.password ?? '',
        address: made.addresses.first,
      );
      expect(notes.byId(wizard)?.text, notes.byId(badge)?.text);
      final a = logins.byNote(badge);
      final b = logins.byNote(wizard);
      expect(b?.username, a?.username);
      expect(b?.password, a?.password);
      expect(b?.addresses, ['https://amazon.de', 'amazon.com']);
      expect(b?.addresses, a?.addresses);
    });

    test('Make a Login takes the values picked and typed (obf-1287)', () {
      final id = notes
          .capture(
            'Bank\nemil@example.org\nuser: 4711\nhttps://bank.de\n'
            'bank.com',
          )
          .id;
      logins.makeWith(
        id,
        username: 'emil@example.org',
        password: 'typed one',
        address: 'bank.com',
      );
      final login = logins.byNote(id);
      expect(NoteKinds(store).of(id), NoteKind.login);
      expect(login?.username, 'emil@example.org');
      expect(login?.password, 'typed one');
      expect(login?.addresses, ['bank.com']);
      expect(notes.byId(id)?.text, 'Bank\nemil@example.org\nbank.com');
      final empty = notes.capture('Site\nuser: x').id;
      logins.makeWith(empty, username: '', password: '', address: '');
      expect(logins.byNote(empty)?.username, isNull);
      final list = notes.capture('Trip').id;
      Checklists(store).make(list);
      expect(
        () => logins.makeWith(list, username: '', password: '', address: ''),
        throwsStateError,
      );
    });

    test('Make a Login takes the password\'s line out of the text '
        '(obf-1287)', () {
      final id = notes
          .capture('Bank\nsecret 42\nNote', format: TextFormats.markdown)
          .id;
      logins.makeWith(id, username: '', password: 'secret 42', address: '');
      expect(logins.byNote(id)?.password, 'secret 42');
      expect(notes.byId(id)?.text, 'Bank\nNote');
      // A labelled line the badge left gives its value, and leaves too.
      final two = notes.capture('Mail\npass: one\npass: two\nhi').id;
      logins.makeWith(two, username: '', password: 'two', address: '');
      expect(notes.byId(two)?.text, 'Mail\nhi');
      // A typed one found in no line takes none; a username line stays.
      final typed = notes.capture('Shop\nada').id;
      logins.makeWith(typed, username: 'ada', password: 'x', address: '');
      expect(notes.byId(typed)?.text, 'Shop\nada');
    });

    test('back to a Plain Note its fields are lines again', () {
      final id = notes
          .capture('Bank\nuser: 4711\npass: x y\notp: otpauth://totp/B\nhi')
          .id;
      logins.make(id);
      logins.setAddresses(id, [' bank.de ', 'https://bank.de', 'bank.de']);
      logins.toPlain(id);
      expect(NoteKinds(store).of(id), NoteKind.plain);
      expect(
        notes.byId(id)?.text,
        'Bank\nuser: 4711\npass: x y\notp: otpauth://totp/B\n'
        'url: bank.de\nhttps://bank.de\nhi',
      );
      for (final field in LoginKeys.fromText) {
        expect(store.current(id, field), isNull, reason: field);
      }
      logins.make(id);
      final again = logins.byNote(id);
      expect(again?.username, '4711');
      expect(again?.password, 'x y');
      expect(again?.oneTimeCode, 'otpauth://totp/B');
      expect(again?.addresses, ['bank.de', 'https://bank.de']);
      expect(notes.byId(id)?.text, 'Bank\nhi');
    });

    test('in a formatted text the secrets go back covered', () {
      final id = notes.capture('Shop', format: TextFormats.markdown).id;
      logins.make(id);
      logins.setUsername(id, 'a*b');
      logins.setPassword(id, 'p|q*');
      logins.toPlain(id);
      final text = notes.byId(id)?.text ?? '';
      expect(text, 'Shop\nuser: a\\*b\npass: ||p\\|q\\*||');
      expect(Markdown.plain(text), 'Shop\nuser: a*b\npass: p|q*');
      logins.make(id);
      expect(logins.byNote(id)?.password, 'p|q*');
      expect(logins.byNote(id)?.username, 'a*b');
    });

    test('its passkeys stay on the Note and come back with it', () {
      final id = notes.capture('Site\npass: s').id;
      logins.make(id);
      store.append(id, LoginKeys.passkey('cred-1'), '{}');
      expect(logins.byNote(id)?.passkeys, ['cred-1']);
      logins.toPlain(id);
      expect(store.current(id, LoginKeys.passkey('cred-1')), '{}');
      logins.make(id);
      expect(logins.byNote(id)?.passkeys, ['cred-1']);
      expect(logins.byNote(id)?.password, 's');
    });

    test('without words it goes by its kind', () {
      final id = notes.capture('user: x\npass: y').id;
      logins.make(id);
      expect(notes.byId(id)?.text, '');
      expect(notes.byId(id)?.wordless, Wordless.login);
    });

    test('a code text, a list and a Tally are made no Login', () {
      final code = notes.capture('x = 1;', format: TextFormats.code).id;
      final list = notes.capture('Trip\nSocks').id;
      Checklists(store).make(list);
      final tally = notes.capture('Run').id;
      Tallies(store).addField(tally, name: 'Km', unit: 'km');
      for (final id in [code, list, tally]) {
        expect(logins.mayMake(id), isFalse, reason: id);
      }
    });

    test('its fields are set one line each, the same writes nothing', () {
      final id = notes.capture('Site').id;
      logins.make(id);
      expect(() => logins.setPassword(id, 'a\nb'), throwsArgumentError);
      logins.setUsername(id, '  emil ');
      expect(logins.byNote(id)?.username, 'emil');
      logins.setPassword(id, ' pw ');
      expect(logins.byNote(id)?.password, ' pw ');
      final before = store.history(id).length;
      logins.setUsername(id, 'emil');
      expect(store.history(id).length, before);
      logins.setPassword(id, '');
      expect(logins.byNote(id)?.password, isNull);
      final plain = notes.capture('Plain').id;
      expect(() => logins.setPassword(plain, 'x'), throwsStateError);
    });
  });

  group('its secrets stay out of', () {
    late String id;

    setUp(() {
      id = notes
          .capture(
            'Mail\nuser: emil\npass: Zebra-Kiwi-77\nhttps://mail.example',
          )
          .id;
      logins.make(id);
      logins.setOneTimeCode(id, 'otpauth://totp/Mail?secret=QUOKKA');
      store.append(id, LoginKeys.passkey('cred-1'), '{"key":"WOMBAT"}');
    });

    test('search, which finds its username and addresses', () {
      for (final search in [Search(store), Search.scanning(store)]) {
        expect(search.notes('Zebra-Kiwi'), isEmpty);
        expect(search.notes('QUOKKA'), isEmpty);
        expect(search.notes('WOMBAT'), isEmpty);
        expect([for (final n in search.notes('emil')) n.id], [id]);
        expect([for (final n in search.notes('mail.example')) n.id], [id]);
      }
    });

    test('what Ask reads, which names them only as there', () {
      final read = readNote(store, id);
      expect(read['kind'], 'login');
      expect(read['name'], 'Mail');
      expect(read['login'], {
        'addresses': ['https://mail.example'],
        'hasOneTimeCode': true,
        'hasPasskey': true,
        'hasPassword': true,
        'username': 'emil',
      });
      for (final call in [
        ('read_note', {'id': id}),
        (
          'find_notes',
          {
            'words': ['emil', 'Zebra', 'QUOKKA', 'WOMBAT'],
          },
        ),
        ('list_new', {'since': '2026-01-01'}),
      ]) {
        final out = store.askTool(call.$1, call.$2, utc).text;
        for (final secret in ['Zebra', 'QUOKKA', 'WOMBAT']) {
          expect(out, isNot(contains(secret)), reason: '${call.$1} $secret');
        }
      }
      final found = jsonDecode(
        store.askTool('find_notes', {
          'words': ['Zebra-Kiwi-77'],
        }, utc).text,
      ) as Map<String, Object?>;
      expect(found['found'], 0);
      expect(readNote(store, notes.capture('Plain').id)['login'], isNull);
    });

    test('the History, which marks them as secrets', () {
      logins.setPassword(id, 'Yak-12');
      final changes = NoteHistory(store).of(id);
      final passwords = [
        for (final c in changes)
          if (c.kind == NoteChangeKind.loginPassword) c,
      ];
      expect(
        [for (final c in passwords) (c.before, c.after)],
        [('Zebra-Kiwi-77', 'Yak-12'), (null, 'Zebra-Kiwi-77')],
      );
      expect(passwords.every((c) => c.secret), isTrue);
      final kinds = {for (final c in changes) c.kind};
      expect(
        kinds,
        containsAll([NoteChangeKind.kind, NoteChangeKind.loginOneTimeCode]),
      );
      expect(changes.where((c) => c.secret).map((c) => c.kind).toSet(), {
        NoteChangeKind.loginPassword,
        NoteChangeKind.loginOneTimeCode,
      });
      final username = changes.firstWhere(
        (c) => c.kind == NoteChangeKind.loginUsername,
      );
      expect((username.after, username.secret), ('emil', false));
    });
  });

  group('the Area for passwords', () {
    test('is offered for the first Login only', () {
      final first = notes.capture('A\npass: 1').id;
      logins.make(first);
      expect(logins.offersPasswordsArea(first), isTrue);
      final second = notes.capture('B\npass: 2').id;
      logins.make(second);
      expect(logins.offersPasswordsArea(second), isFalse);
      notes.trash(first);
      expect(logins.offersPasswordsArea(second), isTrue);
      store.setHiddenFromAi(second, true);
      expect(logins.offersPasswordsArea(second), isFalse);
      expect(logins.offersPasswordsArea(notes.capture('C').id), isFalse);
    });

    test('is hidden from AI, holds the Login and is locked with a PIN', () {
      final id = notes.capture('A\npass: 1').id;
      logins.make(id);
      final (:area, :locked) = logins.makePasswordsArea('Passwords');
      expect(locked, isFalse);
      expect(area.icon, 'key');
      expect(store.isMarkedHiddenFromAi(area.id), isTrue);
      expect(store.isAreaLocked(area.id), isFalse);
      store.setPin('2468', iterations: 10);
      final made = logins.makePasswordsArea('Passwords', noteId: id);
      expect(made.locked, isTrue);
      expect(store.isAreaLocked(made.area.id), isTrue);
      expect(notes.byId(id)?.place, made.area.id);
      expect(store.isHiddenFromAi(id), isTrue);
      expect(logins.offersPasswordsArea(id), isFalse);
    });
  });

  group('a password made', () {
    const letters = PasswordRules.letterChars;
    const digits = PasswordRules.digitChars;
    const signs = PasswordRules.signChars;

    test('is 20 characters of letters, digits and signs, each there', () {
      final random = Random(7);
      for (var i = 0; i < 200; i++) {
        final password = generatePassword(const PasswordRules(), random);
        expect(password.length, 20);
        for (final kind in [letters, digits, signs]) {
          expect(password.split('').any(kind.contains), isTrue);
        }
      }
      expect(generatePassword().length, PasswordRules.defaultLength);
      expect(generatePassword(), isNot(generatePassword()));
    });

    test('holds only the kinds switched on', () {
      final random = Random(11);
      for (final (rules, allowed) in [
        (const PasswordRules(signs: false), letters + digits),
        (const PasswordRules(letters: false, signs: false), digits),
        (const PasswordRules(length: 4, digits: false), letters + signs),
        (const PasswordRules(length: 128, letters: false), digits + signs),
      ]) {
        final password = generatePassword(rules, random);
        expect(password.length, rules.length);
        expect(password.split('').every(allowed.contains), isTrue);
        for (final kind in rules.kinds) {
          expect(password.split('').any(kind.contains), isTrue);
        }
      }
    });

    test('is refused with no kind or a length out of range', () {
      const none = PasswordRules(letters: false, digits: false, signs: false);
      expect(() => generatePassword(none), throwsArgumentError);
      expect(
        () => generatePassword(const PasswordRules(length: 3)),
        throwsRangeError,
      );
      expect(
        () => generatePassword(const PasswordRules(length: 129)),
        throwsRangeError,
      );
    });
  });
}
