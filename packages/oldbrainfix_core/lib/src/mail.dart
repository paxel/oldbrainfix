import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:enough_mail/codecs.dart' show MailCodec, MimeMessage, MimePart;

import 'file_text.dart';
import 'import_formats.dart';
import 'notes.dart';
import 'person_settings.dart';
import 'places.dart';
import 'profiles.dart';
import 'shared_areas.dart';
import 'store.dart';
import 'text_boxes.dart';
import 'text_format.dart';

/// Where the mailbox's setup and the Mails taken lie in the log
/// (obf-1323, ADR 0089).
abstract final class MailKeys {
  /// On [PersonSettingKeys.entity]: the mailbox's setup without its
  /// password, JSON `{"area","host","port","username"}`, with
  /// `"protocol":"pop3"` for POP3 and `"after":"delete"` for an IMAP one
  /// that deletes what it fetched (obf-1372); null once cleared. Only
  /// what the user's own Devices wrote counts.
  static const mailbox = 'mailbox';

  /// On [PersonSettingKeys.entity]: the password, JSON
  /// `{"host","password","username"}`; it counts only for the host and
  /// username it was typed for, so a setup changed to another server
  /// never sends it there. No AI Task writes it.
  static const mailboxPassword = 'mailboxPassword';

  /// On a Note a Mail made: the Mail's key, its Message-ID without the
  /// angle brackets, or the stand-in of a Mail without one ([MailNote.key]).
  static const mailId = 'mailId';

  /// The folder of the mailbox a Mail taken moves into.
  static const folder = 'Old Brain Fix';

  /// The name of the Area the Mails are filed into, made on the first
  /// Mail taken, and the first line of a Mail without a subject.
  static const areaName = 'Mail';

  /// The port of IMAP over TLS.
  static const imapsPort = 993;

  /// The port of POP3 over TLS (obf-1372).
  static const pop3sPort = 995;
}

/// How the mailbox is reached (obf-1372): IMAP or POP3, each over TLS.
enum MailProtocol {
  imap,
  pop3;

  /// The port it has over TLS, unless the mailbox says another.
  int get port => this == imap ? MailKeys.imapsPort : MailKeys.pop3sPort;
}

/// What becomes of a Mail fetched over IMAP once its Note is stored
/// (obf-1372): moved into the folder "Old Brain Fix", or deleted. POP3
/// always deletes it.
enum MailAfterFetch { move, delete }

/// The mailbox a person forwards Mails to (obf-1323): its server, port and
/// username, the Area the Mails go into, and its password when one is
/// kept for that server and username. Its [toString] never names the
/// password.
class MailboxSetup {
  final String host;
  final int port;
  final String username;

  /// The id of the Area "Mail", chosen when the setup was first saved, so
  /// every own Device files into the same one.
  final String area;
  final String? password;

  /// IMAP or POP3 (obf-1372).
  final MailProtocol protocol;

  /// What becomes of a Mail fetched over IMAP; POP3 always deletes it.
  final MailAfterFetch afterFetch;

  const MailboxSetup({
    required this.host,
    required this.port,
    required this.username,
    required this.area,
    this.password,
    this.protocol = MailProtocol.imap,
    this.afterFetch = MailAfterFetch.move,
  });

  /// Whether a password is kept, so the mailbox can be fetched from.
  bool get hasPassword => (password ?? '').isNotEmpty;

  /// Whether a Mail fetched moves into the folder "Old Brain Fix": only
  /// over IMAP set to move; else it is deleted.
  bool get moves =>
      protocol == MailProtocol.imap && afterFetch == MailAfterFetch.move;

  @override
  String toString() =>
      'MailboxSetup(${protocol.name} $username@$host:$port, $area, '
      '${moves ? 'move' : 'delete'}, '
      '${hasPassword ? 'password kept' : 'no password'})';
}

/// A file a Mail holds that is no photo: its name as the Mail gives it,
/// empty for none, its media type in lower case, and its bytes.
class MailFile {
  final String name;
  final String mediaType;
  final Uint8List bytes;

  const MailFile(this.name, this.mediaType, this.bytes);
}

/// A Mail read into what its Note holds (obf-1323, ADR 0089), the same in
/// both cores (`mail.rs`).
class MailNote {
  /// The Message-ID without its angle brackets, or, for a Mail without
  /// one, the SHA-256 of its bytes in lower case hex.
  final String key;

  /// The subject on one line; empty for none.
  final String subject;

  /// The sender on one line, `Name <address>`, the address alone, or
  /// empty for none.
  final String from;

  /// When the Mail was sent, in UTC; null when it does not say.
  final DateTime? date;

