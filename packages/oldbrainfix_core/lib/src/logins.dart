import 'dart:math';

import 'checklists.dart';
import 'findings.dart';
import 'hidden_from_ai.dart';
import 'locks.dart';
import 'markdown.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'one_time_codes.dart';
import 'places.dart';
import 'sessions.dart';
import 'shared_areas.dart';
import 'store.dart';
import 'tallies.dart';
import 'text_format.dart';

/// Field keys of a Login (obf-1195, ADR 0064): its kind lies in the
/// Note's `kind` as a list's does, `login:<making id>`, and its fields on
/// the entity of its Note, each going by latest wins on its own.
abstract final class LoginKeys {
  /// The kind's name in the Note's `kind` ([ChecklistKeys.kind]).
  static const login = 'login';

  /// The value of the Note's `kind` for a Login of the making [making].
  static String kindOf(String making) => '$login:$making';

  /// The username, as typed; null for none.
  static const username = 'login:username';

  /// The password, as typed; null for none.
  static const password = 'login:password';

  /// The addresses, one a line: web addresses and domains as typed, an
  /// Android app as [appScheme] and its package; null for none.
  static const addresses = 'login:addresses';

  /// The one-time code's secret as its `otpauth://` link (obf-1196);
  /// null for none.
  static const oneTimeCode = 'login:otp';

  /// A passkey (obf-1198), under its credential's id: its value is the
  /// passkey as obf-1198 writes it, null once removed.
  static const passkeyPrefix = 'login:passkey@';

  static String passkey(String id) => '$passkeyPrefix$id';

  /// What an Android app's address starts with, before its package.
  static const appScheme = 'androidapp://';

  /// The fields a Login takes from its text and gives back to it.
  static const fromText = [username, password, addresses, oneTimeCode];
}

/// A Login as its Note holds it (obf-1195): its name and description are
/// the Note's text ([NoteKinds.name], [NoteKinds.description]).
class Login {
  /// The Note that is the Login.
  final String noteId;
  final String? username;
  final String? password;

  /// Its addresses in their order: web addresses and domains, and apps
  /// as [LoginKeys.appScheme] and their package.
  final List<String> addresses;

  /// The `otpauth://` link of its one-time code; null for none.
  final String? oneTimeCode;

  /// The ids of its passkeys, sorted.
  final List<String> passkeys;

  const Login({
    required this.noteId,
    this.username,
    this.password,
    this.addresses = const [],
    this.oneTimeCode,
    this.passkeys = const [],
  });
}

/// What a Login made of a text holds ([loginOfText]): its name, its
/// description and the fields its lines filled.
class LoginOfText {
  final String name;
  final String description;
  final String? username;
  final String? password;
  final List<String> addresses;
  final String? oneTimeCode;

  const LoginOfText({
    required this.name,
    required this.description,
    this.username,
    this.password,
    this.addresses = const [],
    this.oneTimeCode,
  });

  /// The text of a Note of a kind: [name] and [description].
  String get text => NoteKinds.join(name, description);
}

/// The labels of a line that fills a field, in lower case, by the field.
const _labels = {
  'user': LoginKeys.username,
  'username': LoginKeys.username,
  'login': LoginKeys.username,
  'email': LoginKeys.username,
  'e-mail': LoginKeys.username,
  'benutzer': LoginKeys.username,
  'benutzername': LoginKeys.username,
  'pass': LoginKeys.password,
  'password': LoginKeys.password,
  'pw': LoginKeys.password,
  'pwd': LoginKeys.password,
  'passwort': LoginKeys.password,
  'kennwort': LoginKeys.password,
  'otp': LoginKeys.oneTimeCode,
  'totp': LoginKeys.oneTimeCode,
  'url': LoginKeys.addresses,
  'web': LoginKeys.addresses,
  'website': LoginKeys.addresses,
  'site': LoginKeys.addresses,
  'app': _app,
};

/// The label of an app's address: its value is a package.
const _app = 'app';

/// What a one-time code's link starts with, in any case.
const _otpScheme = 'otpauth://';

