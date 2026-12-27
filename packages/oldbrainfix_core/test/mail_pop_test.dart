// fetchMail through the real PopMailServer against a scripted POP3S
// server on 127.0.0.1, in every test run (obf-1372): USER, PASS, LIST,
// RETR, DELE and QUIT, and every command line it got kept.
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

/// What the scripted server holds and answers, and what it was asked;
/// kept from one connection to the next.
class ScriptedPop {
  ScriptedPop(this.inbox);

  /// The Mails, by number, oldest first.
  final List<Uint8List> inbox;

  /// The password PASS takes.
  var password = 'secret';

  /// Asked for this Mail's bytes, the server hangs up.
  int? hangUpAt;

  /// Every command line got.
  final lines = <String>[];

  late final SecureServerSocket _server;

  int get port => _server.port;

  Future<void> start() async {
    final context = SecurityContext()
      ..useCertificateChainBytes(utf8.encode(testCert))
      ..usePrivateKeyBytes(utf8.encode(testKey));
    _server = await SecureServerSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
      context,
    );
    _server.listen(_serve, onError: (Object _) {});
  }

  Future<void> stop() => _server.close();

  /// One session: what DELE marks goes only with QUIT.
  void _serve(SecureSocket socket) {
    final marked = <int>{};
    var held = '';
    unawaited(socket.done.then<void>((_) {}, onError: (Object _) {}));
    void say(String text) => socket.add(latin1.encode(text));
    say('+OK POP3 ready\r\n');
    socket.listen((bytes) {
      held += latin1.decode(bytes);
      while (held.contains('\r\n')) {
        final end = held.indexOf('\r\n');
        final line = held.substring(0, end);
        held = held.substring(end + 2);
        lines.add(line);
        final words = line.split(' ');
        final number = words.length > 1 ? int.tryParse(words[1]) : null;
        switch (words.first) {
          case 'USER':
            say('+OK\r\n');
          case 'PASS':
            say(line == 'PASS $password' ? '+OK\r\n' : '-ERR wrong\r\n');
          case 'LIST':
            say('+OK\r\n');
            for (final (i, raw) in inbox.indexed) {
              if (!marked.contains(i + 1)) say('${i + 1} ${raw.length}\r\n');
            }
            say('.\r\n');
          case 'RETR' when number != null && number <= inbox.length:
            if (hangUpAt == number) {
              socket.destroy();
              return;
            }
            say('+OK\r\n');
            final text = latin1.decode(inbox[number - 1]);
            final body = text.endsWith('\r\n')
                ? text.substring(0, text.length - 2)
                : text;
            for (final l in body.split('\r\n')) {
              say('${l.startsWith('.') ? '.' : ''}$l\r\n');
            }
            say('.\r\n');
          case 'DELE' when number != null:
            marked.add(number);
            say('+OK\r\n');
          case 'QUIT':
            final gone = marked.toList()..sort((a, b) => b - a);
            for (final n in gone) {
              inbox.removeAt(n - 1);
            }
            say('+OK bye\r\n');
            unawaited(socket.close());
          default:
            say('-ERR what\r\n');
        }
      }
    }, onError: (Object _) {});
  }
}

TlsMailServer trusting() => TlsMailServer(
  trust: (c) => base64.encode(c.der) == base64.encode(testCertDer),
  timeout: const Duration(seconds: 5),
);

void main() {
  late Store ann;

  setUp(() {
    ann = device(ticking(), 'Ann');
  });

  Future<ScriptedPop> serving(ScriptedPop script) async {
    await script.start();
    addTearDown(script.stop);
    Mail(ann).setUp(
      host: '127.0.0.1',
      port: script.port,
      username: 'ann',
      password: 'secret',
      protocol: MailProtocol.pop3,
    );
    return script;
  }

  int notes() => ann.entitiesOfType(NoteKeys.typeNote).length;

  test(
    'each Mail is made a Note, then deleted when the session ends',
    () async {
      final pop = await serving(
        ScriptedPop([plain('one@x', 'One'), plain('two@x', 'Two')]),
      );
      final summary = await fetchMail(ann, trusting());
      expect((summary.taken, summary.problem), (2, null));
      expect(notes(), 2);
      expect(pop.inbox, isEmpty);
      expect(pop.lines, [
        'USER ann',
        'PASS secret',
        'LIST',
        'RETR 1',
        'DELE 1',
        'RETR 2',
        'DELE 2',
        'QUIT',
      ]);
      final again = await fetchMail(ann, trusting());
      expect((again.taken, again.held, again.problem), (0, 0, null));
    },
  );

  test('a line starting with a dot comes back as it was sent', () async {
    final raw = plain('dot@x', 'Dots');
    final text = latin1
        .decode(raw)
        .replaceFirst('\r\n\r\n', '\r\n\r\n.top\r\n');
    final pop = await serving(ScriptedPop([latin1.encode(text)]));
    final server = trusting();
    await server.open(Mail(ann).setup ?? (throw StateError('no setup')));
    final got = await server.fetch(1);
    await server.close();
    expect(latin1.decode(got), text.endsWith('\r\n') ? text : '$text\r\n');
    expect(pop.inbox, hasLength(1), reason: 'nothing deleted');
  });

  test('a server hanging up keeps the Notes and the Mails it had', () async {
    final pop = await serving(
      ScriptedPop([plain('one@x', 'One'), plain('two@x', 'Two')])..hangUpAt = 2,
    );
    final summary = await fetchMail(ann, trusting());
    expect((summary.taken, summary.problem), (1, MailProblem.unreachable));
    expect(notes(), 1);
    expect(pop.inbox, hasLength(2), reason: 'no QUIT, so DELE never took');
    pop.hangUpAt = null;
    final again = await fetchMail(ann, trusting());
    expect((again.taken, again.held, again.problem), (1, 1, null));
    expect(pop.inbox, isEmpty);
  });

  test('a wrong password is a refused login', () async {
    final pop = await serving(ScriptedPop([plain('one@x', 'One')]))
      ..password = 'other';
    final summary = await fetchMail(ann, trusting());
    expect((summary.taken, summary.problem), (0, MailProblem.login));
    // The server's own sentence comes along (obf-1399).
    expect(summary.said, 'wrong');
    expect(pop.inbox, hasLength(1));
  });

  test('a certificate the app does not trust is refused', () async {
    final pop = await serving(ScriptedPop([plain('one@x', 'One')]));
    final summary = await fetchMail(
      ann,
      TlsMailServer(timeout: const Duration(seconds: 5)),
    );
    expect((summary.taken, summary.problem), (0, MailProblem.certificate));
    expect(pop.lines, isEmpty, reason: 'nothing said');
  });
}
