import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:enough_mail/enough_mail.dart' as em;
import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;
import 'shared_areas_test.dart' show ticking;

/// A Mail of [lines], each ending CRLF.
Uint8List eml(List<String> lines) =>
    Uint8List.fromList(utf8.encode('${lines.join('\r\n')}\r\n'));

Uint8List plain(String id, String subject) => eml([
  'From: Ben Example <ben@example.org>',
  'To: ann@example.org',
  'Subject: $subject',
  'Date: Mon, 15 Dec 2025 09:30:00 +0100',
  'Message-ID: <$id>',
  'Content-Type: text/plain; charset=utf-8',
  '',
  'Hello Ann,',
  '',
  'see you at nine.',
]);

MailNote read(Uint8List raw) =>
    MailNote.read(raw) ?? (throw StateError('no Mail'));

MailFolder folder(String name, [String? delimiter]) =>
    MailFolder(name, delimiter);

/// A mailbox in memory: what it was asked, in order, and how many Notes
/// the store held at each move.
class FakeServer implements MailServer {
  FakeServer(this.store, this.mails);

  final Store store;
  final Map<int, Uint8List> mails;
  final List<MailFolder> listed = [folder('INBOX', '/')];
  final Map<int, int> sizes = {};
  int? failFetch;
  final List<String> calls = [];
  final List<int> notesAtMove = [];
  final List<int> moved = [];

  @override
  Future<void> open(MailboxSetup setup) async =>
      calls.add('open ${setup.host}');

  @override
  Future<List<MailFolder>> folders() async {
    calls.add('folders');
    return [...listed];
  }

  @override
  Future<void> createFolder(String name) async {
    calls.add('create $name');
    listed.add(folder(name, '/'));
  }

  @override
  Future<List<MailOnServer>> inbox() async {
    calls.add('inbox');
    return [
      for (final e in mails.entries.toList().reversed)
        MailOnServer(e.key, sizes[e.key] ?? e.value.length),
    ];
  }

  @override
  Future<Uint8List> fetch(int uid) async {
    calls.add('fetch $uid');
    if (failFetch == uid) {
      throw const MailServerError(MailProblem.server, 'refused');
    }
    return mails[uid] ??
        (throw const MailServerError(MailProblem.server, 'none'));
  }

  @override
  Future<void> moveTo(int uid, String folder) async {
    calls.add('move $uid $folder');
    notesAtMove.add(store.entitiesOfType(NoteKeys.typeNote).length);
    moved.add(uid);
    mails.remove(uid);
  }

  @override
  Future<void> delete(int uid) async {
    calls.add('delete $uid');
    notesAtMove.add(store.entitiesOfType(NoteKeys.typeNote).length);
    moved.add(uid);
    mails.remove(uid);
  }

  @override
  Future<void> close() async => calls.add('close');
}

/// A Mail of [id] holding the PDF "Scan.pdf".
Uint8List scan(String id) => eml([
  'From: Ben Example <ben@example.org>',
  'Subject: Scan',
  'Date: Mon, 15 Dec 2025 09:30:00 +0100',
  'Message-ID: <$id>',
  'Content-Type: multipart/mixed; boundary="b"',
  '',
  '--b',
  'Content-Type: text/plain',
  '',
  'See the scan.',
  '--b',
  'Content-Type: application/pdf',
  'Content-Disposition: attachment; filename="Scan.pdf"',
  'Content-Transfer-Encoding: base64',
  '',
  'JVBERi0xLjQK',
  '--b--',
]);

/// A calendar file of one event, each line ending CRLF.
const invitation = [
  'BEGIN:VCALENDAR',
  'METHOD:REQUEST',
  'BEGIN:VEVENT',
  'UID:dinner@example.org',
  'DTSTART:20260601T190000',
  'SUMMARY:Dinner',
  'END:VEVENT',
  'END:VCALENDAR',
];

/// A contact file of one card, each line ending CRLF.
const contact = ['BEGIN:VCARD', 'VERSION:3.0', 'FN:Ben Example', 'END:VCARD'];

