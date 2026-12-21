import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// A Mail of [subject] with the Message-ID [id], each line ending CRLF.
Uint8List fakeMail(String id, String subject) => Uint8List.fromList(
  utf8.encode(
    '${['From: Ben Example <ben@example.org>', 'To: anna@example.org', 'Subject: $subject', 'Date: Mon, 15 Dec 2025 09:30:00 +0100', 'Message-ID: <$id>', 'Content-Type: text/plain; charset=utf-8', '', 'See you at nine.'].join('\r\n')}\r\n',
  ),
);

/// A mailbox in memory for the app's fetches (obf-1323): its inbox
/// [mails] by UID, what it refuses at the login ([refuse]), a [gate]
/// the login waits for, and what it was asked.
class FakeMailServer implements MailServer {
  final Map<int, Uint8List> mails;

  /// The problem the login throws; none logs in.
  MailProblem? refuse;

  /// What the login waits for, where set.
  Completer<void>? gate;

  /// How often it was opened, and with which password last.
  var opened = 0;
  String? password;

  /// The UIDs moved into the folder, in order.
  final moved = <int>[];
  final _folders = <MailFolder>[const MailFolder('INBOX', '/')];

  FakeMailServer([Map<int, Uint8List>? mails]) : mails = mails ?? {};

  @override
  Future<void> open(MailboxSetup setup) async {
    opened++;
    password = setup.password;
    await gate?.future;
    if (refuse case final problem?) {
      throw MailServerError(problem, 'refused');
    }
  }

  @override
  Future<List<MailFolder>> folders() async => [..._folders];

  @override
  Future<void> createFolder(String name) async =>
      _folders.add(MailFolder(name, '/'));

  @override
  Future<List<MailOnServer>> inbox() async => [
    for (final e in mails.entries) MailOnServer(e.key, e.value.length),
  ];

  @override
  Future<Uint8List> fetch(int uid) async =>
      mails[uid] ?? (throw const MailServerError(MailProblem.server, 'none'));

  @override
  Future<void> moveTo(int uid, String folder) async {
    moved.add(uid);
    mails.remove(uid);
  }

  @override
  Future<void> delete(int uid) async {
    moved.add(uid);
    mails.remove(uid);
  }

  @override
  Future<void> close() async {}
}
