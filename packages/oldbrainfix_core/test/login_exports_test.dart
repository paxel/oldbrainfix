import 'dart:convert';
import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;
import 'shared_areas_test.dart' show ticking;

DateTime _wall(DateTime utc) => utc;

/// The payload of the Pack file [bytes], as a text.
String _payloadOf(Uint8List bytes) =>
    (jsonDecode(utf8.decode(bytes)) as Map<String, Object?>)['pack']! as String;

/// The Pack file of [payload], unsigned.
Uint8List _packOf(String payload) =>
    utf8.encode(jsonEncode({'pack': payload, 'type': 'oldbrainfix-pack'}));

/// What a Login's export carries with and without its secrets (obf-1200,
/// ADR 0064): its username and addresses always, its password and
/// one-time code only when the person said so, in every export.
void main() {
  late DateTime Function() clock;
  late Store ann;
  late Store ben;
  late String login;
  late String plain;

  setUp(() {
    clock = ticking();
    ann = device(clock, 'Ann')..renameOwnProfile('Ann');
    ben = device(clock, 'Ben')..renameOwnProfile('Ben');
    final notes = Notes(ann);
    login = notes
        .capture(
          'Bank\nuser: emil\npass: geheim\nhttps://bank.example\n'
          'otpauth://totp/Bank?secret=JBSWY3DP\nGiro',
        )
        .id;
    Logins(ann).make(login);
    plain = notes.capture('Milk').id;
  });

  const without = 'Bank\nuser: emil\nhttps://bank.example\nGiro';
  const whole =
      'Bank\nuser: emil\npass: geheim\n'
      'otp: otpauth://totp/Bank?secret=JBSWY3DP\nhttps://bank.example\nGiro';

  group('the export text', () {
    test('keeps the username and addresses, the secrets only when asked', () {
      final logins = Logins(ann);
      expect(logins.exportText(login, secrets: false), without);
      expect(logins.exportText(login, secrets: true), whole);
      expect(logins.exportText(plain, secrets: true), isNull);
    });

    test('covers the secrets in a formatted text', () {
      final text = loginExportText(
        'Site',
        const Login(noteId: 'note:x', username: 'emil', password: 'pw'),
        format: TextFormats.markdown,
        secrets: true,
      );
      expect(text, 'Site\nuser: emil\npass: ||pw||');
    });

    test('counts each Login once, and nothing else', () {
      final logins = Logins(ann);
      expect(logins.holdsLogins([login, plain, login]), 1);
      expect(logins.holdsLogins([plain]), 0);
      expect(logins.holdsLogins(const []), 0);
    });

    test('is what Copy text and Share hand along', () {
      final note = Notes(ann).byId(login)!;
      String shared(bool secrets) => NoteShare.of(
        note,
        const [],
        date: (_) => '',
        text: Logins(ann).exportText(login, secrets: secrets),
      ).text;
      expect(shared(false), without);
      expect(shared(true), whole);
      expect(NoteShare.of(note, const [], date: (_) => '').text, 'Bank\nGiro');
    });
  });

  group('a Pack', () {
    Uint8List write(bool secrets) {
      final pack = ann.packOf(login, secrets: secrets);
      return ann.writePack(pack, pack.exportTicks());
    }

    test('carries the secrets only when asked', () {
      expect(ann.packOf(login).logins, 1);
      expect(ann.packOf(plain).logins, 0);
      final left = _payloadOf(write(false));
      expect(
        left,
        contains(
          '"login":{"addresses":["https://bank.example"],'
          '"username":"emil"}',
        ),
      );
      expect(left, isNot(contains('geheim')));
      expect(left, isNot(contains('JBSWY3DP')));
      expect(
        _payloadOf(write(true)),
        contains(
          '"login":{"addresses":["https://bank.example"],'
          '"otp":"otpauth://totp/Bank?secret=JBSWY3DP",'
          '"password":"geheim","username":"emil"}',
        ),
      );
    });

    test('lands as a Login with what it holds', () {
      for (final secrets in [false, true]) {
        final opened = ben.openPack(write(secrets));
        expect(opened.pack.notes.single.kind, NoteKind.login);
        ben.addPack(
          opened,
          opened.pack.allKeys(),
          claim: true,
          wallClock: _wall,
          suffix: 'Pack',
          noArea: 'From a Pack',
        );
      }
      final added = [
        for (final n in Notes(ben).all()) ?Logins(ben).byNote(n.id),
      ];
      expect(added, hasLength(2));
      for (final got in added) {
        expect(Notes(ben).byId(got.noteId)?.text, 'Bank\nGiro');
        expect(got.username, 'emil');
        expect(got.addresses, ['https://bank.example']);
      }
      expect({for (final got in added) got.password}, {null, 'geheim'});
      expect(
        {for (final got in added) got.oneTimeCode},
        {null, 'otpauth://totp/Bank?secret=JBSWY3DP'},
      );
    });

    test('of a Backup holds the secrets, for feedback never', () {
      LoginFields? of(Pack pack) =>
          pack.notes.where((n) => n.login != null).firstOrNull?.login;
      expect(of(ann.packOfEverything().pack)?.password, 'geheim');
      expect(of(ann.packOfAll())?.password, isNull);
      expect(of(ann.packOfAll())?.username, 'emil');
    });

    test('whose Login holds a line break, or is a list too, is none', () {
      final payload = _payloadOf(write(true));
      for (final changed in [
        payload.replaceFirst('"emil"', r'"em\nil"'),
        payload.replaceFirst('"geheim"', r'"geh\reim"'),
        payload.replaceFirst('"geheim"', '""'),
        payload.replaceFirst('"geheim"', '42'),
        payload.replaceFirst('["https://bank.example"]', '"bank.example"'),
        payload.replaceFirst(
          '"login":',
          '"lines":[],"list":"checklist","login":',
        ),
      ]) {
        expect(changed, isNot(payload));
        expect(() => ben.openPack(_packOf(changed)), throwsA(isA<NotAPack>()));
      }
      expect(ben.openPack(_packOf(payload)).pack.notes, hasLength(1));
    });
  });

  group('a Sent Item', () {
    test('carries the secrets only when asked', () {
      final left = sentItemOf(ann, login);
      expect(left.login?.username, 'emil');
      expect(left.login?.password, isNull);
      expect(left.encode(), isNot(contains('geheim')));
      final whole = sentItemOf(ann, login, secrets: true);
      expect(whole.login?.password, 'geheim');
      expect(SentItem.parse(whole.encode())?.login?.oneTimeCode, isNotNull);
      expect(sentItemOf(ann, plain).login, isNull);
    });

    test('lands as a Login with what it holds, an update leaving it', () {
      final first = openSentItem(ben, sendNote(ann, login));
      final id = acceptSentItem(ben, first.item) ?? '';
      final got = Logins(ben).byNote(id);
      expect(Notes(ben).byId(id)?.text, 'Bank\nGiro');
      expect(got?.username, 'emil');
      expect(got?.addresses, ['https://bank.example']);
      expect(got?.password, isNull);
      expect(got?.oneTimeCode, isNull);

      // The next file is an update: the fields stay as they are here.
      Logins(ben).setUsername(id, 'kept');
      final update = openSentItem(ben, sendNote(ann, login, secrets: true));
      expect(acceptSentItem(ben, update.item), id);
      expect(Logins(ben).byNote(id)?.username, 'kept');
      expect(Logins(ben).byNote(id)?.password, isNull);

      final cy = device(clock, 'Cy');
      final whole = openSentItem(cy, sendNote(ann, login, secrets: true));
      final held = acceptSentItem(cy, whole.item) ?? '';
      expect(Logins(cy).byNote(held)?.password, 'geheim');
      expect(
        Logins(cy).byNote(held)?.oneTimeCode,
        'otpauth://totp/Bank?secret=JBSWY3DP',
      );
    });

    test('whose Login holds a line break, or is a list too, is none', () {
      final text = sentItemOf(ann, login, secrets: true).encode();
      expect(SentItem.parse(text), isNotNull);
      for (final changed in [
        text.replaceFirst('"emil"', r'"em\nil"'),
        text.replaceFirst('"geheim"', '""'),
        text.replaceFirst('"login":', '"lines":[],"login":'),
      ]) {
        expect(changed, isNot(text));
        expect(SentItem.parse(changed), isNull);
      }
    });
  });

  group('an AXT record', () {
    test('holds the export text, its title and Tags the Note\'s own', () {
      final files = AxtFiles(ann);
      final (type, left) = files.axtRecordOf(login)!;
      expect(type, AxtTypes.note);
      expect(left['title'], 'Bank');
      expect(left['text'], without);
      final (_, whole) = files.axtRecordOf(login, secrets: true)!;
      expect(whole['text'], contains('pass: geheim'));
      expect(whole['title'], 'Bank');
    });
  });
}