/// The Login the text [text] of a Plain Note becomes (obf-1195, ADR
/// 0064), as [Logins.make] makes it. Each line is read as it shows, in
/// a [markdown] text without its marks: one starting with a label and a
/// colon fills its field, `user:`, `username:`, `login:`, `email:`,
/// `e-mail:`, `benutzer:` or `benutzername:` the username, `pass:`,
/// `password:`, `pw:`, `pwd:`, `passwort:` or `kennwort:` the password,
/// `otp:` or `totp:` the one-time code, `url:`, `web:`, `website:` or
/// `site:` an address and `app:` an app's, each label in any case of its
/// letters. Several go on one line, a comma before each further label,
/// `user: emil, pass: geheim`. A line that is a web address alone
/// (`https://…`), an app's (`androidapp://…`) or a one-time code's link
/// (`otpauth://…`) fills that too. The first line filling the username,
/// the password or the one-time code fills it; a later one, a line whose
/// label has no value and a line holding any of them stays in the
/// description as it is, so nothing is lost. The first line not blank is
/// the name unless it fills a field; without one, the name is the host
/// of the first address that is no app's, without `www.`. The other
/// lines, as stored, are the description, without blank lines at its
/// ends.
LoginOfText loginOfText(String text, {bool markdown = false}) {
  final rows = splitLines(text);
  String? username;
  String? password;
  String? oneTimeCode;
  final addresses = <String>[];
  final kept = <int>[];
  int? first;
  var named = false;
  // Whether each field [filled] names but the addresses is still free,
  // and named once.
  bool fits(List<(String, String)> filled) {
    final seen = <String>{};
    for (final (field, _) in filled) {
      final held = switch (field) {
        LoginKeys.username => username,
        LoginKeys.password => password,
        LoginKeys.oneTimeCode => oneTimeCode,
        _ => null,
      };
      if (field == LoginKeys.addresses) continue;
      if (held != null || !seen.add(field)) return false;
    }
    return true;
  }

  for (final (i, row) in rows.indexed) {
    final shown = _trimmed(markdown ? Markdown.plain(row) : row);
    final filled = _fieldsOf(shown);
    final taken = filled != null && fits(filled) ? filled : null;
    if (first == null && shown.isNotEmpty) {
      first = i;
      named = taken == null;
    }
    if (taken == null) {
      kept.add(i);
      continue;
    }
    for (final (field, value) in taken) {
      switch (field) {
        case LoginKeys.username:
          username = value;
        case LoginKeys.password:
          password = value;
        case LoginKeys.oneTimeCode:
          oneTimeCode = value;
        default:
          if (!addresses.contains(value)) addresses.add(value);
      }
    }
  }
  final String name;
  if (named && first != null) {
    name = _trimmed(rows[first]);
    kept.remove(first);
  } else {
    final host = hostOfAddresses(addresses);
    name = markdown ? Markdown.escape(host) : host;
  }
  final described = [for (final i in kept) rows[i]];
  while (described.isNotEmpty && _trimmed(described.first).isEmpty) {
    described.removeAt(0);
  }
  while (described.isNotEmpty && _trimmed(described.last).isEmpty) {
    described.removeLast();
  }
  return LoginOfText(
    name: name,
    description: described.join('\n'),
    username: username,
    password: password,
    addresses: addresses,
    oneTimeCode: oneTimeCode,
  );
}

/// The lines of the text [text] that "Make a Login" offers for each of
/// its fields (obf-1287): every line, its name and heading included, as
/// it shows, in a [markdown] text without its marks, and trimmed; blank
/// lines and a line twice left out, in their order.
List<String> loginLines(String text, {bool markdown = false}) {
  final lines = <String>[];
  for (final row in splitLines(text)) {
    final shown = _trimmed(markdown ? Markdown.plain(row) : row);
    if (shown.isNotEmpty && !lines.contains(shown)) lines.add(shown);
  }
  return lines;
}

/// The text [text] without its first line the password [password] of
/// "Make a Login" comes from (obf-1287): one that shows as it, trimmed
/// and in a [markdown] text without its marks, or whose label fills the
/// password with it ([loginLineValue]); [text] itself without one.
String _withoutLineOf(String text, String password, {bool markdown = false}) {
  final rows = splitLines(text);
  for (final (i, row) in rows.indexed) {
    final shown = _trimmed(markdown ? Markdown.plain(row) : row);
    if (shown.isEmpty) continue;
    if (shown == password ||
        loginLineValue(shown, LoginKeys.password) == password) {
      rows.removeAt(i);
      return rows.join('\n');
    }
  }
  return text;
}