  /// [TextFormats.markdown] for a Mail of HTML, else [TextFormats.plain].
  final String format;

  /// The HTML read into formatted text, else the plain text.
  final String body;

  /// Whether [body] was cut at [maxBodyChars]; the whole Mail is then one
  /// of [files], as `mail.eml`.
  final bool cut;

  /// The pictures, as photos take them.
  final List<Uint8List> photos;

  /// Every other part that is no text of the body.
  final List<MailFile> files;

  const MailNote({
    required this.key,
    required this.subject,
    required this.from,
    required this.date,
    required this.format,
    required this.body,
    required this.cut,
    required this.photos,
    required this.files,
  });

  /// The most characters of a body kept: well below a Note's text of
  /// 256 KiB as stored, escaped once more in a Backup.
  static const maxBodyChars = 50000;

  /// The longest Message-ID kept as a key; a longer one is replaced by
  /// the stand-in, as a missing one is.
  static const maxKeyChars = 255;

  /// The first line: the subject, or [MailKeys.areaName] for none.
  String get title => subject.isEmpty ? MailKeys.areaName : subject;

  /// The Note's text: the title, a line "From: …" when the Mail names a
  /// sender, then a blank line and the body; in a formatted text the
  /// title is a heading and both lines read as written.
  String get text {
    final markdown = format == TextFormats.markdown;
    return [
      markdown ? '# ${TextFormats.literal(format, title)}' : title,
      if (from.isNotEmpty) TextFormats.literal(format, 'From: $from'),
      if (body.isNotEmpty) ...['', body],
    ].join('\n');
  }

  /// The Mail of [raw], as fetched; null when it does not read as one.
  static MailNote? read(Uint8List raw) {
    final bytes = mailLines(raw);
    if (bytes.isEmpty) return null;
    final MimeMessage message;
    try {
      message = MimeMessage.parseFromData(bytes);
    } on Object {
      return null;
    }
    final leaves = _Leaves();
    _walk(message, false, 0, leaves);
    var key = _messageKey(message.getHeaderValue('message-id'));
    if (key == null || key.runes.length > maxKeyChars) {
      key = sha256.convert(bytes).toString();
    }
    final String format;
    var body = '';
    if (leaves.html.isNotEmpty) {
      format = TextFormats.markdown;
      body = ImportFormats.read(
        ImportFormat.html,
        _lineFeeds(leaves.html.join('\n')),
      ).text;
    } else {
      format = TextFormats.plain;
      body = FileTexts.tidy(leaves.plain.join('\n\n'));
    }
    final runes = body.runes.toList();
    final cut = runes.length > maxBodyChars;
    if (cut) {
      final kept = runes.sublist(0, maxBodyChars);
      final end = kept.lastIndexOf(0x0a);
      body = String.fromCharCodes(end > 0 ? kept.sublist(0, end) : kept);
    }
    return MailNote(
      key: key,
      subject: _oneLine(_decoded(message.getHeaderValue('subject'))),
      from: _from(message),
      date: _date(message),
      format: format,
      body: body,
      cut: cut,
      photos: leaves.photos,
      files: [
        ...leaves.files,
        if (cut) MailFile('mail.eml', 'message/rfc822', bytes),
      ],
    );
  }

  /// The parts of [part], depth first in their order: the texts of the
  /// body, the pictures, and every other file.
  static void _walk(MimePart part, bool inMultipart, int depth, _Leaves into) {
    final type = _mediaType(part.getHeaderValue('content-type'));
    if (type.startsWith('multipart/')) {
      if (depth >= _maxDepth) return;
      for (final child in part.parts ?? const <MimePart>[]) {
        _walk(child, true, depth + 1, into);
      }
      return;
    }
    final attached =
        _mediaType(part.getHeaderValue('content-disposition')) == 'attachment';
    String name;
    try {
      name = part.decodeFileName() ?? '';
    } on Object {
      name = '';
    }
    final body = !attached && name.isEmpty;
    if (body && (type == 'text/html' || type == 'text/plain')) {
      String? text;
      try {
        text = part.decodeContentText();
      } on Object {
        text = null;
      }
      text ??= utf8.decode(_bytes(part, inMultipart), allowMalformed: true);
      (type == 'text/html' ? into.html : into.plain).add(text);
      return;
    }
    final bytes = _bytes(part, inMultipart);
    if (_photoTypes.contains(type)) {
      if (bytes.isNotEmpty) into.photos.add(bytes);
      return;
    }
    into.files.add(MailFile(name, type, bytes));
  }

