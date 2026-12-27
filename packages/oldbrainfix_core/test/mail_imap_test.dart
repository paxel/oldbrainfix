// fetchMail through the real ImapMailServer against a scripted IMAPS
// server on 127.0.0.1, in every test run (obf-1323, ADR 0089): just
// enough IMAP4rev1 for enough_mail, and every command line it got kept.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'mail_test.dart' show plain;
import 'people_test.dart' show device;
import 'shared_areas_test.dart' show ticking;
import 'test_host.dart' show testCert, testCertDer, testKey;

const folderName = 'Old Brain Fix';

/// A Mail in the scripted inbox.
class Held {
  Held(this.uid, this.raw);

  final int uid;
  final Uint8List raw;
  var deleted = false;
}

/// What the scripted server holds and answers, and what it was asked;
/// kept from one connection to the next.
class ScriptedImap {
  ScriptedImap(this.capabilities, Map<int, Uint8List> mails)
    : inbox = [for (final e in mails.entries) Held(e.key, e.value)];

  /// What CAPABILITY answers.
  final String capabilities;

  /// The password LOGIN takes.
  var password = 'secret';

  /// Every folder: its delimiter and its name.
  final folders = <(String, String)>[('/', 'INBOX')];

  final List<Held> inbox;

  /// Mails moved or copied out, and where to.
  final filed = <(int, String)>[];

  /// CREATE is refused.
  var refusesFolders = false;

  /// Listed in the inbox, but its bytes never come.
  int? gone;

  /// Asked for this Mail's bytes, the server hangs up.
  int? hangUpAt;

  /// Every command line got, its tag first.
  final lines = <String>[];

  late final SecureServerSocket _server;

  int get port => _server.port;

  /// The commands got, without their tags.
  List<String> get commands => [
    for (final line in lines) line.substring(line.indexOf(' ') + 1),
  ];

  bool hasFolder(String name) => folders.any((f) => f.$2 == name);

