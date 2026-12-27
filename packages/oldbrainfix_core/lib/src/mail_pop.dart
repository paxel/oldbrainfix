import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'mail.dart';
import 'mail_imap.dart';

/// A [MailServer] over POP3 with TLS (obf-1372), as the desktop core's
/// `mail::PopMailServer`: USER and PASS, LIST, RETR and DELE, nothing
/// more. POP3 has no folders: a Mail fetched is deleted, and the server
/// lets it go only when the session ends with QUIT, so a fetch that
/// breaks off loses nothing. The server's certificate is checked against
/// the system's roots and its name. Nothing is logged, the password least
/// of all.
class PopMailServer implements MailServer {
  /// Decides on a certificate the system does not trust; null, as in the
  /// apps, refuses every such one. Only tests pass one.
  final bool Function(X509Certificate certificate)? trust;

  /// How long connecting may take, and each answer of the server.
  final Duration timeout;

  PopMailServer({this.trust, this.timeout = const Duration(seconds: 30)});

  SecureSocket? _socket;
  StreamIterator<List<int>>? _reads;
  final _held = BytesBuilder(copy: false);

  @override
  Future<void> open(MailboxSetup setup) async {
    await close();
    final password = setup.password;
    if (password == null || password.isEmpty) {
      throw const MailServerError(MailProblem.notSetUp, 'no password');
    }
    try {
      // Closed by [close].
      _socket = await SecureSocket.connect(
        setup.host,
        setup.port,
        onBadCertificate: trust,
        timeout: timeout,
      );
      _reads = StreamIterator(_socket ?? const Stream<List<int>>.empty());
      // A write into a connection the server broke fails here, not in
      // the fetch: the next read tells it.
      unawaited(_socket?.done.then<void>((_) {}, onError: (Object _) {}));
      _held.clear();
    } on Object catch (e) {
      throw _error(e);
    }
    await _answer('greeting');
    await _command('USER ${setup.username}', login: true);
    await _command('PASS $password', login: true);
  }

  @override
  Future<List<MailFolder>> folders() async => const <MailFolder>[];

  @override
  Future<void> createFolder(String name) async =>
      throw const MailServerError(MailProblem.server, 'POP3 has no folders');

  @override
  Future<List<MailOnServer>> inbox() async {
    await _command('LIST');
    final listed = <MailOnServer>[];
    for (final line in ascii.decode(await _lines()).split('\r\n')) {
      final parts = line.trim().split(' ');
      final number = int.tryParse(parts.first);
      if (number == null || parts.length < 2) continue;
      listed.add(MailOnServer(number, int.tryParse(parts[1]) ?? 0));
    }
    return listed;
  }

  @override
  Future<Uint8List> fetch(int uid) async {
    await _command('RETR $uid');
    return _lines();
  }

  @override
  Future<void> moveTo(int uid, String folder) async =>
      throw const MailServerError(MailProblem.server, 'POP3 has no folders');

  @override
  Future<void> delete(int uid) => _command('DELE $uid');

  @override
  Future<void> close() async {
    if (_socket == null) return;
    try {
      // QUIT lets the server delete what DELE marked; its +OK is awaited,
      // so the deletes are done when the fetch ends.
      await _command('QUIT');
      await _socket?.close().timeout(timeout);
    } on Object {
      // Closing never fails the fetch.
    }
    _socket?.destroy();
    _socket = null;
    _reads = null;
  }

  /// Sends [line] and reads its answer; a refusal while [login] is one of
  /// the username and password.
  Future<void> _command(String line, {bool login = false}) async {
    final socket = _socket;
    if (socket == null) {
      throw const MailServerError(MailProblem.unreachable, 'not connected');
    }
    try {
      socket.add(utf8.encode('$line\r\n'));
    } on Object catch (e) {
      throw _error(e);
    }
    await _answer(login ? 'login' : line.split(' ').first, login: login);
  }