/// What the line [line] of [loginLines] puts into the field [field] of
/// "Make a Login" (obf-1287), [LoginKeys.username], [LoginKeys.password]
/// or [LoginKeys.addresses]: the value it fills that field with, as
/// [loginOfText] reads it, `bob` of `user: bob`; else the line as it is.
String loginLineValue(String line, String field) {
  for (final (filled, value)
      in _fieldsOf(_trimmed(line)) ?? const <(String, String)>[]) {
    if (filled == field) return value;
  }
  return line;
}

/// Note (ADR 0064), in [format]: its name, then `user: …`, `pass: …`
/// and `otp: …` for the fields it holds, then each address on a line of
/// its own, a web address or an app's as it is, any other after `url: `,
/// then its description. In a formatted text every value is escaped so
/// it reads as itself, and the password and the one-time code are
/// covered text (ADR 0062) unless they start or end with a space.
/// [loginOfText] reads it back as the same Login.
String loginPlainText(String text, Login login, {required String format}) {
  final markdown = format == TextFormats.markdown;
  String literal(String value) => markdown ? Markdown.escape(value) : value;
  String covered(String value) {
    final runes = value.runes;
    return markdown &&
            runes.isNotEmpty &&
            !_isSpace(runes.first) &&
            !_isSpace(runes.last)
        ? '||${literal(value)}||'
        : literal(value);
  }

  final name = NoteKinds.name(text);
  final description = NoteKinds.description(text);
  return [
    if (name.isNotEmpty) name,
    if (login.username case final username?) 'user: ${literal(username)}',
    if (login.password case final password?) 'pass: ${covered(password)}',
    if (login.oneTimeCode case final code?) 'otp: ${covered(code)}',
    for (final address in login.addresses)
      _isBareAddress(address) ? literal(address) : 'url: ${literal(address)}',
    if (description.isNotEmpty) description,
  ].join('\n');
}

/// The text a Login [login] of the text [text] goes out as in an export
/// (obf-1200, ADR 0064), in [format]: as [loginPlainText] gives it back
/// to a Plain Note, its username and addresses always, its password and
/// one-time code only with [secrets], the person's answer to the
/// question the export asks; never its passkeys, which no line holds.
String loginExportText(
  String text,
  Login login, {
  required String format,
  required bool secrets,
}) => loginPlainText(
  text,
  secrets
      ? login
      : Login(
          noteId: login.noteId,
          username: login.username,
          addresses: login.addresses,
        ),
  format: format,
);

/// A Login's fields as a copy of it carries them (obf-1200, ADR 0064): a
/// Pack and a Sent Item, beside its name and description in the text.
/// The username and addresses always go; the password and one-time code
/// only when the person said their secrets go along; the passkeys never.
class LoginFields {
  final String? username;
  final List<String> addresses;
  final String? password;
  final String? oneTimeCode;

  const LoginFields({
    this.username,
    this.addresses = const [],
    this.password,
    this.oneTimeCode,
  });

  /// The fields of [login] a copy carries: with [secrets] its password
  /// and one-time code too.
  factory LoginFields.of(Login login, {required bool secrets}) => LoginFields(
    username: login.username,
    addresses: login.addresses,
    password: secrets ? login.password : null,
    oneTimeCode: secrets ? login.oneTimeCode : null,
  );

  /// The fields as a Pack and a Sent Item hold them, keys sorted, those
  /// it lacks left out: `addresses` a list, `otp`, `password` and
  /// `username` texts.
  Map<String, Object?> toJson() => {
    if (addresses.isNotEmpty) 'addresses': addresses,
    'otp': ?oneTimeCode,
    'password': ?password,
    'username': ?username,
  };

  /// The fields [json] holds; null when it is no object of them: each
  /// value there must be a text of one line, not empty, the addresses a
  /// list of such texts, as a Login's fields hold them. Other keys are
  /// left for a later version.
  static LoginFields? fromJson(Object? json) {
    if (json is! Map<Object?, Object?>) return null;
    bool line(Object? value) =>
        value is String &&
        value.isNotEmpty &&
        !value.contains('\n') &&
        !value.contains('\r');
    final (username, password, code) = (
      json['username'],
      json['password'],
      json['otp'],
    );
    for (final value in [username, password, code]) {
      if (value != null && !line(value)) return null;
    }
    final addresses = json['addresses'] ?? const <Object?>[];
    if (addresses is! List<Object?> || !addresses.every(line)) return null;
    return LoginFields(
      username: username as String?,
      addresses: [...addresses.cast<String>()],
      password: password as String?,
      oneTimeCode: code as String?,
    );
  }