  /// The transfer-decoded bytes of [part]. In a multipart the line break
  /// before the next delimiter is the delimiter's (RFC 2046), one and no
  /// more: a calendar file that ends in one of its own keeps it. This
  /// reader takes it off for the encodings it knows, base64 ignores it,
  /// and for any other it is taken off here.
  static Uint8List _bytes(MimePart part, bool inMultipart) {
    Uint8List bytes;
    try {
      bytes = part.decodeContentBinary() ?? Uint8List(0);
    } on Object {
      bytes = Uint8List(0);
    }
    final known = const {
      null,
      '7bit',
      '8bit',
      'binary',
      'quoted-printable',
      'base64',
    }.contains(part.getHeaderValue('content-transfer-encoding')?.toLowerCase());
    final n = bytes.length;
    if (inMultipart &&
        !known &&
        n >= 2 &&
        bytes[n - 2] == 0x0d &&
        bytes[n - 1] == 0x0a) {
      return Uint8List.sublistView(bytes, 0, n - 2);
    }
    return bytes;
  }

  static String _from(MimeMessage message) {
    try {
      final first = message.from?.firstOrNull;
      if (first == null) return '';
      final name = _oneLine(first.personalName ?? '');
      final address = _oneLine(first.email);
      if (name.isEmpty || name == address) return address;
      return address.isEmpty ? name : '$name <$address>';
    } on Object {
      return '';
    }
  }

  static DateTime? _date(MimeMessage message) {
    try {
      return message.decodeDate()?.toUtc();
    } on Object {
      return null;
    }
  }
}

/// The parts of a Mail as [MailNote.read] sorts them.
class _Leaves {
  final html = <String>[];
  final plain = <String>[];
  final photos = <Uint8List>[];
  final files = <MailFile>[];
}

/// The deepest multipart read.
const _maxDepth = 16;

/// The pictures a Mail's photos are made of; any other image is a file.
const _photoTypes = {
  'image/jpeg',
  'image/jpg',
  'image/png',
  'image/gif',
  'image/webp',
};

/// [raw] with every line ending CRLF, as a Mail's are on the wire: a
/// lone LF or CR becomes CRLF, so both cores read a Mail saved with
/// another line ending alike, and its stand-in key is the same.
Uint8List mailLines(Uint8List raw) {
  var bare = false;
  for (var i = 0; i < raw.length; i++) {
    final c = raw[i];
    if (c == 0x0a && (i == 0 || raw[i - 1] != 0x0d)) bare = true;
    if (c == 0x0d && (i + 1 >= raw.length || raw[i + 1] != 0x0a)) bare = true;
    if (bare) break;
  }
  if (!bare) return raw;
  final out = BytesBuilder(copy: false);
  for (var i = 0; i < raw.length; i++) {
    final c = raw[i];
    if (c == 0x0d) {
      out.add(const [0x0d, 0x0a]);
      if (i + 1 < raw.length && raw[i + 1] == 0x0a) i++;
    } else if (c == 0x0a) {
      out.add(const [0x0d, 0x0a]);
    } else {
      out.addByte(c);
    }
  }
  return out.toBytes();
}

/// [text] with its line breaks as `\n`.
String _lineFeeds(String text) =>
    text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

/// [value] with its RFC 2047 encoded words decoded; as it is when they do
/// not read.
String _decoded(String? value) {
  if (value == null) return '';
  try {
    return MailCodec.decodeHeader(value) ?? '';
  } on Object {
    return value;
  }
}

/// [text] on one line: every run of blanks and control characters, line
/// breaks and line or paragraph separators one space, none at the ends.
String _oneLine(String text) {
  final out = StringBuffer();
  var space = false;
  for (final c in text.runes) {
    if (_blank(c)) {
      space = out.isNotEmpty;
      continue;
    }
    if (space) out.write(' ');
    space = false;
    out.writeCharCode(c);
  }
  return out.toString();
}

bool _blank(int c) =>
    c <= 0x20 ||
    c == 0x7f ||
    (c >= 0x80 && c <= 0xa0) ||
    c == 0x2028 ||
    c == 0x2029 ||
    c == 0xfeff;

/// The media type of a Content-Type or Content-Disposition [value]: what
/// stands before its first `;`, trimmed, in lower case ASCII;
/// `text/plain` for none.
String _mediaType(String? value) {
  final type = _asciiLower((value ?? '').split(';').first.trim());
  return type.isEmpty ? 'text/plain' : type;
}

String _asciiLower(String text) => String.fromCharCodes([
  for (final c in text.codeUnits) c >= 0x41 && c <= 0x5a ? c + 0x20 : c,
]);