  Future<void> start() async {
    final context = SecurityContext()
      ..useCertificateChainBytes(utf8.encode(testCert))
      ..usePrivateKeyBytes(utf8.encode(testKey));
    _server = await SecureServerSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
      context,
    );
    // A handshake the client refused arrives here as an error.
    _server.listen(_serve, onError: (Object _) {});
  }

  Future<void> stop() => _server.close();

  /// One connection: the greeting, then each command answered, until the
  /// client goes or the script hangs up.
  void _serve(SecureSocket socket) {
    var pending = <int>[];
    unawaited(socket.done.then<void>((_) {}, onError: (Object _) {}));
    socket.add(ascii.encode('* OK IMAP4rev1 ready\r\n'));
    socket.listen(
      (data) {
        pending.addAll(data);
        for (var end = lineEnd(pending); end != -1; end = lineEnd(pending)) {
          final line = utf8.decode(pending.sublist(0, end));
          pending = pending.sublist(end + 2);
          final reply = _answer(line);
          if (reply == null) {
            socket.destroy();
            return;
          }
          socket.add(reply);
        }
      },
      onError: (Object _) {},
      onDone: socket.destroy,
      cancelOnError: true,
    );
  }

  /// The answer to [line], or null to hang up.
  List<int>? _answer(String line) {
    lines.add(line);
    final space = line.indexOf(' ');
    final tag = space == -1 ? line : line.substring(0, space);
    final command = space == -1
        ? const <String>[]
        : words(line.substring(space + 1));
    final out = BytesBuilder(copy: false);
    void say(String text) => out.add(utf8.encode(text));
    void ok(String what) => say('$tag OK $what completed\r\n');

    /// MOVE or COPY of the Mails of [set] into [folder].
    void file(String set, String folder, {required bool moving}) {
      if (!hasFolder(folder)) {
        say('$tag NO [TRYCREATE] No such folder\r\n');
        return;
      }
      for (final uid in uidsIn(set)) {
        final at = inbox.indexWhere((m) => m.uid == uid);
        if (at == -1) continue;
        filed.add((uid, folder));
        if (moving) {
          inbox.removeAt(at);
          say('* ${at + 1} EXPUNGE\r\n');
        }
      }
      ok(moving ? 'MOVE' : 'COPY');
    }

    /// The Mails marked deleted that [chosen] takes, removed.
    void expunge(bool Function(int uid) chosen) {
      for (var at = 0; at < inbox.length;) {
        if (inbox[at].deleted && chosen(inbox[at].uid)) {
          inbox.removeAt(at);
          say('* ${at + 1} EXPUNGE\r\n');
        } else {
          at++;
        }
      }
      ok('EXPUNGE');
    }

    switch (command) {
      case ['CAPABILITY']:
        say('* CAPABILITY $capabilities\r\n');
        ok('CAPABILITY');
      case ['NOOP']:
        ok('NOOP');
      case ['LOGIN', _, final given] when given == password:
        ok('LOGIN');
      case ['LOGIN', _, _]:
        say('$tag NO [AUTHENTICATIONFAILED] Invalid credentials\r\n');
      case ['LIST', final reference, _]:
        // A reference, as enough_mail sends one after CREATE, lists
        // nothing.
        if (reference.isEmpty) {
          for (final (delimiter, name) in folders) {
            say('* LIST (\\HasNoChildren) "$delimiter" "$name"\r\n');
          }
        }
        ok('LIST');
      case ['CREATE', final name]:
        if (refusesFolders || hasFolder(name)) {
          say('$tag NO [CANNOT] Not made\r\n');
        } else {
          folders.add((folders.first.$1, name));
          ok('CREATE');
        }
      case ['SELECT' || 'EXAMINE', final name]
          when name.toUpperCase() == 'INBOX':
        var next = 1;
        for (final m in inbox) {
          if (m.uid >= next) next = m.uid + 1;
        }
        say('* FLAGS (\\Answered \\Flagged \\Deleted \\Seen \\Draft)\r\n');
        say('* ${inbox.length} EXISTS\r\n');
        say('* 0 RECENT\r\n');
        say('* OK [UIDVALIDITY 1] UIDs valid\r\n');
        say('* OK [UIDNEXT $next] Predicted next UID\r\n');
        say('$tag OK [READ-WRITE] SELECT completed\r\n');
      case ['UID', 'SEARCH', 'UNDELETED']:
        final found = [
          for (final m in inbox)
            if (!m.deleted) ' ${m.uid}',
        ];
        say('* SEARCH${found.join()}\r\n');
        ok('SEARCH');
      case ['UID', 'FETCH', final set, '(UID', 'RFC822.SIZE)']:
        for (final uid in uidsIn(set)) {
          final at = inbox.indexWhere((m) => m.uid == uid);
          if (at == -1) continue;
          say(
            '* ${at + 1} FETCH (UID $uid RFC822.SIZE '
            '${inbox[at].raw.length})\r\n',
          );
        }
        ok('FETCH');
      case ['UID', 'FETCH', final set, 'BODY.PEEK[]']:
        for (final uid in uidsIn(set)) {
          if (uid == hangUpAt) return null;
          final at = inbox.indexWhere((m) => m.uid == uid);
          if (at == -1 || uid == gone) continue;
          final raw = inbox[at].raw;
          say('* ${at + 1} FETCH (UID $uid BODY[] {${raw.length}}\r\n');
          out.add(raw);
          say(')\r\n');
        }
        ok('FETCH');
      case ['UID', 'MOVE', final set, final folder]:
        file(set, folder, moving: true);
      case ['UID', 'COPY', final set, final folder]:
        file(set, folder, moving: false);
      case ['UID', 'STORE', final set, '+FLAGS.SILENT', r'(\Deleted)']:
        final uids = uidsIn(set);
        for (final m in inbox) {
          if (uids.contains(m.uid)) m.deleted = true;
        }
        ok('STORE');
      case ['UID', 'EXPUNGE', final set]:
        final uids = uidsIn(set);
        expunge(uids.contains);
      case ['EXPUNGE']:
        expunge((_) => true);
      case ['LOGOUT']:
        say('* BYE Logging out\r\n');
        ok('LOGOUT');
      default:
        say('$tag BAD Unknown command\r\n');
    }
    return out.takeBytes();
  }
}

/// Where the first CRLF in [bytes] starts; -1 when there is none.
int lineEnd(List<int> bytes) {
  for (var i = 0; i + 1 < bytes.length; i++) {
    if (bytes[i] == 13 && bytes[i + 1] == 10) return i;
  }
  return -1;
}

