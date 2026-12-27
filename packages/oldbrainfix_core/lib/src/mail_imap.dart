import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:enough_mail/enough_mail.dart'
    show
        BinaryMimeData,
        ImapClient,
        ImapException,
        MessageSequence,
        TextMimeData;

import 'mail.dart';

/// A [MailServer] over IMAP with TLS (obf-1323, ADR 0089), as the
/// desktop core's `mail::ImapMailServer`: the server's certificate checked against
/// the system's roots and its name. Nothing is logged, the password least
/// of all.
class ImapMailServer implements MailServer {
  /// Decides on a certificate the system does not trust; null, as in the
  /// apps, refuses every such one. Only tests pass one, to trust a test
  /// server's own certificate.
  final bool Function(X509Certificate certificate)? trust;

  /// How long connecting may take, and each answer of the server.
  final Duration timeout;

  ImapMailServer({this.trust, this.timeout = const Duration(seconds: 30)});

  ImapClient? _client;
  bool _move = false;
  bool _uidPlus = false;

  ImapClient get _open =>
      _client ??
      (throw const MailServerError(MailProblem.unreachable, 'not connected'));

  @override
  Future<void> open(MailboxSetup setup) async {
    final password = setup.password;
    if (password == null || password.isEmpty) {
      throw const MailServerError(MailProblem.notSetUp, 'no password');
    }
    final client = ImapClient(
      defaultWriteTimeout: timeout,
      defaultResponseTimeout: timeout,
      onBadCertificate: trust,
    );
    _client = client;
    await _guard(
      () => client.connectToServer(
        setup.host,
        setup.port,
        isSecure: true,
        timeout: timeout,
      ),
    );
    try {
      await client.login(setup.username, password);
    } on ImapException catch (e) {
      throw MailServerError(
        MailProblem.login,
        'login refused',
        said: e.message,
      );
    } on Object catch (e) {
      throw _error(e);
    }
    await _guard(client.capability);
    _move = client.serverInfo.supportsMove;
    _uidPlus = client.serverInfo.supportsUidPlus;
  }

  @override
  Future<List<MailFolder>> folders() => _guard(() async {
    final boxes = await _open.listMailboxes(recursive: true);
    return [
      for (final box in boxes)
        MailFolder(
          box.path,
          box.pathSeparator.isEmpty ? null : box.pathSeparator,
        ),
    ];
  });

  @override
  Future<void> createFolder(String name) => _guard(() async {
    try {
      await _open.createMailbox(name);
    } on ImapException {
      // enough_mail looks for the new folder with LIST "name" "%", which
      // lists only what lies under it, so a folder made fine reads as
      // missing; it counts when the whole list holds it.
      final boxes = await _open.listMailboxes(recursive: true);
      if (!boxes.any((box) => box.path == name)) rethrow;
    }
  });

  @override
  Future<List<MailOnServer>> inbox() => _guard(() async {
    final client = _open;
    await client.selectInbox();
    final found = await client.uidSearchMessages(searchCriteria: 'UNDELETED');
    final uids = found.matchingSequence?.toList() ?? const <int>[];
    if (uids.isEmpty) return const <MailOnServer>[];
    final sizes = await client.uidFetchMessages(
      MessageSequence.fromIds(uids, isUid: true),
      '(UID RFC822.SIZE)',
    );
    final byUid = {for (final m in sizes.messages) ?m.uid: m.size ?? 0};
    return [for (final uid in uids) MailOnServer(uid, byUid[uid] ?? 0)];
  });

  @override
  Future<Uint8List> fetch(int uid) => _guard(() async {
    final fetched = await _open.uidFetchMessage(uid, 'BODY.PEEK[]');
    final message = fetched.messages.firstOrNull;
    return switch (message?.mimeData) {
      final BinaryMimeData data => data.data,
      final TextMimeData data => Uint8List.fromList(utf8.encode(data.text)),
      _ => throw MailServerError(MailProblem.server, 'no Mail $uid'),
    };
  });

  @override
  Future<void> moveTo(int uid, String folder) => _guard(() async {
    final client = _open;
    final one = MessageSequence.fromIds([uid], isUid: true);
    if (_move) {
      await client.uidMove(one, targetMailboxPath: folder);
      return;
    }
    await client.uidCopy(one, targetMailboxPath: folder);
    await client.uidMarkDeleted(one, silent: true);
    // Only this Mail: a bare EXPUNGE would take every Mail another app
    // marked deleted with it. Without UIDPLUS it stays marked, and the
    // inbox's search leaves it out.
    if (_uidPlus) await client.uidExpunge(one);
  });

  @override
  Future<void> delete(int uid) => _guard(() async {
    final client = _open;
    final one = MessageSequence.fromIds([uid], isUid: true);
    await client.uidMarkDeleted(one, silent: true);
    // Only this Mail, as [moveTo]: without UIDPLUS it stays marked, and
    // the inbox's search leaves it out.
    if (_uidPlus) await client.uidExpunge(one);
  });

  @override
  Future<void> close() async {
    final client = _client;
    _client = null;
    if (client == null) return;
    try {
      if (client.isLoggedIn) await client.logout().timeout(timeout);
    } on Object {
      // Closing never fails the fetch.
    }
    try {
      await client.disconnect();
    } on Object {
      // As above.
    }
  }

  /// [run], what it throws told as a [MailServerError].
  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on MailServerError {
      rethrow;
    } on Object catch (e) {
      throw _error(e);
    }
  }

  static MailServerError _error(Object e) => switch (e) {
    TlsException() => const MailServerError(
      MailProblem.certificate,
      'the server was not trusted',
    ),
    SocketException() || TimeoutException() => const MailServerError(
      MailProblem.unreachable,
      'the server was not reached',
    ),
    ImapException(:final message) => MailServerError(
      MailProblem.server,
      message ?? 'refused',
      said: message,
    ),
    _ => const MailServerError(MailProblem.unreachable, 'the connection broke'),
  };
}