/// The key of a Message-ID header [value]: without blanks and control
/// characters, what stands between its first `<` and the `>` after it,
/// or all of it without one; null when nothing is left.
String? _messageKey(String? value) {
  if (value == null) return null;
  final kept = String.fromCharCodes([
    for (final c in value.runes)
      if (c > 0x20 && c != 0x7f) c,
  ]);
  var key = kept;
  final open = kept.indexOf('<');
  if (open >= 0) {
    final close = kept.indexOf('>', open + 1);
    key = kept.substring(open + 1, close < 0 ? kept.length : close);
  }
  return key.isEmpty ? null : key;
}

/// What became of a Mail taken.
enum MailTakeResult {
  /// It is a Note now.
  taken,

  /// One of the user's own Devices took it before: nothing was written.
  held,

  /// It does not read as a Mail: nothing was written.
  unreadable,
}

/// A Mail taken: what became of it and its Note's id, none for one that
/// does not read.
class MailTaken {
  final MailTakeResult result;
  final String? noteId;

  const MailTaken(this.result, this.noteId);
}

/// The mailbox of the person and the Mails taken from it (obf-1323, ADR
/// 0089).
class Mail {
  final Store store;

  Mail(this.store);

  /// The mailbox set up, as the user's own Devices wrote it; null when
  /// none is, or it does not read. Its password counts only when it was
  /// kept for the same host and username.
  MailboxSetup? get setup {
    final own = <String, bool>{};
    final value = store.currentByOwn(
      PersonSettingKeys.entity,
      MailKeys.mailbox,
      own,
    );
    final json = _object(value);
    if (json == null) return null;
    final (host, port, username, area) = (
      json['host'],
      json['port'],
      json['username'],
      json['area'],
    );
    final how = _how(json);
    if (host is! String ||
        port is! int ||
        username is! String ||
        area is! String ||
        how == null ||
        _refused(host, port, username) != null ||
        !area.startsWith('area:')) {
      return null;
    }
    final kept = _object(
      store.currentByOwn(
        PersonSettingKeys.entity,
        MailKeys.mailboxPassword,
        own,
      ),
    );
    final password = kept?['password'];
    return MailboxSetup(
      host: host,
      port: port,
      username: username,
      area: area,
      password:
          password is String &&
              kept?['host'] == host &&
              kept?['username'] == username
          ? password
          : null,
      protocol: how.$1,
      afterFetch: how.$2,
    );
  }

  /// Sets the mailbox up for all of the user's own Devices: [host] and
  /// [username] with their blanks at the ends trimmed, [port] from 1 to
  /// 65535. A [password] given is kept for that host and username; none
  /// keeps the one there, which counts only while the host and username
  /// stay. [protocol] and [afterFetch] none keep what the setup has, IMAP
  /// moving for a first one (obf-1372). The Area keeps its id; the first
  /// setup chooses one. What is there already writes nothing. Throws
  /// [ArgumentError] for an empty host or username, a host with blanks, a
  /// port out of range, or a line break in any of them or the password.
  MailboxSetup setUp({
    required String host,
    int port = MailKeys.imapsPort,
    required String username,
    String? password,
    MailProtocol? protocol,
    MailAfterFetch? afterFetch,
  }) {
    final h = host.trim();
    final u = username.trim();
    final refused = _refused(h, port, u);
    if (refused != null) throw ArgumentError(refused);
    if (password != null &&
        (password.contains('\n') || password.contains('\r'))) {
      throw ArgumentError('a password holds no line break');
    }
    final had = setup;
    // The password kept counts on while the host and username stay.
    final keptPassword =
        password ??
        (had != null && had.host == h && had.username == u
            ? had.password
            : null);
    final area = had?.area ?? 'area:${Store.newId()}';
    final how = protocol ?? had?.protocol ?? MailProtocol.imap;
    final after = afterFetch ?? had?.afterFetch ?? MailAfterFetch.move;
    final value = mailboxValue(
      host: h,
      port: port,
      username: u,
      area: area,
      protocol: how,
      afterFetch: after,
    );
    store.batch(() {
      if (store.currentByOwn(PersonSettingKeys.entity, MailKeys.mailbox) !=
          value) {
        store.append(PersonSettingKeys.entity, MailKeys.mailbox, value);
      }
      if (password != null) {
        final kept = jsonEncode({
          'host': h,
          'password': password,
          'username': u,
        });
        if (store.currentByOwn(
              PersonSettingKeys.entity,
              MailKeys.mailboxPassword,
            ) !=
            kept) {
          store.append(
            PersonSettingKeys.entity,
            MailKeys.mailboxPassword,
            kept,
          );
        }
      }
    });
    // Built, not read back, as the desktop core's, whose AI Task drafts
    // what is not in the log yet.
    return MailboxSetup(
      host: h,
      port: port,
      username: u,
      area: area,
      password: keptPassword,
      protocol: how,
      afterFetch: after,
    );
  }