  /// Makes the new Note [noteId] a Login of these fields: its kind, then
  /// each field it carries, as [Logins.make] writes them. Not spawned, so
  /// a Note in Unsorted stays there.
  void writeTo(Store store, String noteId) {
    store.append(noteId, ChecklistKeys.kind, LoginKeys.kindOf(Store.newId()));
    for (final (field, value) in [
      (LoginKeys.username, username),
      (LoginKeys.password, password),
      (LoginKeys.addresses, Logins._joined(addresses)),
      (LoginKeys.oneTimeCode, oneTimeCode),
    ]) {
      if (value != null) store.append(noteId, field, value);
    }
  }
}

/// The fields the line [shown], as it shows and trimmed, fills, each with
/// its value, in the order they come; null when it fills none.
List<(String, String)>? _fieldsOf(String shown) {
  var label = _labelAt(shown, 0);
  if (label != null) {
    final out = <(String, String)>[];
    while (label != null) {
      final (field, colon) = label;
      final next = _nextLabel(shown, colon + 1);
      final value = _trimmed(
        shown.substring(colon + 1, next?.$1 ?? shown.length),
      );
      if (value.isEmpty) return null;
      if (field != _app) {
        out.add((field, value));
      } else if (value.contains('://')) {
        out.add((LoginKeys.addresses, value));
      } else {
        out.add((LoginKeys.addresses, '${LoginKeys.appScheme}$value'));
      }
      label = next?.$2;
    }
    return out;
  }
  if (_isBareAddress(shown)) return [(LoginKeys.addresses, shown)];
  if (_startsAscii(shown, _otpScheme) && !shown.runes.any(_isSpace)) {
    return [(LoginKeys.oneTimeCode, shown)];
  }
  return null;
}

/// The next label of [shown] after [from], a comma, spaces or tabs and a
/// label ([_labelAt]): where its comma is, and the label's field with its
/// colon; null for none.
(int, (String, int))? _nextLabel(String shown, int from) {
  for (var i = from; i < shown.length; i++) {
    if (shown.codeUnitAt(i) != 0x2C) continue;
    var j = i + 1;
    while (j < shown.length &&
        (shown.codeUnitAt(j) == 0x20 || shown.codeUnitAt(j) == 0x09)) {
      j++;
    }
    if (_labelAt(shown, j) case final label?) return (i, label);
  }
  return null;
}

/// The field of the label at [at] of [shown] and where its colon is: the
/// characters up to the next colon, without spaces and tabs at their
/// ends, one of [_labels] in any case of their ASCII letters; null for
/// none.
(String, int)? _labelAt(String shown, int at) {
  final colon = shown.indexOf(':', at);
  if (colon < 0) return null;
  var start = at;
  var end = colon;
  bool blank(int c) => c == 0x20 || c == 0x09;
  while (start < end && blank(shown.codeUnitAt(start))) {
    start++;
  }
  while (end > start && blank(shown.codeUnitAt(end - 1))) {
    end--;
  }
  final field = _labels[_asciiLower(shown.substring(start, end))];
  return field == null ? null : (field, colon);
}

/// Whether [address] is an address on a line of its own: a web address
/// alone ([Markdown.plainAutolinks]), or an app's, [LoginKeys.appScheme]
/// and a package without spaces.
bool _isBareAddress(String address) {
  if (_startsAscii(address, LoginKeys.appScheme)) {
    return address.length > LoginKeys.appScheme.length &&
        !address.runes.any(_isSpace);
  }
  final links = Markdown.plainAutolinks(address);
  return links.length == 1 &&
      links.first.$1 == 0 &&
      links.first.$2 == address.length;
}

/// The host of the first address of [addresses] that is no app's,
/// without `www.`; empty when there is none. A Login made of a text, or
/// imported (obf-1199), without a name is named so.
String hostOfAddresses(List<String> addresses) {
  for (final address in addresses) {
    if (_startsAscii(address, LoginKeys.appScheme)) continue;
    var host = address;
    final scheme = host.indexOf('://');
    if (scheme >= 0) host = host.substring(scheme + 3);
    for (final end in const ['/', '?', '#']) {
      final at = host.indexOf(end);
      if (at >= 0) host = host.substring(0, at);
    }
    final user = host.lastIndexOf('@');
    if (user >= 0) host = host.substring(user + 1);
    final port = host.indexOf(':');
    if (port >= 0) host = host.substring(0, port);
    if (_startsAscii(host, 'www.')) host = host.substring(4);
    if (host.isNotEmpty) return host;
  }
  return '';
}