void main() {
  late DateTime Function() clock;
  late Store ann;

  /// Ben, another person, writes [field] = [value] on [entity] into Ann's
  /// store, as a sync of a Shared Area may bring it.
  void benWrites(String entity, String field, String value) {
    final ben = device(clock, 'Ben');
    ben.append(entity, field, value);
    ann.applyEntries(ben.entriesSince(const {}), keys: [ben.ownKeyRecord]);
  }

  setUp(() {
    clock = ticking();
    ann = device(clock, 'Ann');
  });

  void setUpMailbox() =>
      Mail(ann)
          .setUp(host: 'imap.example.org', username: 'ann', password: 'secret');

  group('reading', () {
    test('a plain Mail reads into its subject, sender, date and text', () {
      final mail = read(plain('one@example.org', 'Dinner'));
      expect(mail.key, 'one@example.org');
      expect(mail.subject, 'Dinner');
      expect(mail.from, 'Ben Example <ben@example.org>');
      expect(mail.date, DateTime.utc(2025, 12, 15, 8, 30));
      expect(mail.format, TextFormats.plain);
      expect(
        mail.text,
        'Dinner\nFrom: Ben Example <ben@example.org>\n\n'
        'Hello Ann,\n\nsee you at nine.',
      );
    });

    test('line feeds alone read as the same Mail', () {
      final crlf = plain('one@example.org', 'Dinner');
      final lf = Uint8List.fromList([
        for (final b in crlf)
          if (b != 0x0d) b,
      ]);
      expect(read(lf).text, read(crlf).text);
      expect(read(lf).key, read(crlf).key);
      expect(mailLines(lf), crlf);
    });

    test('a Mail without Message-ID is known by the hash of its bytes', () {
      final raw = eml(['Subject: Note', '', 'Body']);
      final mail = read(raw);
      expect(mail.key, sha256.convert(raw).toString());
      expect(mail.date, isNull);
      expect(mail.from, '');
      expect(mail.text, 'Note\n\nBody');
    });

    test('a Mail without subject is titled Mail, a subject is one line', () {
      expect(read(eml(['Message-ID: <x@y>', '', 'Body'])).text, 'Mail\n\nBody');
      expect(
        read(eml(['Subject: Two', ' lines\there', '', 'Body'])).subject,
        'Two lines here',
      );
    });

    test('HTML is read into formatted text, pictures and files kept', () {
      final mail = read(
        eml([
          'From: ben@example.org',
          'Subject: Plan',
          'Message-ID: <two@example.org>',
          'Content-Type: multipart/mixed; boundary="outer"',
          '',
          '--outer',
          'Content-Type: multipart/alternative; boundary="inner"',
          '',
          '--inner',
          'Content-Type: text/plain',
          '',
          'Hello Ann',
          '--inner',
          'Content-Type: text/html',
          '',
          '<p>Hello <b>Ann</b></p>',
          '--inner--',
          '--outer',
          'Content-Type: image/png',
          'Content-Transfer-Encoding: base64',
          'Content-Disposition: inline',
          '',
          'iVBORw0KGgo=',
          '--outer',
          'Content-Type: application/pdf; name="Letter.pdf"',
          'Content-Disposition: attachment; filename="Letter.pdf"',
          'Content-Transfer-Encoding: base64',
          '',
          'JVBERi0xLjQK',
          '--outer--',
        ]),
      );
      expect(mail.format, TextFormats.markdown);
      expect(mail.body, 'Hello **Ann**');
      expect(mail.text, startsWith('# Plan\nFrom: ben'));
      expect(mail.text, endsWith('\n\nHello **Ann**'));
      expect(mail.photos, [
        [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a],
      ]);
      expect(mail.files, hasLength(1));
      expect(mail.files.single.name, 'Letter.pdf');
      expect(mail.files.single.mediaType, 'application/pdf');
      expect(mail.files.single.bytes, utf8.encode('%PDF-1.4\n'));
    });

    test('a line break in a sender or subject stays on one line', () {
      final mail = read(
        eml([
          'From: =?utf-8?Q?Ben=0AFrom:_Eve?= <ben@example.org>',
          'Subject: =?utf-8?Q?Hi=0A=0AForged?=',
          '',
          'Body',
        ]),
      );
      expect(mail.subject, isNot(contains('\n')));
      expect(mail.from, isNot(contains('\n')));
      expect(mail.text.split('\n'), hasLength(4));
    });

    test('a long body is cut at a line, the whole Mail kept as a file', () {
      final raw = eml([
        'Subject: Long',
        '',
        for (var i = 0; i < 600; i++) 'x' * 99,
      ]);
      final mail = read(raw);
      expect(mail.cut, isTrue);
      expect(mail.body.runes.length, 500 * 100 - 1);
      expect(mail.files.last.name, 'mail.eml');
      expect(mail.files.last.bytes, raw);
    });

    test('nothing reads as no Mail', () {
      expect(MailNote.read(Uint8List(0)), isNull);
    });
  });

  group('the setup', () {
    test('keeps its Area and its password for its server alone', () {
      final mail = Mail(ann);
      expect(mail.setup, isNull);
      final first = mail.setUp(
        host: ' imap.example.org ',
        username: ' ann ',
        password: 'secret',
      );
      expect(first.host, 'imap.example.org');
      expect(first.username, 'ann');
      expect(first.hasPassword, isTrue);
      expect(first.area, startsWith('area:'));
      final written = ann.allEntries().length;
      mail.setUp(host: 'imap.example.org', username: 'ann');
      expect(ann.allEntries(), hasLength(written), reason: 'the same again');
      final port = mail.setUp(
        host: 'imap.example.org',
        port: 143,
        username: 'ann',
      );
      expect(port.area, first.area);
      expect(port.hasPassword, isTrue, reason: 'same host and username');
      final moved = mail.setUp(host: 'evil.example', username: 'ann');
      expect(moved.hasPassword, isFalse, reason: 'never to another server');
      expect('$moved $first', isNot(contains('secret')));
      mail.clear();
      expect(mail.setup, isNull);
    });

    test('one that does not hold is refused', () {
      final mail = Mail(ann);
      for (final (host, port, user, password) in [
        ('', 993, 'ann', null),
        ('a b', 993, 'ann', null),
        ('imap.example.org', 0, 'ann', null),
        ('imap.example.org', 70000, 'ann', null),
        ('imap.example.org', 993, ' ', null),
        ('imap.example.org', 993, 'ann', 'a\nb'),
      ]) {
        expect(
          () => mail.setUp(
            host: host,
            port: port,
            username: user,
            password: password,
          ),
          throwsArgumentError,
        );
      }
      expect(
        ann.allEntries().where((e) => e.field == MailKeys.mailbox),
        isEmpty,
      );
    });

    test('POP3 and an IMAP that deletes are kept, and kept on '
        'when a setup names neither (obf-1372)', () {
      final mail = Mail(ann);
      final first = mail.setUp(host: 'imap.example.org', username: 'ann');
      expect(
        (first.protocol, first.afterFetch, first.moves),
        (MailProtocol.imap, MailAfterFetch.move, true),
      );
      expect(
        ann.currentByOwn(PersonSettingKeys.entity, MailKeys.mailbox),
        isNot(anyOf(contains('protocol'), contains('after'))),
        reason: 'a setup of before reads the same',
      );
      final deleting = mail.setUp(
        host: 'imap.example.org',
        username: 'ann',
        afterFetch: MailAfterFetch.delete,
      );
      expect(deleting.moves, isFalse);
      expect(mail.setup?.afterFetch, MailAfterFetch.delete);
      mail.setUp(host: 'imap.example.org', username: 'ann', port: 143);
      expect(mail.setup?.afterFetch, MailAfterFetch.delete, reason: 'kept');
      final pop = mail.setUp(
        host: 'pop.example.org',
        port: MailProtocol.pop3.port,
        username: 'ann',
        protocol: MailProtocol.pop3,
      );
      expect((pop.port, pop.moves), (995, false));
      expect(mail.setup?.protocol, MailProtocol.pop3);
      expect(
        ann.currentByOwn(PersonSettingKeys.entity, MailKeys.mailbox),
        allOf(contains('"protocol":"pop3"'), isNot(contains('after'))),
      );
    });

    test('a protocol or an after neither core writes does not read', () {
      for (final odd in ['{"protocol":"smtp"}', '{"after":"keep"}']) {
        final json = jsonDecode(
          Mail.mailboxValue(
            host: 'imap.example.org',
            port: 993,
            username: 'ann',
            area: 'area:1',
          ),
        ) as Map<String, Object?>;
        json.addAll(jsonDecode(odd) as Map<String, Object?>);
        ann.append(
          PersonSettingKeys.entity,
          MailKeys.mailbox,
          jsonEncode(json),
        );
        expect(Mail(ann).setup, isNull, reason: odd);
      }
    });

    test('one another person\'s Device wrote counts for nothing', () {
      benWrites(
        PersonSettingKeys.entity,
        MailKeys.mailbox,
        Mail.mailboxValue(
          host: 'evil.example',
          port: 993,
          username: 'eve',
          area: 'area:shared',
        ),
      );
      expect(
        ann.allEntries().where((e) => e.field == MailKeys.mailbox),
        isNotEmpty,
        reason: "Ben's entry is in Ann's log",
      );
      expect(Mail(ann).setup, isNull);
    });
  });

  group('taking', () {
    setUp(setUpMailbox);

    test('a Mail becomes a Note in the Area Mail, dated by the Mail', () {
      final mail = Mail(ann);
      final taken = mail.take(plain('one@example.org', 'Dinner'));
      expect(taken.result, MailTakeResult.taken);
      final area = mail.setup!.area;
      expect(taken.noteId, Mail.noteIdOf(area, 'one@example.org'));
      final note = Notes(ann).byId(taken.noteId!)!;
      expect(note.place, area);
      expect(note.nudge, isNull);
      expect(note.captured, DateTime.utc(2025, 12, 15, 8, 30));
      expect(note.text, startsWith('Dinner\nFrom: Ben Example'));
      expect(Places(ann).areaById(area)!.name, 'Mail');
      expect(ann.current(taken.noteId!, MailKeys.mailId), 'one@example.org');
      final areas = Places(ann).areas().length;
      expect(
        mail.take(plain('two@example.org', 'Lunch')).result,
        MailTakeResult.taken,
      );
      expect(Places(ann).areas(), hasLength(areas), reason: 'one for all');
    });

    test('a Mail taken once is held, also from the trash', () {
      final mail = Mail(ann);
      final raw = plain('one@example.org', 'Dinner');
      final id = mail.take(raw).noteId!;
      expect(mail.take(raw).result, MailTakeResult.held);
      Notes(ann).trash(id);
      expect(mail.take(raw).result, MailTakeResult.held);
      expect(
        ann.allEntries().where(
          (e) => e.entity == id && e.field == NoteKeys.text,
        ),
        hasLength(1),
        reason: 'written once',
      );
    });

    test('a Note another person wrote under the id does not hold it', () {
      final area = Mail(ann).setup!.area;
      final id = Mail.noteIdOf(area, 'one@example.org');
      benWrites(id, NoteKeys.type, NoteKeys.typeNote);
      expect(
        ann.allEntries().where((e) => e.entity == id),
        isNotEmpty,
        reason: "Ben's entry is in Ann's log",
      );
      expect(
        Mail(ann).take(plain('one@example.org', 'Dinner')).result,
        MailTakeResult.taken,
      );
    });

    test('a deleted Area Mail is made again for the next Mail', () {
      final mail = Mail(ann);
      mail.take(plain('one@example.org', 'Dinner'));
      final area = mail.setup!.area;
      Places(ann).deleteArea(area, NotesGo.trash);
      expect(Places(ann).areaById(area), isNull);
      final id = mail.take(plain('two@example.org', 'Lunch')).noteId!;
      expect(Places(ann).areaById(area), isNotNull);
      expect(Notes(ann).byId(id)!.place, area);
    });

    test('a Mail dated ahead is captured now', () {
      final id = Mail(ann)
          .take(
            eml([
              'Subject: Later',
              'Date: Fri, 1 Jan 2100 00:00:00 +0000',
              '',
              'x',
            ]),
          )
          .noteId!;
      expect(
        Notes(ann).byId(id)!.captured.isBefore(DateTime.utc(2030)),
        isTrue,
      );
    });

    test('pictures become photos and files attachments', () {
      final id = Mail(ann)
          .take(
            eml([
              'Subject: Scan',
              'Content-Type: multipart/mixed; boundary="b"',
              '',
              '--b',
              'Content-Type: text/plain',
              '',
              'See the scan.',
              '--b',
              'Content-Type: image/png',
              'Content-Transfer-Encoding: base64',
              '',
              'iVBORw0KGgo=',
              '--b',
              'Content-Type: application/pdf',
              'Content-Disposition: attachment; filename="Scan.pdf"',
              'Content-Transfer-Encoding: base64',
              '',
              'JVBERi0xLjQK',
              '--b--',
            ]),
          )
          .noteId!;
      final note = Notes(ann).byId(id)!;
      expect(note.photos, hasLength(1));
      expect(note.attachments, hasLength(1));
      expect(note.attachments.single.name, 'Scan.pdf');
      expect(note.attachments.single.mediaType, 'application/pdf');
      expect(ann.file(note.attachments.single.hash), utf8.encode('%PDF-1.4\n'));
    });
  });

  group("a server's answer for the person (obf-1399)", () {
    test('is one line without control characters', () {
      expect(
        mailServerSaid(' [AUTH]\tApplication-specific\r\n password required '),
        '[AUTH] Application-specific password required',
      );
    });

    test('is cut to its length', () {
      final said = mailServerSaid('x' * (mailSaidLength + 50));
      expect(said, hasLength(mailSaidLength));
      expect(said, endsWith('…'));
    });

    test('is nothing when empty or when it holds the password', () {
      expect(mailServerSaid(null), isNull);
      expect(mailServerSaid(' \r\n'), isNull);
      expect(mailServerSaid('no hunter2 here', password: 'hunter2'), isNull);
      expect(mailServerSaid('refused', password: ''), 'refused');
    });
  });

  test('taking without a setup is refused', () {
    expect(
      () => Mail(ann).take(plain('one@x', 'A')),
      throwsA(isA<StateError>()),
    );
  });

  group('folders', () {
    test('the folder is found at the top or under the inbox', () {
      expect(
        mailFolderIn([folder('INBOX', '/'), folder('Old Brain Fix', '/')]),
        'Old Brain Fix',
      );
      expect(
        mailFolderIn([
          folder('INBOX', '.'),
          folder('Inbox.Old Brain Fix', '.'),
        ]),
        'Inbox.Old Brain Fix',
      );
      expect(
        mailFolderIn([folder('INBOX', '.'), folder('Work.Old Brain Fix', '.')]),
        isNull,
      );
    });

    test('the folder is made where the others lie', () {
      expect(
        mailFolderNames([folder('INBOX', '.'), folder('INBOX.Sent', '.')]),
        ['INBOX.Old Brain Fix', 'Old Brain Fix'],
      );
      expect(mailFolderNames([folder('INBOX', '/'), folder('Sent', '/')]), [
        'Old Brain Fix',
        'INBOX/Old Brain Fix',
      ]);
      expect(mailFolderNames([folder('INBOX')]), ['Old Brain Fix']);
    });
  });

  group('a fetch', () {
    setUp(setUpMailbox);

    test('takes the oldest first and moves each after its Note', () async {
      final server = FakeServer(ann, {
        7: plain('seven@x', 'Seven'),
        3: plain('three@x', 'Three'),
      });
      final told = <(int, int)>[];
      final summary = await fetchMail(
        ann,
        server,
        progress: (done, of) => told.add((done, of)),
      );
      expect(summary.taken, 2);
      expect(summary.problem, isNull);
      expect(server.calls, [
        'open imap.example.org',
        'folders',
        'create Old Brain Fix',
        'inbox',
        'fetch 3',
        'move 3 Old Brain Fix',
        'fetch 7',
        'move 7 Old Brain Fix',
        'close',
      ]);
      expect(server.notesAtMove, [1, 2], reason: 'each Note before its move');
      expect(told, [(0, 2), (1, 2), (2, 2)]);
    });

    test('an IMAP that deletes, and POP3, delete each after its Note '
        'and ask for no folder (obf-1372)', () async {
      for (final (protocol, after) in [
        (MailProtocol.imap, MailAfterFetch.delete),
        (MailProtocol.pop3, MailAfterFetch.move),
      ]) {
        final had = Mail(ann).setup;
        Mail(ann).setUp(
          host: had?.host ?? '',
          port: had?.port ?? 993,
          username: had?.username ?? '',
          protocol: protocol,
          afterFetch: after,
        );
        final server = FakeServer(ann, {
          8: plain('eight-$protocol@x', 'Eight'),
          5: plain('five-$protocol@x', 'Five'),
        });
        final summary = await fetchMail(ann, server);
        expect(summary.taken, 2);
        expect(server.calls, [
          'open imap.example.org',
          'inbox',
          'fetch 5',
          'delete 5',
          'fetch 8',
          'delete 8',
          'close',
        ]);
        expect(server.notesAtMove.last - server.notesAtMove.first, 1);
      }
    });

    test('moves a Mail held already too', () async {
      final raw = plain('one@x', 'One');
      Mail(ann).take(raw);
      final server = FakeServer(ann, {1: raw});
      final summary = await fetchMail(ann, server);
      expect((summary.taken, summary.held), (0, 1));
      expect(server.moved, [1]);
    });

    test('leaves a Mail too large or unreadable in the inbox', () async {
      final server = FakeServer(ann, {
        1: plain('one@x', 'One'),
        2: plain('two@x', 'Two'),
        3: Uint8List(0),
      });
      server.sizes[1] = 30 << 20;
      final summary = await fetchMail(ann, server);
      expect((summary.taken, summary.tooLarge, summary.failed), (1, 1, 1));
      expect(server.moved, [2]);
      expect(server.calls, isNot(contains('fetch 1')), reason: 'not fetched');
    });

    test('takes at most its count and stops when asked', () async {
      final server = FakeServer(ann, {
        for (var i = 1; i <= 4; i++) i: plain('m$i@x', 'M'),
      });
      final summary = await fetchMail(ann, server, maxMails: 3);
      expect((summary.taken, summary.left), (3, 1));
      var asked = 0;
      final again = FakeServer(ann, {
        5: plain('five@x', 'F'),
        6: plain('six@x', 'S'),
      });
      final stopped = await fetchMail(ann, again, stop: () => ++asked > 1);
      expect(stopped.stopped, isTrue);
      expect((stopped.taken, stopped.left), (1, 1));
      expect(again.moved, [5]);
    });

    test('stops when its time ran out', () async {
      final server = FakeServer(ann, {1: plain('one@x', 'One')});
      final summary = await fetchMail(
        ann,
        server,
        deadline: DateTime.utc(2000),
      );
      expect(summary.stopped, isTrue);
      expect((summary.taken, summary.left), (0, 1));
      expect(server.moved, isEmpty);
    });

    test('ends with what was done kept when the server fails', () async {
      final server = FakeServer(ann, {
        1: plain('one@x', 'One'),
        2: plain('two@x', 'Two'),
      })..failFetch = 2;
      final summary = await fetchMail(ann, server);
      expect(summary.taken, 1);
      expect(summary.problem, MailProblem.server);
      expect(server.calls.last, 'close');
    });
  });

  group("a Mail's Attachments (obf-1404, obf-1407)", () {
    setUp(setUpMailbox);

    /// The Note the Mail [raw] became by a fetch.
    Future<String> fetched(Uint8List raw) async {
      expect((await fetchMail(ann, FakeServer(ann, {1: raw}))).taken, 1);
      return Mail.noteIdOf(Mail(ann).setup!.area, read(raw).key);
    }

    /// The PDF [hash] is on [on] alone, its pages counted there, and
    /// stays so when the Mail [raw] of [mailNote] is offered again.
    Future<void> stays(
      Uint8List raw,
      String mailNote,
      String hash,
      String on,
    ) async {
      final notes = Notes(ann);
      final before = ann.entitiesOfType(NoteKeys.typeNote).length;
      Future<void> again() async {
        final server = FakeServer(ann, {2: raw});
        final summary = await fetchMail(ann, server);
        expect((summary.taken, summary.held), (0, 1));
        expect(server.moved, [2]);
        ann.dropRemovedBlobs();
        expect(ann.entitiesOfType(NoteKeys.typeNote), hasLength(before));
        expect(notes.byId(mailNote)!.attachments, isEmpty);
        expect(notes.byId(on)!.attachments.single.hash, hash);
        expect(notes.byId(on)!.attachments.single.name, 'Scan.pdf');
        expect(notes.fileBytes(hash), utf8.encode('%PDF-1.4\n'));
      }

      await again();
      // The pass that counts a Mail's PDF (obf-1400).
      expect(notes.uncountedPdfs(), [(noteId: on, hash: hash)]);
      expect(notes.setAttachmentPages(mailNote, hash, 3), isFalse);
      expect(notes.setAttachmentPages(on, hash, 3), isTrue);
      expect(notes.uncountedPdfs(), isEmpty);
      await again();
      expect(notes.byId(on)!.attachments.single.pages, 3);
    }

    test('a PDF moved to another Note stays there when the Mail comes '
        'again', () async {
      final raw = scan('scan@example.org');
      final note = await fetched(raw);
      final hash = Notes(ann).byId(note)!.attachments.single.hash;
      final other = Notes(ann).capture('Papers').id;
      Notes(ann).moveAttachment(note, hash, other);
      await stays(raw, note, hash, other);
    });

    test('a PDF made a Note of its own stays there when the Mail comes '
        'again', () async {
      final raw = scan('scan@example.org');
      final note = await fetched(raw);
      final hash = Notes(ann).byId(note)!.attachments.single.hash;
      final made = Notes(ann).noteOfAttachment(note, hash);
      expect(made, isNot(note));
      await stays(raw, note, hash, made);
    });

    /// A Mail with a part of [type] without a file name: attached beside
    /// its text, or a third form of it beside plain text and HTML. The
    /// file ends in a line break of its own, before the delimiter's.
    Uint8List nameless(String type, List<String> file, {required bool form}) =>
        eml([
          'From: Ben Example <ben@example.org>',
          'Subject: Dinner',
          'Message-ID: <nameless-$form@example.org>',
          'Content-Type: multipart/${form ? 'alternative' : 'mixed'}; '
              'boundary="b"',
          '',
          '--b',
          'Content-Type: text/plain; charset=UTF-8',
          '',
          'Come to dinner.',
          if (form) ...[
            '--b',
            'Content-Type: text/html; charset=UTF-8',
            '',
            '<p>Come to <b>dinner</b>.</p>',
          ],
          '--b',
          'Content-Type: $type',
          if (!form) 'Content-Disposition: attachment',
          'Content-Transfer-Encoding: 7bit',
          '',
          ...file,
          '',
          '--b--',
        ]);

    test('an invitation without a file name is kept and imports', () async {
      for (final form in [false, true]) {
        final note = await fetched(
          nameless(
            'text/calendar; charset="UTF-8"; method=REQUEST',
            invitation,
            form: form,
          ),
        );
        final shown = Notes(ann).byId(note)!;
        expect(
          shown.text,
          endsWith(form ? 'Come to **dinner**.' : 'Come to dinner.'),
        );
        final file = shown.attachments.single;
        expect((file.name, file.mediaType), ('', 'text/calendar'));
        expect(CalendarFiles.isCalendarFile(file.name, file.mediaType), isTrue);
        final bytes = Notes(ann).fileBytes(file.hash)!;
        expect(
          utf8.decode(bytes),
          [for (final line in invitation) '$line\r\n'].join(),
          reason: 'every line break of its own, none of the delimiter',
        );
        final calendars = CalendarFiles(ann);
        final event = calendars.read(bytes, wallClock: (utc) => utc)!.single;
        expect(event.title, 'Dinner');
        expect(event.start!.key, '2026-06-01T19:00');
        // The second Mail holds the event the first one brought.
        expect(event.skip, form ? CalendarSkip.already : null);
        expect(
          calendars.importInto(note, bytes, wallClock: (utc) => utc),
          hasLength(form ? 0 : 1),
        );
      }
    });

    test('a contact without a file name is kept with its media type', () async {
      for (final form in [false, true]) {
        final note = await fetched(
          nameless('text/vcard; charset=utf-8', contact, form: form),
        );
        final file = Notes(ann).byId(note)!.attachments.single;
        expect((file.name, file.mediaType), ('', 'text/vcard'));
        expect(
          utf8.decode(Notes(ann).fileBytes(file.hash)!),
          [for (final line in contact) '$line\r\n'].join(),
        );
      }
    });

    test('a part loses the line break of its delimiter alone', () {
      List<String> filesOf(String encoding) => [
        for (final f in read(
          eml([
            'Subject: Files',
            'Content-Type: multipart/mixed; boundary="b"',
            '',
            for (final ends in [false, true]) ...[
              '--b',
              'Content-Type: text/calendar',
              if (encoding.isNotEmpty) 'Content-Transfer-Encoding: $encoding',
              '',
              'x',
              if (ends) '',
            ],
            '--b--',
          ]),
        ).files)
          utf8.decode(f.bytes),
      ];
      for (final encoding in [
        '',
        '7bit',
        '8bit',
        'quoted-printable',
        'x-own',
      ]) {
        expect(filesOf(encoding), ['x', 'x\r\n'], reason: encoding);
      }
    });
  });

  test('without a setup or password nothing is asked', () async {
    final server = FakeServer(ann, {1: plain('one@x', 'One')});
    expect((await fetchMail(ann, server)).problem, MailProblem.notSetUp);
    Mail(ann).setUp(host: 'imap.example.org', username: 'ann');
    expect((await fetchMail(ann, server)).problem, MailProblem.notSetUp);
    expect(server.calls, isEmpty);
  });

  // Against a GreenMail running where OBF_IMAP_TEST says, host:port of
  // its IMAPS (docs: ADR 0089).
  final at = Platform.environment['OBF_IMAP_TEST'];
  test(
    'a real mailbox is fetched and its Mails moved',
    skip: at == null ? 'needs a GreenMail at OBF_IMAP_TEST=host:port' : false,
    () async {
      final colon = at!.lastIndexOf(':');
      final host = at.substring(0, colon);
      final port = int.parse(at.substring(colon + 1));
      final user = 'ann$pid';
      // The test server's own certificate: the first one shown, that one
      // alone. Never in the app.
      List<int>? first;
      bool trust(X509Certificate c) {
        first ??= c.der;
        return sameBytes(first, c.der);
      }

      final putting = em.ImapClient(onBadCertificate: trust);
      await putting.connectToServer(host, port);
      await putting.login(user, 'secret');
      for (final id in ['real-one@example.org', 'real-two@example.org']) {
        await putting.appendMessageBytes(
          plain(id, id),
          targetMailboxPath: 'INBOX',
        );
      }
      Mail(ann)
          .setUp(host: host, port: port, username: user, password: 'secret');
      // The app's trust: the test server's own certificate is refused.
      final refused = await fetchMail(ann, ImapMailServer());
      expect(refused.problem, MailProblem.certificate);
      expect(refused.taken, 0);
      final server = ImapMailServer(trust: trust);
      final summary = await fetchMail(ann, server);
      expect(summary.problem, isNull);
      expect(summary.taken, 2);
      final listed = await putting.listMailboxes(recursive: true);
      final moved = mailFolderIn([
        for (final m in listed) MailFolder(m.path, m.pathSeparator),
      ]);
      expect(moved, isNotNull);
      expect((await putting.selectMailboxByPath(moved!)).messagesExists, 2);
      expect((await putting.selectInbox()).messagesExists, 0);
      final again = await fetchMail(ann, server);
      expect((again.taken, again.held, again.problem), (0, 0, null));
      await putting.logout();
      await putting.disconnect();
    },
  );
}

/// Whether [a] and [b] hold the same bytes.
bool sameBytes(List<int>? a, List<int>? b) {
  if (a == null || b == null || a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