  /// Whether an AI Task may write [value] into [field] of [entity] (ADR
  /// 0089, ADR 0026, obf-1355), as the desktop core's `ai_may_write`:
  /// only the mailbox's setup, never its password, as a setup that reads,
  /// filing into the Area the setup has, or for a first setup into an id
  /// nothing has yet, so no Mail is ever filed into a Shared Area by a
  /// draft.
  bool aiMayWrite(String entity, String field, String? value) {
    if (entity != PersonSettingKeys.entity || field != MailKeys.mailbox) {
      return false;
    }
    final json = _object(value);
    if (json == null) return false;
    final (host, port, username, area) = (
      json['host'],
      json['port'],
      json['username'],
      json['area'],
    );
    if (host is! String ||
        port is! int ||
        username is! String ||
        area is! String ||
        _how(json) == null ||
        _refused(host, port, username) != null ||
        !area.startsWith('area:')) {
      return false;
    }
    return switch (setup) {
      final held? => held.area == area,
      null => store.loggedHistory(area).isEmpty,
    };
  }

  /// No mailbox any more on the user's own Devices, its password gone
  /// too; the Area "Mail" and its Notes stay. Nothing when none is set.
  void clear() {
    store.batch(() {
      for (final field in [MailKeys.mailbox, MailKeys.mailboxPassword]) {
        if (store.currentByOwn(PersonSettingKeys.entity, field) != null) {
          store.append(PersonSettingKeys.entity, field, null);
        }
      }
    });
  }

  /// The value of [MailKeys.mailbox] for a setup, its keys sorted: the
  /// protocol only for POP3, and what follows a fetch only for an IMAP
  /// one that deletes, so a setup of before reads the same (obf-1372).
  static String mailboxValue({
    required String host,
    required int port,
    required String username,
    required String area,
    MailProtocol protocol = MailProtocol.imap,
    MailAfterFetch afterFetch = MailAfterFetch.move,
  }) => jsonEncode({
    if (protocol == MailProtocol.imap && afterFetch == MailAfterFetch.delete)
      'after': 'delete',
    'area': area,
    'host': host,
    'port': port,
    if (protocol == MailProtocol.pop3) 'protocol': 'pop3',
    'username': username,
  });

  /// The protocol and what follows a fetch [json] names: IMAP moving
  /// where it names none; null for a value neither core writes.
  static (MailProtocol, MailAfterFetch)? _how(Map<String, Object?> json) {
    final protocol = switch (json['protocol']) {
      null || 'imap' => MailProtocol.imap,
      'pop3' => MailProtocol.pop3,
      _ => null,
    };
    final after = switch (json['after']) {
      null || 'move' => MailAfterFetch.move,
      'delete' => MailAfterFetch.delete,
      _ => null,
    };
    if (protocol == null || after == null) return null;
    return (protocol, after);
  }

  /// The id of the Note a Mail of [key] makes when filed into [area]: the
  /// same on every own Device, so two that take it before they meet
  /// write one Note, and no other person's, whose Area has another id.
  static String noteIdOf(String area, String key) =>
      'note:mail-${sha256.convert(utf8.encode('$area\n$key')).toString().substring(0, 32)}';

  /// Whether this Device may file a Mail into the Area of the setup: it
  /// is not there yet, or this Device may write in it.
  bool get mayFile {
    final area = setup?.area;
    if (area == null) return false;
    return Places(store).areaById(area) == null || store.mayWriteIn(area);
  }

  /// Takes the Mail of [raw] (ADR 0089): a Note in the Area "Mail", made
  /// with the first one, dated when the Mail was sent (now when it does
  /// not say, says a time at or before 1970 or one to come), with its
  /// pictures as photos and its other files attached, not Nudged and
  /// marked with its key ([MailKeys.mailId]). A Mail one of the user's
  /// own Devices took before, its Note in the trash or purged since too,
  /// is [MailTakeResult.held] and writes nothing. Throws [StateError]
  /// when no mailbox is set up or this Device may not write in its Area.
  MailTaken take(Uint8List raw) {
    final setup = this.setup;
    if (setup == null) throw StateError('no mailbox is set up');
    final note = MailNote.read(raw);
    if (note == null) return const MailTaken(MailTakeResult.unreadable, null);
    final id = noteIdOf(setup.area, note.key);
    if (_made(id)) return MailTaken(MailTakeResult.held, id);
    if (!mayFile) {
      throw StateError('no role in the Shared Area of ${setup.area}');
    }
    final now = store.clock().toUtc();
    final at = _captured(note.date, now);
    // The bytes are kept before the log names them, each file once.
    final photos = <String>[];
    for (final bytes in note.photos) {
      final hash = store.putPhoto(bytes);
      if (!photos.contains(hash)) photos.add(hash);
    }
    final files = <Attachment>[];
    for (final file in note.files) {
      final kept = _keepFile(file);
      if (files.every((f) => f.hash != kept.hash)) files.add(kept);
    }
    store.batch(() {
      final area = _area(setup.area, now);
      store.append(id, NoteKeys.type, NoteKeys.typeNote, date: at);
      store.append(id, NoteKeys.captured, at.toIso8601String(), date: at);
      final boxed = TextBoxes.convert(
        note.text,
        format: note.format,
        newId: Store.newId,
      );
      store.append(
        id,
        NoteKeys.text,
        StoredText.of(note.format, boxed).encode(),
        date: at,
      );
      store.append(id, NoteKeys.place, area, date: at);
      store.append(id, MailKeys.mailId, note.key, date: at);
      for (final hash in photos) {
        store.append(id, NoteKeys.photo(hash), NoteKeys.photoAdded, date: at);
      }
      for (final file in files) {
        store.append(id, NoteKeys.file(file.hash), file.value, date: at);
      }
    });
    return MailTaken(MailTakeResult.taken, id);
  }