/// The host of the address [address] as autofill compares it to a site:
/// in lower case, without `www.` and dots at its end; empty for an app's
/// or none.
String _siteHost(String address) {
  var host = _asciiLower(hostOfAddresses([address]));
  while (host.endsWith('.')) {
    host = host.substring(0, host.length - 1);
  }
  return host;
}

/// Whether [text] starts with [prefix], the case of ASCII letters aside.
bool _startsAscii(String text, String prefix) =>
    text.length >= prefix.length &&
    _asciiLower(text.substring(0, prefix.length)) == prefix;

/// [text] with its ASCII capitals in lower case, nothing else changed.
String _asciiLower(String text) => String.fromCharCodes([
  for (final c in text.codeUnits) c >= 0x41 && c <= 0x5A ? c | 0x20 : c,
]);

/// Whether [c] is a space of Unicode's White_Space property, as Rust's
/// `char::is_whitespace` takes it.
bool _isSpace(int c) =>
    (c >= 0x09 && c <= 0x0D) ||
    c == 0x20 ||
    c == 0x85 ||
    c == 0xA0 ||
    c == 0x1680 ||
    (c >= 0x2000 && c <= 0x200A) ||
    c == 0x2028 ||
    c == 0x2029 ||
    c == 0x202F ||
    c == 0x205F ||
    c == 0x3000;

/// [text] without white space at its ends ([_isSpace]), as Rust's
/// `str::trim` takes it.
String _trimmed(String text) {
  final runes = text.runes.toList();
  var start = 0;
  var end = runes.length;
  while (start < end && _isSpace(runes[start])) {
    start++;
  }
  while (end > start && _isSpace(runes[end - 1])) {
    end--;
  }
  return String.fromCharCodes(runes.sublist(start, end));
}

/// Making Logins of Plain Notes and back, reading and setting their
/// fields (obf-1195, ADR 0064). A Login's fields are changed as its Note
/// is: by its author, or by a Manager of its Area (ADR 0013).
class Logins {
  final Store store;

  Logins(this.store);

  /// Whether the Note [noteId] is a Login.
  bool isLogin(String noteId) => NoteKinds(store).of(noteId) == NoteKind.login;

  /// The Login the Note [noteId] is, trashed or not; null when it is none.
  Login? byNote(String noteId) {
    if (!isLogin(noteId)) return null;
    return _read(noteId, store.currentFields(noteId));
  }

  /// Whether the Logins [a] and [b] are of the same account, so one may
  /// merge into the other (obf-1236): the same username, without spaces
  /// at its ends and in any case ([Findings.lowered]), not empty, and at
  /// least one web address of the same host, as autofill compares a site
  /// (in lower case, without `www.` and dots at its end).
  static bool sameAccount(Login a, Login b) {
    String user(Login l) => Findings.lowered(_trimmed(l.username ?? ''));
    final name = user(a);
    if (name.isEmpty || name != user(b)) return false;
    Set<String> hosts(Login l) => {
      for (final address in l.addresses)
        if (_siteHost(address) case final host when host.isNotEmpty) host,
    };
    return hosts(a).intersection(hosts(b)).isNotEmpty;
  }

  /// Whether this Device may make the Note [noteId] a Login: a Note in
  /// the lists, of a text known here and not code, neither a Tally, a
  /// Session nor a list or Login already, which it may change.
  bool mayMake(String noteId) {
    final note = Notes(store).byId(noteId);
    return note != null &&
        !note.isTrashed &&
        !note.isMerged &&
        note.textEditable &&
        note.textFormat != TextFormats.code &&
        parseListKind(store.current(noteId, ChecklistKeys.kind)) == null &&
        !Tallies(store).isTally(noteId) &&
        !Sessions(store).isSessionNote(noteId) &&
        store.mayChange(noteId);
  }