/// The words of [command]: atoms split at spaces, quoted strings read
/// with their escapes.
List<String> words(String command) {
  final out = <String>[];
  var i = 0;
  while (i < command.length) {
    if (command[i] == ' ') {
      i++;
      continue;
    }
    final word = StringBuffer();
    if (command[i] == '"') {
      i++;
      while (i < command.length && command[i] != '"') {
        if (command[i] == r'\' && i + 1 < command.length) i++;
        word.write(command[i]);
        i++;
      }
      i++;
    } else {
      while (i < command.length && command[i] != ' ') {
        word.write(command[i]);
        i++;
      }
    }
    out.add(word.toString());
  }
  return out;
}

/// The UIDs of an IMAP set such as `1:3,7`.
List<int> uidsIn(String set) => [
  for (final part in set.split(','))
    for (
      var uid = int.parse(part.split(':').first);
      uid <= int.parse(part.split(':').last);
      uid++
    )
      uid,
];

/// The app's client, trusting the scripted server's own certificate.
ImapMailServer trusting() => ImapMailServer(
  trust: (c) => base64.encode(c.der) == base64.encode(testCertDer),
  timeout: const Duration(seconds: 5),
);

Map<int, Uint8List> twoMails() => {
  1: plain('one@x', 'One'),
  2: plain('two@x', 'Two'),
};

/// The commands that file Mails away: COPY, STORE and EXPUNGE.
List<String> filing(List<String> commands) => [
  for (final c in commands)
    if (c.startsWith('UID COPY') ||
        c.startsWith('UID STORE') ||
        c.contains('EXPUNGE'))
      c,
];

void main() {
  late Store ann;

  setUp(() {
    ann = device(ticking(), 'Ann');
  });

  /// [script] serving, and Ann's mailbox on it.
  Future<ScriptedImap> serving(ScriptedImap script) async {
    await script.start();
    addTearDown(script.stop);
    Mail(ann).setUp(
      host: '127.0.0.1',
      port: script.port,
      username: 'ann',
      password: 'secret',
    );
    return script;
  }

  int notes() => ann.entitiesOfType(NoteKeys.typeNote).length;

  test(
    'a server with MOVE has both Mails moved into the folder made for them',
    () async {
      final imap = await serving(
        ScriptedImap('IMAP4rev1 MOVE UIDPLUS', twoMails()),
      );
      final server = trusting();
      final summary = await fetchMail(ann, server);
      expect((summary.taken, summary.problem), (2, null));
      expect(notes(), 2);
      expect(imap.filed, [(1, folderName), (2, folderName)]);
      expect(imap.inbox, isEmpty);
      expect(imap.hasFolder(folderName), isTrue);
      expect(
        imap.commands,
        containsAll([
          'CREATE "Old Brain Fix"',
          'UID MOVE 1 "Old Brain Fix"',
          'UID MOVE 2 "Old Brain Fix"',
        ]),
      );
      expect(filing(imap.commands), isEmpty);
      expect(imap.commands.last, 'LOGOUT');
      // The server as the first run left it: nothing to take.
      final again = await fetchMail(ann, server);
      expect((again.taken, again.held, again.problem), (0, 0, null));
      expect(
        imap.commands.where((c) => c.startsWith('CREATE')),
        hasLength(1),
        reason: 'the folder made once',
      );
    },
  );

  test(
    'without MOVE each Mail is copied, marked and expunged by its UID alone',
    () async {
      final imap = await serving(
        ScriptedImap('IMAP4rev1 UIDPLUS', twoMails())
          ..folders.add(('/', folderName)),
      );
      final summary = await fetchMail(ann, trusting());
      expect((summary.taken, summary.problem), (2, null));
      expect(imap.filed, [(1, folderName), (2, folderName)]);
      expect(imap.inbox, isEmpty);
      expect(filing(imap.commands), [
        'UID COPY 1 "Old Brain Fix"',
        r'UID STORE 1 +FLAGS.SILENT (\Deleted)',
        'UID EXPUNGE 1',
        'UID COPY 2 "Old Brain Fix"',
        r'UID STORE 2 +FLAGS.SILENT (\Deleted)',
        'UID EXPUNGE 2',
      ]);
      expect(
        imap.commands,
        isNot(contains('EXPUNGE')),
        reason: 'never the whole inbox',
      );
      expect(imap.commands.where((c) => c.startsWith('CREATE')), isEmpty);
    },
  );

  test('set to delete, each Mail is marked and expunged by its UID alone, '
      'no folder asked for (obf-1372)', () async {
    final imap = await serving(
      ScriptedImap('IMAP4rev1 MOVE UIDPLUS', twoMails()),
    );
    Mail(ann).setUp(
      host: '127.0.0.1',
      port: imap.port,
      username: 'ann',
      afterFetch: MailAfterFetch.delete,
    );
    final summary = await fetchMail(
      ann,
      TlsMailServer(
        trust: (c) => base64.encode(c.der) == base64.encode(testCertDer),
        timeout: const Duration(seconds: 5),
      ),
    );
    expect((summary.taken, summary.problem), (2, null));
    expect(imap.inbox, isEmpty);
    expect(imap.filed, isEmpty);
    expect(filing(imap.commands), [
      r'UID STORE 1 +FLAGS.SILENT (\Deleted)',
      'UID EXPUNGE 1',
      r'UID STORE 2 +FLAGS.SILENT (\Deleted)',
      'UID EXPUNGE 2',
    ]);
    expect(
      imap.commands.where((c) => c == 'LIST "" "*"' || c.startsWith('CREATE')),
      isEmpty,
    );
  });

  test('without MOVE or UIDPLUS each Mail stays marked deleted', () async {
    final imap = await serving(
      ScriptedImap('IMAP4rev1', twoMails())..folders.add(('/', folderName)),
    );
    final server = trusting();
    final summary = await fetchMail(ann, server);
    expect((summary.taken, summary.problem), (2, null));
    expect(imap.filed, [(1, folderName), (2, folderName)]);
    expect(filing(imap.commands), [
      'UID COPY 1 "Old Brain Fix"',
      r'UID STORE 1 +FLAGS.SILENT (\Deleted)',
      'UID COPY 2 "Old Brain Fix"',
      r'UID STORE 2 +FLAGS.SILENT (\Deleted)',
    ]);
    expect(imap.inbox, hasLength(2));
    expect(imap.inbox.every((m) => m.deleted), isTrue);
    // The inbox's search leaves the marked Mails out.
    final again = await fetchMail(ann, server);
    expect((again.taken, again.held, again.problem), (0, 0, null));
  });

  test('a wrong password is a refused login', () async {
    final imap = await serving(
      ScriptedImap('IMAP4rev1 MOVE', twoMails())..password = 'another',
    );
    final summary = await fetchMail(ann, trusting());
    expect((summary.taken, summary.problem), (0, MailProblem.login));
    // The server's own sentence comes along (obf-1399).
    expect(summary.said, contains('Invalid credentials'));
    expect(notes(), 0);
    expect(imap.commands.where((c) => c.startsWith('SELECT')), isEmpty);
  });

  test('a certificate the app does not trust is refused', () async {
    final imap = await serving(ScriptedImap('IMAP4rev1 MOVE', twoMails()));
    final summary = await fetchMail(
      ann,
      ImapMailServer(timeout: const Duration(seconds: 5)),
    );
    expect((summary.taken, summary.problem), (0, MailProblem.certificate));
    expect(imap.lines, isEmpty, reason: 'nothing said');
  });

  test('the folder is made under the inbox where every folder lies', () async {
    final imap = ScriptedImap('IMAP4rev1 MOVE', twoMails());
    imap.folders
      ..clear()
      ..addAll([('.', 'INBOX'), ('.', 'INBOX.Sent'), ('.', 'INBOX.Trash')]);
    await serving(imap);
    final summary = await fetchMail(ann, trusting());
    expect((summary.taken, summary.problem), (2, null));
    expect(imap.hasFolder('INBOX.Old Brain Fix'), isTrue);
    expect(imap.hasFolder(folderName), isFalse);
    expect(imap.filed, [
      (1, 'INBOX.Old Brain Fix'),
      (2, 'INBOX.Old Brain Fix'),
    ]);
    expect(imap.commands, contains('CREATE "INBOX.Old Brain Fix"'));
  });

  test('a server hanging up keeps the Notes written before', () async {
    final imap = await serving(
      ScriptedImap('IMAP4rev1 MOVE', twoMails())
        ..folders.add(('/', folderName))
        ..hangUpAt = 2,
    );
    final summary = await fetchMail(ann, trusting());
    expect(summary.taken, 1);
    // enough_mail fails the pending command as its own error.
    expect(
      summary.problem,
      isIn([MailProblem.unreachable, MailProblem.server]),
    );
    expect(notes(), 1, reason: "the first Mail's Note kept");
    expect(imap.filed, [(1, folderName)]);
  });

  test('a folder the server will not make ends the fetch', () async {
    final imap = await serving(
      ScriptedImap('IMAP4rev1 MOVE', twoMails())..refusesFolders = true,
    );
    final summary = await fetchMail(ann, trusting());
    expect((summary.taken, summary.problem), (0, MailProblem.server));
    expect(imap.commands.where((c) => c.startsWith('CREATE')).toList(), [
      'CREATE "Old Brain Fix"',
      'CREATE "INBOX/Old Brain Fix"',
    ]);
    expect(imap.commands.where((c) => c.startsWith('SELECT')), isEmpty);
  });

  test('a Mail whose bytes never come ends the fetch', () async {
    final imap = await serving(
      ScriptedImap('IMAP4rev1 MOVE', twoMails())
        ..folders.add(('/', folderName))
        ..gone = 1,
    );
    final summary = await fetchMail(ann, trusting());
    expect((summary.taken, summary.problem), (0, MailProblem.server));
    expect(imap.inbox, hasLength(2), reason: 'nothing moved');
  });

  test('a server that is not there is unreachable', () async {
    final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = closed.port;
    await closed.close();
    Mail(
      ann,
    ).setUp(host: '127.0.0.1', port: port, username: 'ann', password: 'secret');
    final summary = await fetchMail(ann, trusting());
    expect((summary.taken, summary.problem), (0, MailProblem.unreachable));
  });
}