  /// Whether one of the user's own Devices ever wrote the Note [id]: in
  /// the trash or purged, it counts as taken. What another person's
  /// Device wrote under the id counts for nothing.
  bool _made(String id) {
    final own = <String, bool>{};
    for (final e in store.loggedHistory(id)) {
      if (own.putIfAbsent(e.device, () => store.writtenByOwn(e.device))) {
        return true;
      }
    }
    return false;
  }

  /// The Area "Mail" [id]: made now under the first free name when it
  /// never was, and made again with its name when the user deleted it,
  /// so no Mail is ever Unsorted.
  String _area(String id, DateTime now) {
    final places = Places(store);
    if (places.areaById(id) != null) return id;
    final never = store.loggedHistory(id).isEmpty;
    store.append(id, PlaceKeys.type, PlaceKeys.typeArea, date: now);
    if (never) {
      final free = places.freeAreaName(MailKeys.areaName);
      store.append(id, PlaceKeys.name, free, date: now);
    }
    return id;
  }

  /// Keeps the bytes of [file] and gives what its field holds, as
  /// [Notes.attachFile] does.
  Attachment _keepFile(MailFile file) {
    final hash = store.putFile(file.bytes);
    final name = cleanName(file.name);
    final named = cleanType(file.mediaType);
    final mediaType = named == unknownType
        ? FileTexts.mediaTypeOf(name)
        : named;
    final size = file.bytes.length;
    return Attachment(
      hash: hash,
      name: name,
      mediaType: mediaType,
      size: size,
      computer: FileTexts.computerReads(
        FileTexts.kindOf(name, mediaType),
        size,
        null,
      ),
    );
  }

  static final _epoch = DateTime.utc(1970);

  /// When a Mail of [date] is captured: then, or [now] when it does not
  /// say, says a time at or before 1970 or one to come.
  static DateTime _captured(DateTime? date, DateTime now) {
    if (date == null || !date.isAfter(_epoch) || date.isAfter(now)) {
      return now;
    }
    return date.toUtc();
  }

  static Map<String, Object?>? _object(String? value) {
    if (value == null) return null;
    try {
      final json = jsonDecode(value);
      return json is Map<String, Object?> ? json : null;
    } on FormatException {
      return null;
    }
  }

  /// What is wrong with a setup of [host], [port] and [username], trimmed
  /// already; null when nothing is.
  static String? _refused(String host, int port, String username) {
    if (host.isEmpty) return 'a host is needed';
    if (host.runes.any((c) => c <= 0x20 || c == 0x7f)) {
      return 'a host holds no blanks';
    }
    if (port < 1 || port > 65535) return 'a port from 1 to 65535';
    if (username.isEmpty) return 'a username is needed';
    if (username.contains('\n') || username.contains('\r')) {
      return 'a username holds no line break';
    }
    return null;
  }
}

/// A folder of the mailbox as the server lists it: its whole name and
/// the character between its levels, none for a flat one.
class MailFolder {
  final String name;
  final String? delimiter;

  const MailFolder(this.name, this.delimiter);
}

/// A Mail in the inbox: its UID and its size in bytes as the server
/// tells it.
class MailOnServer {
  final int uid;
  final int size;

  const MailOnServer(this.uid, this.size);
}

/// Why a fetch did not run or ended early.
enum MailProblem {
  /// No mailbox is set up, or no password is kept for it.
  notSetUp,

  /// This Device may not write in the Area "Mail", a Shared Area.
  area,