  /// Makes the Plain Note [noteId] a Login of its text ([loginOfText]):
  /// its lines with a label or an address fill the fields, the rest stays
  /// its name and description, in the format the text is in. A passkey
  /// it held as a Login before comes back with it. Takes it out of
  /// Unsorted, as a list does.
  void make(String noteId) {
    final note = Notes(store).byId(noteId);
    if (note == null || !mayMake(noteId)) {
      throw StateError('$noteId may not be made a Login here');
    }
    final made = loginOfText(
      note.text,
      markdown: note.textFormat == TextFormats.markdown,
    );
    final fields = store.currentFields(noteId);
    store.batch(() {
      store.append(noteId, ChecklistKeys.kind, LoginKeys.kindOf(Store.newId()));
      if (made.text != note.text) {
        store.append(
          noteId,
          NoteKeys.text,
          StoredText.of(note.textFormat, made.text).encode(),
        );
      }
      if (!note.spawned) {
        store.append(
          noteId,
          NoteKeys.spawned,
          store.clock().toUtc().toIso8601String(),
        );
      }
      for (final (field, value) in [
        (LoginKeys.username, made.username),
        (LoginKeys.password, made.password),
        (LoginKeys.addresses, _joined(made.addresses)),
        (LoginKeys.oneTimeCode, made.oneTimeCode),
      ]) {
        if (fields[field] != value) store.append(noteId, field, value);
      }
    });
  }

  /// Makes the Plain Note [noteId] a Login as "Make a Login" has it
  /// (obf-1287): as [make] does, then with the [username], the
  /// [password] and the first address [address] given, each empty for
  /// none; the further addresses [make] read from its text stay after
  /// it. Nothing more is written for a field given as [make] filled it.
  /// The line of the text the password comes from, picked or the same,
  /// leaves the text in the same batch, as a password never lies there.
  void makeWith(
    String noteId, {
    required String username,
    required String password,
    required String address,
  }) {
    final note = Notes(store).byId(noteId);
    if (note == null || !mayMake(noteId)) {
      throw StateError('$noteId may not be made a Login here');
    }
    final made = loginOfText(
      note.text,
      markdown: note.textFormat == TextFormats.markdown,
    );
    store.batch(() {
      make(noteId);
      setUsername(noteId, username);
      setPassword(noteId, password);
      setAddresses(noteId, [address, ...made.addresses.skip(1)]);
      // A password never lies in the text (ADR 0064): the line it came
      // from leaves it.
      final now = Notes(store).byId(noteId);
      if (now == null || password.isEmpty) return;
      final kept = _withoutLineOf(
        now.text,
        password,
        markdown: now.textFormat == TextFormats.markdown,
      );
      if (kept != now.text) {
        store.append(
          noteId,
          NoteKeys.text,
          StoredText.of(now.textFormat, kept).encode(),
        );
      }
    });
  }

  /// Whether this Device may change the Login [noteId]: its fields, and
  /// back to a Plain Note. A Login in the lists, of a text known here,
  /// which it may change.
  bool mayChange(String noteId) {
    final note = Notes(store).byId(noteId);
    return note != null &&
        !note.isTrashed &&
        !note.isMerged &&
        note.textEditable &&
        isLogin(noteId) &&
        store.mayChange(noteId);
  }

  /// Turns the Login [noteId] back into a Plain Note ([loginPlainText]):
  /// its username, password, one-time code and addresses go into its
  /// text as lines and off the Note. Its passkeys, which no line holds,
  /// stay on the Note and come back when it is a Login again. What it
  /// held stays in the log.
  void toPlain(String noteId) {
    final note = _requireChangeable(noteId);
    final fields = store.currentFields(noteId);
    final login = _read(noteId, fields);
    final text = loginPlainText(note.text, login, format: note.textFormat);
    store.batch(() {
      if (text != note.text) {
        store.append(
          noteId,
          NoteKeys.text,
          StoredText.of(note.textFormat, text).encode(),
        );
      }
      store.append(noteId, ChecklistKeys.kind, null);
      for (final field in LoginKeys.fromText) {
        if (fields[field] != null) store.append(noteId, field, null);
      }
    });
  }

  /// Sets the username of the Login [noteId], trimmed; empty or null for
  /// none. Nothing is written when it is the same.
  void setUsername(String noteId, String? username) =>
      _set(noteId, LoginKeys.username, _oneLine(username, trim: true));

  /// Sets the password of the Login [noteId] as it is given; empty or
  /// null for none.
  void setPassword(String noteId, String? password) =>
      _set(noteId, LoginKeys.password, _oneLine(password, trim: false));

  /// Sets the addresses of the Login [noteId]: each trimmed, those empty
  /// and those twice left out, in their order.
  void setAddresses(String noteId, List<String> addresses) {
    final kept = <String>[];
    for (final address in addresses) {
      final one = _oneLine(address, trim: true);
      if (one != null && !kept.contains(one)) kept.add(one);
    }
    _set(noteId, LoginKeys.addresses, _joined(kept));
  }

