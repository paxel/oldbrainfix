import 'imports.dart';
import 'logins.dart';

/// The password managers whose CSV export an Import of passwords takes
/// (obf-1199, ADR 0036), each known by the columns of its header row.
enum PasswordExport {
  /// Chrome and Google Password Manager: `name,url,username,password`
  /// and `note`.
  chrome,

  /// Firefox: `url,username,password,httpRealm,formActionOrigin,guid`
  /// and its times.
  firefox,

  /// Apple Passwords: `Title,URL,Username,Password,Notes,OTPAuth`.
  apple,

  /// Bitwarden: `folder,favorite,type,name,notes,fields,reprompt,`
  /// `login_uri,login_username,login_password,login_totp`.
  bitwarden,

  /// KeePassXC: `Group,Title,Username,Password,URL,Notes,TOTP,Icon,`
  /// `Last Modified,Created`.
  keepassxc,

  /// KeePass 2: `Account,Login Name,Password,Web Site,Comments`.
  keepass,
}

/// One Login a row of a password export becomes: its [name] and
/// [description], its Note's text, and its fields.
class ExportedLogin {
  final String name;
  final String description;
  final ImportedLogin login;

  const ExportedLogin({
    required this.name,
    required this.description,
    required this.login,
  });
}

/// What a password export reads as: which [export] it is, the Logins its
/// rows become in their order, and the rows skipped.
class PasswordRows {
  final PasswordExport export;
  final List<ExportedLogin> logins;

  /// Rows skipped as they hold neither a password nor an address.
  final int noSecret;

  /// Rows skipped as they are no Login: Bitwarden's notes, and rows
  /// whose username, password or one-time code runs over several lines.
  final int notLogin;

  const PasswordRows({
    required this.export,
    required this.logins,
    required this.noSecret,
    required this.notLogin,
  });
}

/// The columns of one export, in lower case: [known] are those its
/// header row holds all of, the others where each part of a Login is.
class _Format {
  final PasswordExport export;
  final List<String> known;
  final String? name;
  final String url;
  final String username;
  final String password;
  final String? notes;
  final String? otp;
  final String? group;
  final String? fields;
  final String? type;

  const _Format(
    this.export,
    this.known, {
    this.name,
    required this.url,
    required this.username,
    required this.password,
    this.notes,
    this.otp,
    this.group,
    this.fields,
    this.type,
  });
}

/// The exports in the order they are tried, the one with the most
/// columns of its own first: Firefox's three are among Chrome's, and
/// Apple's among KeePassXC's.
const _formats = [
  _Format(
    PasswordExport.bitwarden,
    ['type', 'name', 'login_uri', 'login_username', 'login_password'],
    name: 'name',
    url: 'login_uri',
    username: 'login_username',
    password: 'login_password',
    notes: 'notes',
    otp: 'login_totp',
    group: 'folder',
    fields: 'fields',
    type: 'type',
  ),
  _Format(
    PasswordExport.firefox,
    ['url', 'username', 'password', 'httprealm', 'formactionorigin'],
    url: 'url',
    username: 'username',
    password: 'password',
  ),
  _Format(
    PasswordExport.keepassxc,
    ['group', 'title', 'username', 'password', 'url', 'notes'],
    name: 'title',
    url: 'url',
    username: 'username',
    password: 'password',
    notes: 'notes',
    otp: 'totp',
    group: 'group',
  ),
  _Format(
    PasswordExport.apple,
    ['title', 'url', 'username', 'password', 'otpauth'],
    name: 'title',
    url: 'url',
    username: 'username',
    password: 'password',
    notes: 'notes',
    otp: 'otpauth',
  ),
  _Format(
    PasswordExport.keepass,
    ['account', 'login name', 'password', 'web site'],
    name: 'account',
    url: 'web site',
    username: 'login name',
    password: 'password',
    notes: 'comments',
  ),
  _Format(
    PasswordExport.chrome,
    ['name', 'url', 'username', 'password'],
    name: 'name',
    url: 'url',
    username: 'username',
    password: 'password',
    notes: 'note',
  ),
];