  /// The server was not reached, or the connection broke.
  unreachable,

  /// The server's certificate was not one to trust.
  certificate,

  /// The server refused the username and password.
  login,

  /// The server refused or did not understand a command.
  server,
}

/// What a [MailServer] could not do; its [message] never holds the
/// password.
class MailServerError implements Exception {
  final MailProblem problem;
  final String message;

  /// The server's own answer when it refused (obf-1399), as it sent it;
  /// null when it said nothing or the failure was not its refusal.
  final String? said;

  const MailServerError(this.problem, this.message, {this.said});

  @override
  String toString() => 'MailServerError(${problem.name}: $message)';
}

/// The longest answer of a server the apps show (obf-1399).
const mailSaidLength = 200;

/// The answer [raw] of a server for the person to read (obf-1399): one
/// line without control characters, at most [mailSaidLength] characters
/// long; null when nothing is left, or when it holds [password].
String? mailServerSaid(String? raw, {String? password}) {
  if (raw == null) return null;
  final line = raw
      .replaceAll(RegExp(r'[\x00-\x1f\x7f]+'), ' ')
      .replaceAll(RegExp(' +'), ' ')
      .trim();
  if (line.isEmpty) return null;
  if (password != null && password.isNotEmpty && line.contains(password)) {
    return null;
  }
  final runes = line.runes.toList();
  if (runes.length <= mailSaidLength) return line;
  return '${String.fromCharCodes(runes.take(mailSaidLength - 1))}…';
}

/// A mailbox on a server, as [fetchMail] uses it (ADR 0089): IMAP or POP3
/// in the apps ([TlsMailServer]), a fake in tests. Every call but [close]
/// may throw [MailServerError].
abstract class MailServer {
  /// Connects to the server of [setup] and logs in.
  Future<void> open(MailboxSetup setup);

  /// Every folder of the mailbox.
  Future<List<MailFolder>> folders();

  /// Makes the folder [name].
  Future<void> createFolder(String name);

  /// The Mails of the inbox not marked deleted, with their sizes.
  Future<List<MailOnServer>> inbox();

  /// The bytes of the inbox's Mail [uid], without marking it read.
  Future<Uint8List> fetch(int uid);

  /// Moves the inbox's Mail [uid] into [folder]: by MOVE where the server
  /// has it, else a copy and the Mail marked deleted, expunged by its UID
  /// alone where the server can, never the whole inbox.
  Future<void> moveTo(int uid, String folder);

  /// Deletes the inbox's Mail [uid] alone (obf-1372): over IMAP it is
  /// marked deleted and expunged by its UID where the server can; over
  /// POP3 it goes when the session ends with [close].
  Future<void> delete(int uid);

  /// Logs out and closes the connection; never throws.
  Future<void> close();
}

/// The folder Mails taken move into, as [folders] lists it: "Old Brain
/// Fix" at the top or right under the inbox; null when there is none.
String? mailFolderIn(List<MailFolder> folders) {
  for (final f in folders) {
    if (f.name == MailKeys.folder) return f.name;
    final d = f.delimiter;
    if (d != null && d.isNotEmpty) {
      final prefix = 'INBOX$d';
      if (f.name.length == prefix.length + MailKeys.folder.length &&
          _asciiLower(f.name.substring(0, prefix.length)) ==
              _asciiLower(prefix) &&
          f.name.endsWith(MailKeys.folder)) {
        return f.name;
      }
    }
  }
  return null;
}

/// The names to make the folder under, in the order tried: right under
/// the inbox first when every other folder [folders] lists lies there, as
/// on servers whose folders all are the inbox's, else at the top first.
List<String> mailFolderNames(List<MailFolder> folders) {
  String? delimiter;
  for (final f in folders) {
    if (_asciiLower(f.name) == 'inbox') delimiter = f.delimiter;
  }
  delimiter ??= folders
      .map((f) => f.delimiter)
      .firstWhere((d) => d != null && d.isNotEmpty, orElse: () => null);
  if (delimiter == null || delimiter.isEmpty) return [MailKeys.folder];
  final prefix = _asciiLower('INBOX$delimiter');
  final others = [
    for (final f in folders)
      if (_asciiLower(f.name) != 'inbox') f.name,
  ];
  final under = 'INBOX$delimiter${MailKeys.folder}';
  final inside =
      others.isNotEmpty &&
      others.every((n) => _asciiLower(n).startsWith(prefix));
  return inside ? [under, MailKeys.folder] : [MailKeys.folder, under];
}

/// How far a fetch is: [done] of the [of] Mails it fetches are taken or
/// held, told before the first and after each.
typedef MailProgress = void Function(int done, int of);