  /// Sets the one-time code of the Login [noteId], its `otpauth://` link
  /// (obf-1196), trimmed; empty or null for none. The apps give it as
  /// [OneTimeCode.linkOf] makes it of what is typed or scanned.
  void setOneTimeCode(String noteId, String? link) =>
      _set(noteId, LoginKeys.oneTimeCode, _oneLine(link, trim: true));

  /// The one-time code of the Login [noteId] (obf-1196), trashed or not,
  /// read from its link ([OneTimeCode.parse]); null when it is no Login,
  /// holds none or holds a link no code is computed of, which
  /// [Login.oneTimeCode] still holds.
  OneTimeCode? oneTimeCodeOf(String noteId) {
    if (!isLogin(noteId)) return null;
    final link = store.current(noteId, LoginKeys.oneTimeCode);
    return link == null ? null : OneTimeCode.tryParse(link);
  }

  /// The text the Note [noteId] goes out as in an export when it is a
  /// Login (obf-1200): its text as it shows ([Note.shownText]) with its
  /// fields as lines ([loginExportText]), the password and the one-time
  /// code only with [secrets]; null when it is no Login, which goes out
  /// as its text alone.
  String? exportText(String noteId, {required bool secrets}) {
    final note = Notes(store).byId(noteId);
    final login = byNote(noteId);
    if (note == null || login == null) return null;
    return loginExportText(
      note.shownText,
      login,
      format: note.textFormat,
      secrets: secrets,
    );
  }

  /// How many of the Notes [noteIds] are Logins, each once (obf-1200):
  /// an export of them asks whether their passwords and one-time codes
  /// go along while it is more than 0.
  int holdsLogins(Iterable<String> noteIds) =>
      {for (final id in noteIds) id}.where(isLogin).length;

  /// Whether to offer the Area "Passwords" for the Login [noteId] made
  /// just now (obf-1195): it is the only Login in the lists, and neither
  /// it nor its Area is Hidden from AI.
  bool offersPasswordsArea(String noteId) {
    if (!isLogin(noteId) || store.isHiddenFromAi(noteId)) return false;
    var logins = 0;
    for (final MapEntry(key: id, value: fields)
        in store.currentFieldsOfType(NoteKeys.typeNote).entries) {
      if (fields[NoteKeys.trashed] != null || fields[NoteKeys.merged] != null) {
        continue;
      }
      if (parseListKind(fields[ChecklistKeys.kind])?.list != LoginKeys.login) {
        continue;
      }
      if (id != noteId || ++logins > 1) return false;
    }
    return logins == 1;
  }

  /// Makes the Area [name] for passwords (obf-1195), or the first free
  /// name after it ([Places.freeAreaName], obf-1220): with the icon `key`,
  /// Hidden from AI, the Login [noteId] filed into it when one is given,
  /// all at once; then locked on this Device when a PIN is set
  /// ([LockSettings.setAreaLocked]), which [locked] says.
  ({Area area, bool locked}) makePasswordsArea(String name, {String? noteId}) {
    final places = Places(store);
    final area = store.batch(() {
      final area = places.addArea(places.freeAreaName(name));
      places.setIcon(area.id, 'key');
      store.setHiddenFromAi(area.id, true);
      if (noteId != null) Notes(store).file(noteId, area.id);
      return area;
    });
    final locked = store.hasPin;
    if (locked) store.setAreaLocked(area.id, true);
    return (area: places.areaById(area.id) ?? area, locked: locked);
  }

  /// Whether to offer the Area [areaId] an Import of passwords made just
  /// now (obf-1199) as an Area for passwords, as [offersPasswordsArea]
  /// offers one for the first Login: it is there, this Device may hide
  /// it from AI, and it is not Hidden from AI yet.
  bool offersPasswordsAreaFor(String areaId) =>
      Places(store).areaById(areaId) != null &&
      store.mayHideFromAi(areaId) &&
      !store.isHiddenFromAi(areaId);

