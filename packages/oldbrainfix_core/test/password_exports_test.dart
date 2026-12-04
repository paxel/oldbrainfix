import 'dart:convert';
import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// The header rows of the exports (obf-1199), as each manager writes it.
const _headers = {
  PasswordExport.chrome: 'name,url,username,password,note',
  PasswordExport.firefox:
      '"url","username","password","httpRealm","formActionOrigin","guid",'
      '"timeCreated","timeLastUsed","timePasswordChanged"',
  PasswordExport.apple: 'Title,URL,Username,Password,Notes,OTPAuth',
  PasswordExport.bitwarden:
      'folder,favorite,type,name,notes,fields,reprompt,login_uri,'
      'login_username,login_password,login_totp',
  PasswordExport.keepassxc:
      '"Group","Title","Username","Password","URL","Notes","TOTP","Icon",'
      '"Last Modified","Created"',
  PasswordExport.keepass:
      '"Account","Login Name","Password","Web Site","Comments"',
};

void main() {
  group('the rows of a CSV file', () {
    test('are apart by commas and line breaks', () {
      expect(PasswordExports.records('a,b\nc,d\n'), [
        ['a', 'b'],
        ['c', 'd'],
      ]);
      expect(PasswordExports.records('a,b\nc,d'), [
        ['a', 'b'],
        ['c', 'd'],
      ]);
      expect(PasswordExports.records(''), isEmpty);
      expect(PasswordExports.records('a,\n,\n'), [
        ['a', ''],
        ['', ''],
      ]);
    });

    test('keep commas, line breaks and doubled quotes inside quotes', () {
      expect(PasswordExports.records('"a,b","say ""hi""","x\ny"\nz'), [
        ['a,b', 'say "hi"', 'x\ny'],
        ['z'],
      ]);
      expect(PasswordExports.records('"",""""'), [
        ['', '"'],
      ]);
    });

    test('keep a quote not at a field start, and what follows a closing '
        'one, as written', () {
      expect(PasswordExports.records('pa"ss,"q"x,"open'), [
        ['pa"ss', 'qx', 'open'],
      ]);
      expect(PasswordExports.records('"never closed,\nstill'), [
        ['never closed,\nstill'],
      ]);
    });
  });

  group('the export', () {
    test('is known by its header row, and no other claims it', () {
      for (final MapEntry(key: export, value: header) in _headers.entries) {
        final row = PasswordExports.records(header).single;
        expect(PasswordExports.exportOf(row), export, reason: header);
      }
      // Firefox's three columns alone, and Apple's without OTPAuth, are
      // no export known here.
      expect(PasswordExports.exportOf(['url', 'username', 'password']), isNull);
      expect(
        PasswordExports.exportOf(['Title', 'URL', 'Username', 'Password']),
        isNull,
      );
      // In any case and with blanks around.
      expect(
        PasswordExports.exportOf([' NAME ', 'Url', 'userName', 'PASSWORD']),
        PasswordExport.chrome,
      );
      expect(PasswordExports.read('a,b,c\n1,2,3\n'), isNull);
      expect(PasswordExports.read('\n\n'), isNull);
    });

    test('of Chrome makes Logins, an app by its package', () {
      final read = PasswordExports.read(
        '\n${_headers[PasswordExport.chrome]}\n'
        'Example,https://www.example.com/login,emil,geheim,"Line one\n'
        'Line two"\n'
        ',android://AbC-_x==@com.example.app/,,pin1234,\n'
        'Mail,https://mail.example.org,emil@example.org,,\n'
        'No secret,,someone,,\n'
        ',,,,\n',
      )!;
      expect(read.export, PasswordExport.chrome);
      expect(read.noSecret, 1);
      expect(read.notLogin, 0);
      expect(read.logins.map((l) => l.name), ['Example', '', 'Mail']);
      expect(read.logins.first.description, 'Line one\nLine two');
      expect(read.logins.first.login.username, 'emil');
      expect(read.logins.first.login.password, 'geheim');
      expect(read.logins.first.login.addresses, [
        'https://www.example.com/login',
      ]);
      expect(read.logins[1].login.addresses, ['androidapp://com.example.app']);
      expect(read.logins[1].login.username, isNull);
      // An address alone is taken, without a password.
      expect(read.logins[2].login.password, isNull);
    });

    test('of Firefox is named by the host of its address', () {
      final read = PasswordExports.read(
        '${_headers[PasswordExport.firefox]}\n'
        '"https://www.example.com","emil","pw","","https://www.example.com",'
        '"{guid}","1700000000000","1700000000000","1700000000000"\n',
      )!;
      expect(read.export, PasswordExport.firefox);
      expect(read.logins.single.name, 'example.com');
      expect(read.logins.single.description, '');
    });

    test('of Bitwarden skips its notes and takes several addresses, its '
        'fields and folder into the description', () {
      final read = PasswordExports.read(
        '${_headers[PasswordExport.bitwarden]}\n'
        'Mail,1,login,Webmail,"Note","PIN: 1234\nCode: 9",0,'
        '"https://a.example,androidapp://com.example.mail, https://a.example",'
        ' emil ,"p,w","otpauth://totp/A?secret=JBSWY3DPEHPK3PXP"\n'
        ',,note,Shopping list,milk,,0,,,,\n'
        ',,LOGIN,Bank,,,0,https://bank.example,,"two\nlines",\n',
      )!;
      expect(read.export, PasswordExport.bitwarden);
      expect(read.notLogin, 2);
      final login = read.logins.single;
      expect(login.name, 'Webmail');
      expect(login.description, 'Note\nPIN: 1234\nCode: 9\nMail');
      expect(login.login.username, 'emil');
      expect(login.login.password, 'p,w');
      expect(login.login.addresses, [
        'https://a.example',
        'androidapp://com.example.mail',
      ]);
      expect(
        login.login.oneTimeCode,
        'otpauth://totp/A?secret=JBSWY3DPEHPK3PXP',
      );
    });

    test('of KeePassXC keeps the group as the last line', () {
      final read = PasswordExports.read(
        '${_headers[PasswordExport.keepassxc]}\n'
        '"Root/Mail","Webmail","emil","pw","https://mail.example","",'
        '"otpauth://totp/Webmail:emil?secret=JBSWY3DPEHPK3PXP&period=30'
        '&digits=6&issuer=Webmail","0","2024-01-01T00:00:00Z",'
        '"2024-01-01T00:00:00Z"\n',
      )!;
      expect(read.export, PasswordExport.keepassxc);
      expect(read.logins.single.description, 'Root/Mail');
      expect(read.logins.single.login.oneTimeCode, startsWith('otpauth://'));
    });

    test('of Apple Passwords and KeePass 2 are read by their columns', () {
      final apple = PasswordExports.read(
        '${_headers[PasswordExport.apple]}\n'
        'example.com (emil),https://example.com/,emil,pw,Note,\n',
      )!;
      expect(apple.export, PasswordExport.apple);
      expect(apple.logins.single.name, 'example.com (emil)');
      expect(apple.logins.single.login.oneTimeCode, isNull);
      final keepass = PasswordExports.read(
        '${_headers[PasswordExport.keepass]}\n'
        '"Bank","emil","pw","https://bank.example","Comment"\n',
      )!;
      expect(keepass.export, PasswordExport.keepass);
      expect(keepass.logins.single.login.username, 'emil');
      expect(keepass.logins.single.description, 'Comment');
    });
  });

  group('an Import of passwords', () {
    late Store store;
    final now = DateTime.utc(2026, 12, 3, 12);

    setUp(() => store = Store.inMemory(clock: () => now));
    tearDown(() => store.close());

    ImportFile csv(String name, String text) =>
        ImportFile(name, null, Uint8List.fromList(utf8.encode(text)));

    test('makes a Login of each row in a new Area, its secrets never in '
        'its text', () {
      Places(store).addArea('From Chrome Passwords');
      final summary = Imports(store).passwords(
        'From Chrome Passwords',
        ImportFile(
          'Downloads/Chrome Passwords.csv',
          null,
          Uint8List.fromList([
            0xef, 0xbb, 0xbf, //
            ...utf8.encode(
              '${_headers[PasswordExport.chrome]}\r\n'
              'Example,https://example.com,emil,s3cret!,Note\r\n'
              'Second,https://second.example,ann,other,\r\n'
              'Nothing,,ann,,\r\n',
            ),
          ]),
        ),
      );
      expect(summary.passwordExport, PasswordExport.chrome);
      expect(summary.notes, 2);
      expect(summary.noSecret, 1);
      expect(summary.skipped, 1);
      final area = Places(store).areaById(summary.areaId!)!;
      expect(area.name, 'From Chrome Passwords (2)');
      final made = Notes(store).inside(area.id);
      expect(
        made.map((n) => n.text),
        unorderedEquals(['Example\nNote', 'Second']),
      );
      expect(made.map((n) => n.captured), [now, now]);
      final logins = Logins(store);
      final example = made.firstWhere((n) => n.text.startsWith('Example'));
      final first = logins.byNote(example.id)!;
      expect(first.username, 'emil');
      expect(first.password, 's3cret!');
      expect(first.addresses, ['https://example.com']);
      for (final e in store.allEntries()) {
        if (e.field == LoginKeys.password) continue;
        expect(e.value ?? '', isNot(contains('s3cret!')), reason: e.field);
      }
      expect(Notes(store).unsorted(), isEmpty);
      expect(logins.offersPasswordsAreaFor(area.id), isTrue);
    });

    test('says what it is not: no export, no text, too large', () {
      final imports = Imports(store);
      final other = imports.passwords('From list', csv('list.csv', 'a,b\n'));
      expect(other.areaId, isNull);
      expect(other.notPasswords, 1);
      expect(other.passwordExport, isNull);
      final zero = imports.passwords(
        'From x',
        ImportFile('x.csv', null, Uint8List.fromList([0x61, 0, 0x62])),
      );
      expect(zero.notText, 1);
      final large = imports.passwords(
        'From big',
        ImportFile('big.csv', null, Uint8List(Imports.maxPasswordBytes + 1)),
      );
      expect(large.tooLarge, 1);
      final empty = imports.passwords(
        'From empty',
        csv('empty.csv', '${_headers[PasswordExport.chrome]}\n,,,,\n'),
      );
      expect(empty.areaId, isNull);
      expect(empty.passwordExport, PasswordExport.chrome);
      expect(Places(store).areas(), isEmpty);
    });

    test('is offered as an Area for passwords: key, hidden from AI, locked '
        'with a PIN', () {
      final summary = Imports(store).passwords(
        'From logins',
        csv(
          'logins.csv',
          '${_headers[PasswordExport.chrome]}\n'
              'A,https://a.example,u,p,\n',
        ),
      );
      final areaId = summary.areaId!;
      final logins = Logins(store);
      expect(logins.offersPasswordsAreaFor(areaId), isTrue);
      expect(logins.offersPasswordsAreaFor('area:gone'), isFalse);
      store.setPin('2468', iterations: 10);
      final made = logins.makePasswordsAreaOf(areaId);
      expect(made.locked, isTrue);
      expect(made.area.icon, 'key');
      expect(store.isMarkedHiddenFromAi(areaId), isTrue);
      expect(store.isAreaLocked(areaId), isTrue);
      expect(logins.offersPasswordsAreaFor(areaId), isFalse);
    });
  });
}