/// What a fetch did, for the apps to show.
class MailFetchSummary {
  /// Mails made Notes.
  final int taken;

  /// Mails one of the user's own Devices took before, moved all the same.
  final int held;

  /// Mails larger than the run takes, left in the inbox.
  final int tooLarge;

  /// Mails that did not read, left in the inbox.
  final int failed;

  /// Mails left in the inbox for the next fetch: beyond the run's count,
  /// or after it was stopped or ran out of time.
  final int left;

  /// The Area "Mail"; null when no mailbox is set up.
  final String? areaId;

  /// Why the fetch did not run or ended early; null when it ran through.
  final MailProblem? problem;

  /// What the server answered when it refused the login or a command
  /// (obf-1399), by [mailServerSaid]; null otherwise.
  final String? said;

  /// Whether it was stopped, or its time ran out, before every Mail.
  final bool stopped;

  const MailFetchSummary({
    this.taken = 0,
    this.held = 0,
    this.tooLarge = 0,
    this.failed = 0,
    this.left = 0,
    this.areaId,
    this.problem,
    this.said,
    this.stopped = false,
  });
}

/// Fetches the Mails of the person's mailbox into Notes (obf-1323, ADR
/// 0089): opens [server] with the setup, makes the folder "Old Brain Fix"
/// when there is none and Mails move there, then takes the inbox's
/// Mails, oldest first, at most [maxMails] of them; each Note is written
/// before its Mail moves into that folder, or is deleted where the setup
/// says so or it is POP3 (obf-1372), and a Mail held already goes too. A Mail of more
/// than [maxBytes] is not fetched and stays, as does one that does not
/// read. [stop] is asked, and [deadline] read against the store's clock,
/// before each Mail; [progress] hears how far it is. A problem of the
/// server ends the run with what is done kept; it is never thrown.
Future<MailFetchSummary> fetchMail(
  Store store,
  MailServer server, {
  int maxMails = 50,
  int maxBytes = 25 << 20,
  DateTime? deadline,
  Stopping? stop,
  MailProgress? progress,
}) async {
  final mail = Mail(store);
  final setup = mail.setup;
  if (setup == null || !setup.hasPassword) {
    return MailFetchSummary(areaId: setup?.area, problem: MailProblem.notSetUp);
  }
  if (!mail.mayFile) {
    return MailFetchSummary(areaId: setup.area, problem: MailProblem.area);
  }
  var taken = 0, held = 0, tooLarge = 0, failed = 0, left = 0;
  var stopped = false;
  MailProblem? problem;
  String? said;
  try {
    await server.open(setup);
    final listed = setup.moves ? await server.folders() : <MailFolder>[];
    var folder = mailFolderIn(listed);
    if (setup.moves && folder == null) {
      MailServerError? refused;
      for (final name in mailFolderNames(listed)) {
        try {
          await server.createFolder(name);
          folder = name;
          break;
        } on MailServerError catch (e) {
          refused = e;
        }
      }
      if (folder == null) {
        throw refused ??
            const MailServerError(MailProblem.server, 'no folder made');
      }
    }
    final inbox = [...await server.inbox()]
      ..sort((a, b) => a.uid.compareTo(b.uid));
    final fitting = [
      for (final m in inbox)
        if (m.size <= maxBytes) m,
    ];
    tooLarge = inbox.length - fitting.length;
    final run = fitting.take(maxMails).toList();
    left = fitting.length - run.length;
    progress?.call(0, run.length);
    for (final (i, m) in run.indexed) {
      if ((stop?.call() ?? false) ||
          (deadline != null && !store.clock().isBefore(deadline))) {
        stopped = true;
        left += run.length - i;
        break;
      }
      final raw = await server.fetch(m.uid);
      if (raw.length > maxBytes) {
        tooLarge++;
      } else {
        final done = mail.take(raw);
        switch (done.result) {
          case MailTakeResult.taken:
            taken++;
          case MailTakeResult.held:
            held++;
          case MailTakeResult.unreadable:
            failed++;
        }
        if (done.result != MailTakeResult.unreadable) {
          if (folder != null) {
            await server.moveTo(m.uid, folder);
          } else {
            await server.delete(m.uid);
          }
        }
      }
      progress?.call(i + 1, run.length);
    }
  } on MailServerError catch (e) {
    problem = e.problem;
    if (problem == MailProblem.login || problem == MailProblem.server) {
      said = mailServerSaid(e.said, password: setup.password);
    }
  } finally {
    await server.close();
  }
  return MailFetchSummary(
    taken: taken,
    held: held,
    tooLarge: tooLarge,
    failed: failed,
    left: left,
    areaId: setup.area,
    problem: problem,
    said: said,
    stopped: stopped,
  );
}