  /// Makes the Area [areaId] one for passwords (obf-1199), as
  /// [makePasswordsArea] makes a new one: with the icon `key` and Hidden
  /// from AI, at once; then locked on this Device when a PIN is set
  /// ([LockSettings.setAreaLocked]), which [locked] says.
  ({Area area, bool locked}) makePasswordsAreaOf(String areaId) {
    final places = Places(store);
    final area = places.areaById(areaId);
    if (area == null) {
      throw ArgumentError.value(areaId, 'areaId', 'no such Area');
    }
    store.batch(() {
      places.setIcon(areaId, 'key');
      store.setHiddenFromAi(areaId, true);
    });
    final locked = store.hasPin;
    if (locked) store.setAreaLocked(areaId, true);
    return (area: places.areaById(areaId) ?? area, locked: locked);
  }

  Note _requireChangeable(String noteId) {
    final note = Notes(store).byId(noteId);
    if (note == null || !mayChange(noteId)) {
      throw StateError('the Login $noteId may not be changed here');
    }
    return note;
  }

  void _set(String noteId, String field, String? value) {
    _requireChangeable(noteId);
    if (store.current(noteId, field) == value) return;
    store.append(noteId, field, value);
  }

  /// The Login [noteId] of the current [fields].
  static Login _read(String noteId, Map<String, String?> fields) => Login(
    noteId: noteId,
    username: fields[LoginKeys.username],
    password: fields[LoginKeys.password],
    addresses: addressesOf(fields[LoginKeys.addresses]),
    oneTimeCode: fields[LoginKeys.oneTimeCode],
    passkeys: [
      for (final MapEntry(:key, :value) in fields.entries)
        if (value != null &&
            key.length > LoginKeys.passkeyPrefix.length &&
            key.startsWith(LoginKeys.passkeyPrefix))
          key.substring(LoginKeys.passkeyPrefix.length),
    ]..sort(),
  );

  /// The addresses a value of [LoginKeys.addresses] holds: its lines,
  /// trimmed, without those empty.
  static List<String> addressesOf(String? value) => [
    if (value != null)
      for (final line in splitLines(value))
        if (_trimmed(line) case final address when address.isNotEmpty) address,
  ];

  /// [values] a line each; null for none.
  static String? _joined(List<String> values) =>
      values.isEmpty ? null : values.join('\n');

  /// [value] as a field holds it: null when empty, trimmed with [trim];
  /// a value of more than one line is refused.
  static String? _oneLine(String? value, {required bool trim}) {
    if (value == null) return null;
    if (value.contains('\n') || value.contains('\r')) {
      throw ArgumentError.value(value, 'value', 'more than one line');
    }
    final kept = trim ? _trimmed(value) : value;
    return kept.isEmpty ? null : kept;
  }
}

/// What a password made by [generatePassword] may hold (obf-1195): its
/// length and which characters, each kind switched on or off.
class PasswordRules {
  /// Its length, [minLength] to [maxLength].
  final int length;
  final bool letters;
  final bool digits;
  final bool signs;

  static const defaultLength = 20;
  static const minLength = 4;
  static const maxLength = 128;

  /// The letters, the digits and the signs a password is made of, the
  /// same in both cores: signs every site takes, none that a text, a
  /// table or a shell reads as a mark.
  static const letterChars =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
  static const digitChars = '0123456789';
  static const signChars = r'!#$%&*+-.:=?@^_~';

  const PasswordRules({
    this.length = defaultLength,
    this.letters = true,
    this.digits = true,
    this.signs = true,
  });

  /// The kinds switched on, as their characters.
  List<String> get kinds => [
    if (letters) letterChars,
    if (digits) digitChars,
    if (signs) signChars,
  ];
}

/// A new password by [rules] (obf-1195): each character drawn alike from
/// the kinds switched on, by the secure random source unless [random]
/// is given, and drawn again until it holds one of each kind. Refused
/// for a length out of range and with no kind on.
String generatePassword([
  PasswordRules rules = const PasswordRules(),
  Random? random,
]) {
  final kinds = rules.kinds;
  if (kinds.isEmpty) {
    throw ArgumentError.value(rules, 'rules', 'no kind of character');
  }
  if (rules.length < PasswordRules.minLength ||
      rules.length > PasswordRules.maxLength) {
    throw RangeError.range(
      rules.length,
      PasswordRules.minLength,
      PasswordRules.maxLength,
      'length',
    );
  }
  final source = random ?? Random.secure();
  final alphabet = kinds.join();
  while (true) {
    final password = String.fromCharCodes([
      for (var i = 0; i < rules.length; i++)
        alphabet.codeUnitAt(source.nextInt(alphabet.length)),
    ]);
    if (kinds.every((k) => password.split('').any(k.contains))) {
      return password;
    }
  }
}