/// What Chrome writes before an Android app's package, after a hash of
/// its certificate and `@`.
const _androidScheme = 'android://';

/// Reading the CSV exports of password managers (obf-1199, ADR 0036),
/// by a reader written by hand, the same in both cores.
abstract final class PasswordExports {
  /// The rows of the CSV [text] (RFC 4180), its line breaks `\n`: fields
  /// apart by commas, or by [separator] when given (one ASCII character
  /// other than a quote and LF, as a bank statement's `;` and tab,
  /// obf-1247), a field starting with a quote running to the next quote
  /// not doubled, `""` a quote, line breaks and separators inside it
  /// kept. What follows a closing quote up to the next separator is kept
  /// as written, and a quote that does not start a field is a quote. A
  /// last line without a line break is a row too; a quote never closed
  /// runs to the end.
  static List<List<String>> records(String text, {String separator = ','}) {
    final apart = separator.codeUnitAt(0);
    final records = <List<String>>[];
    var record = <String>[];
    final field = StringBuffer();
    // Whether the next character starts a field.
    var start = true;
    var i = 0;
    while (i < text.length) {
      final c = text.codeUnitAt(i);
      if (c == _quote && start) {
        i++;
        while (true) {
          final q = text.indexOf('"', i);
          if (q < 0) {
            field.write(text.substring(i));
            i = text.length;
            break;
          }
          field.write(text.substring(i, q));
          if (q + 1 < text.length && text.codeUnitAt(q + 1) == _quote) {
            field.write('"');
            i = q + 2;
            continue;
          }
          i = q + 1;
          break;
        }
        start = false;
      } else if (c == apart) {
        record.add(field.toString());
        field.clear();
        start = true;
        i++;
      } else if (c == _newline) {
        record.add(field.toString());
        field.clear();
        records.add(record);
        record = <String>[];
        start = true;
        i++;
      } else {
        var end = i;
        while (end < text.length) {
          final d = text.codeUnitAt(end);
          if (d == apart || d == _newline) break;
          end++;
        }
        field.write(text.substring(i, end));
        start = false;
        i = end;
      }
    }
    if (!start || record.isNotEmpty) {
      record.add(field.toString());
      records.add(record);
    }
    return records;
  }

  /// The export whose columns the [header] row holds, each named in any
  /// case of its ASCII letters and with blanks around it; null for none.
  static PasswordExport? exportOf(List<String> header) =>
      _formatOf(header)?.export;

  static _Format? _formatOf(List<String> header) {
    final columns = {for (final c in header) _column(c)};
    for (final format in _formats) {
      if (format.known.every(columns.contains)) return format;
    }
    return null;
  }