  /// Reads one answer line: `+OK` goes on, `-ERR` is refused.
  Future<void> _answer(String what, {bool login = false}) async {
    final line = ascii.decode(await _line(), allowInvalid: true);
    if (line.startsWith('+OK')) return;
    // What follows -ERR is the server's own sentence (obf-1399).
    final said = line.startsWith('-ERR') ? line.substring(4) : line;
    if (login) {
      throw MailServerError(MailProblem.login, 'login refused', said: said);
    }
    throw MailServerError(MailProblem.server, '$what refused', said: said);
  }

  /// The lines of a multi-line answer up to the lone ".", their leading
  /// dots unstuffed, each ending in CRLF.
  Future<Uint8List> _lines() async {
    final out = BytesBuilder(copy: false);
    while (true) {
      final line = await _line();
      if (line.length == 1 && line[0] == 0x2e) break;
      out.add(
        line.isNotEmpty && line[0] == 0x2e
            ? Uint8List.sublistView(line, 1)
            : line,
      );
      out.add(const [0x0d, 0x0a]);
    }
    return out.takeBytes();
  }

  /// The next line without its CRLF.
  Future<Uint8List> _line() async {
    while (true) {
      final held = _held.toBytes();
      final end = _lineEnd(held);
      if (end >= 0) {
        _held.clear();
        _held.add(Uint8List.sublistView(held, end + 2));
        return Uint8List.sublistView(held, 0, end);
      }
      final reads = _reads;
      if (reads == null) {
        throw const MailServerError(MailProblem.unreachable, 'not connected');
      }
      final bool more;
      try {
        more = await reads.moveNext().timeout(timeout);
      } on Object catch (e) {
        throw _error(e);
      }
      if (!more) {
        throw const MailServerError(
          MailProblem.unreachable,
          'the connection broke',
        );
      }
      _held.add(reads.current);
    }
  }

  static int _lineEnd(Uint8List bytes) {
    for (var i = 0; i + 1 < bytes.length; i++) {
      if (bytes[i] == 0x0d && bytes[i + 1] == 0x0a) return i;
    }
    return -1;
  }

  static MailServerError _error(Object e) => switch (e) {
    MailServerError() => e,
    HandshakeException() || TlsException() => const MailServerError(
      MailProblem.certificate,
      'the server was not trusted',
    ),
    SocketException() || TimeoutException() => const MailServerError(
      MailProblem.unreachable,
      'the server was not reached',
    ),
    _ => const MailServerError(MailProblem.unreachable, 'the connection broke'),
  };
}

/// The apps' [MailServer] (obf-1372): IMAP or POP3 as the setup it is
/// opened with says, each over TLS.
class TlsMailServer implements MailServer {
  /// As [ImapMailServer.trust]: only tests pass one.
  final bool Function(X509Certificate certificate)? trust;
  final Duration timeout;

  TlsMailServer({this.trust, this.timeout = const Duration(seconds: 30)});

  MailServer? _server;

  MailServer get _open =>
      _server ??
      (throw const MailServerError(MailProblem.unreachable, 'not connected'));

  @override
  Future<void> open(MailboxSetup setup) async {
    await close();
    final server = switch (setup.protocol) {
      MailProtocol.imap => ImapMailServer(trust: trust, timeout: timeout),
      MailProtocol.pop3 => PopMailServer(trust: trust, timeout: timeout),
    };
    _server = server;
    await server.open(setup);
  }

  @override
  Future<List<MailFolder>> folders() => _open.folders();

  @override
  Future<void> createFolder(String name) => _open.createFolder(name);

  @override
  Future<List<MailOnServer>> inbox() => _open.inbox();

  @override
  Future<Uint8List> fetch(int uid) => _open.fetch(uid);

  @override
  Future<void> moveTo(int uid, String folder) => _open.moveTo(uid, folder);

  @override
  Future<void> delete(int uid) => _open.delete(uid);

  @override
  Future<void> close() async {
    final server = _server;
    _server = null;
    await server?.close();
  }
}