  /// The Logins the password export [text] holds (obf-1199): its first
  /// row that is not blank names the columns, by which the export is
  /// known; each row after it becomes a Login, in their order. Its name
  /// is the name or title, its lines broken into one, else the host of
  /// its first address ([hostOfAddresses]); its description the notes,
  /// then Bitwarden's own fields, then the folder or group, each without
  /// blank lines at its ends. Its username and one-time code are trimmed,
  /// its password kept as written; its addresses are each line of the
  /// address, for Bitwarden each part apart by commas too, trimmed, each
  /// once, Chrome's `android://<hash>@<package>/` as
  /// `androidapp://<package>`. A blank row is left out; a row of another
  /// kind than a login (Bitwarden's notes), or with a username, password
  /// or one-time code of several lines, is skipped as
  /// [PasswordRows.notLogin]; one with neither a password nor an address
  /// as [PasswordRows.noSecret]. Null when no row names the columns of
  /// an export known here.
  static PasswordRows? read(String text) {
    final rows = [
      for (final r in records(text))
        if (!r.every((f) => f.trim().isEmpty)) r,
    ];
    if (rows.isEmpty) return null;
    final format = _formatOf(rows.first);
    if (format == null) return null;
    final at = <String, int>{};
    for (final (i, column) in rows.first.indexed) {
      at.putIfAbsent(_column(column), () => i);
    }
    String cell(List<String> row, String? column) {
      final i = column == null ? null : at[column];
      return i == null || i >= row.length ? '' : row[i];
    }

    final logins = <ExportedLogin>[];
    var noSecret = 0;
    var notLogin = 0;
    for (final row in rows.skip(1)) {
      final type = _asciiLower(cell(row, format.type).trim());
      if (type.isNotEmpty && type != 'login') {
        notLogin++;
        continue;
      }
      final username = cell(row, format.username).trim();
      final password = cell(row, format.password);
      final code = cell(row, format.otp).trim();
      if (username.contains('\n') ||
          password.contains('\n') ||
          code.contains('\n')) {
        notLogin++;
        continue;
      }
      final addresses = _addresses(
        cell(row, format.url),
        commas: format.export == PasswordExport.bitwarden,
      );
      if (password.isEmpty && addresses.isEmpty) {
        noSecret++;
        continue;
      }
      var name = cell(row, format.name).replaceAll('\n', ' ').trim();
      if (name.isEmpty) name = hostOfAddresses(addresses);
      final description = [
        for (final part in [
          cell(row, format.notes),
          cell(row, format.fields),
          cell(row, format.group),
        ])
          if (_unpadded(part) case final kept when kept.isNotEmpty) kept,
      ].join('\n');
      logins.add(
        ExportedLogin(
          name: name,
          description: description,
          login: ImportedLogin(
            username: username.isEmpty ? null : username,
            password: password.isEmpty ? null : password,
            addresses: addresses,
            oneTimeCode: code.isEmpty ? null : code,
          ),
        ),
      );
    }
    return PasswordRows(
      export: format.export,
      logins: logins,
      noSecret: noSecret,
      notLogin: notLogin,
    );
  }

  /// The addresses of the cell [value]: each of its lines, with [commas]
  /// each part apart by commas, trimmed, an app's as [_app] reads it,
  /// those empty and those twice left out.
  static List<String> _addresses(String value, {required bool commas}) {
    final out = <String>[];
    for (final line in value.split('\n')) {
      for (final part in commas ? line.split(',') : [line]) {
        final address = _app(part.trim());
        if (address.isNotEmpty && !out.contains(address)) out.add(address);
      }
    }
    return out;
  }

  /// [address] as an app's when it is Chrome's `android://<hash>@<package>/`:
  /// [LoginKeys.appScheme] and the package; else as it is.
  static String _app(String address) {
    if (address.length < _androidScheme.length ||
        _asciiLower(address.substring(0, _androidScheme.length)) !=
            _androidScheme) {
      return address;
    }
    var package = address.substring(_androidScheme.length);
    final at = package.lastIndexOf('@');
    if (at >= 0) package = package.substring(at + 1);
    final slash = package.indexOf('/');
    if (slash >= 0) package = package.substring(0, slash);
    package = package.trim();
    return package.isEmpty ? address : '${LoginKeys.appScheme}$package';
  }

  /// [text] without its blank lines at its start and its end.
  static String _unpadded(String text) {
    final lines = text.split('\n');
    var start = 0;
    var end = lines.length;
    while (start < end && lines[start].trim().isEmpty) {
      start++;
    }
    while (end > start && lines[end - 1].trim().isEmpty) {
      end--;
    }
    return lines.sublist(start, end).join('\n');
  }

  /// A column's name as the exports are matched by it: without blanks
  /// around it, its ASCII letters in lower case.
  static String _column(String name) => _asciiLower(name.trim());

  static String _asciiLower(String text) => String.fromCharCodes([
    for (final c in text.codeUnits) c >= 0x41 && c <= 0x5a ? c + 0x20 : c,
  ]);

  static const _quote = 0x22;
  static const _newline = 0x0a;
}
