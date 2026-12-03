import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// The hash a one-time code is computed with (obf-1196), as its link's
/// `algorithm` names it.
enum OneTimeCodeAlgorithm {
  sha1('SHA1'),
  sha256('SHA256'),
  sha512('SHA512');

  /// Its name in a link.
  final String linkName;

  const OneTimeCodeAlgorithm(this.linkName);
}

/// Why a link or a secret is no one-time code this app computes
/// (obf-1196, ADR 0064).
enum OneTimeCodeProblem {
  /// An address of another kind, or an `otpauth://` link with a broken
  /// `%` escape or one that is no UTF-8.
  notALink,

  /// A counter-based code (`otpauth://hotp/…`): only codes by the time
  /// (TOTP) are computed.
  counterBased,

  /// An `otpauth://` link of a kind other than `totp` and `hotp`.
  unknownKind,

  /// No secret, or one that is no base32 or holds no byte.
  secret,

  /// An `algorithm` other than SHA1, SHA256 and SHA512.
  algorithm,

  /// `digits` other than 6 and 8.
  digits,

  /// A `period` that is no number of seconds from 1 to
  /// [OneTimeCode.maxPeriod].
  period,
}

/// A link or a secret that is no one-time code ([OneTimeCode.parse]).
class OneTimeCodeRefused implements Exception {
  final OneTimeCodeProblem problem;

  const OneTimeCodeRefused(this.problem);

  @override
  String toString() => 'OneTimeCodeRefused(${problem.name})';
}

/// A Login's one-time code (obf-1196, ADR 0064): its secret and how its
/// codes are computed, by the time (TOTP, RFC 6238), read from the
/// `otpauth://` link a site gives as a QR code (the Key Uri Format of
/// Google Authenticator), or from the secret alone. Its secret is never
/// handed out, nor shown by [toString].
class OneTimeCode {
  final Uint8List _secret;

  /// Who gives the code, as the link's `issuer` or its label's part
  /// before a colon says; null for none.
  final String? issuer;

  /// The account the code is for, the label's part after a colon or the
  /// whole label; empty for none.
  final String account;

  final OneTimeCodeAlgorithm algorithm;

  /// How many digits a code has, 6 or 8.
  final int digits;

  /// How many seconds a code holds, 1 to [maxPeriod].
  final int period;

  static const defaultDigits = 6;
  static const defaultPeriod = 30;
  static const maxPeriod = 300;

  /// What a one-time code's link starts with, in any case.
  static const scheme = 'otpauth://';

  OneTimeCode._(
    this._secret, {
    required this.issuer,
    required this.account,
    required this.algorithm,
    required this.digits,
    required this.period,
  });

  /// The one-time code [value] holds: an `otpauth://totp/…` link, or a
  /// secret alone in base32, which is computed with SHA1, 6 digits and
  /// 30 seconds and has no issuer and no account. Spaces around it are
  /// left out. In a link, the scheme and kind go in any case, the label
  /// is `%`-decoded and split at its first colon into the issuer and the
  /// account, each without spaces at its ends; the parameters' names go
  /// in any case, their values `%`-decoded with `+` a space, the first
  /// of a name counts, and one empty counts as none: `secret`, `issuer`
  /// (which goes before the label's), `algorithm` (SHA1, SHA256 or
  /// SHA512 in any case), `digits` (6 or 8) and `period` (seconds, 1 to
  /// [maxPeriod]). A secret is read in any case, with spaces anywhere and
  /// `=` at its end, bits short of a byte at its end left out. Throws
  /// [OneTimeCodeRefused] with what is wrong.
  static OneTimeCode parse(String value) {
    final trimmed = _trimmed(value);
    if (!_startsAscii(trimmed, scheme)) {
      if (trimmed.contains(':')) {
        throw const OneTimeCodeRefused(OneTimeCodeProblem.notALink);
      }
      return OneTimeCode._(
        _base32(trimmed) ??
            (throw const OneTimeCodeRefused(OneTimeCodeProblem.secret)),
        issuer: null,
        account: '',
        algorithm: OneTimeCodeAlgorithm.sha1,
        digits: defaultDigits,
        period: defaultPeriod,
      );
    }
    var rest = trimmed.substring(scheme.length);
    final fragment = rest.indexOf('#');
    if (fragment >= 0) rest = rest.substring(0, fragment);
    final question = rest.indexOf('?');
    final path = question < 0 ? rest : rest.substring(0, question);
    final query = question < 0 ? '' : rest.substring(question + 1);
    final slash = path.indexOf('/');
    final kind = _asciiLower(slash < 0 ? path : path.substring(0, slash));
    if (kind == 'hotp') {
      throw const OneTimeCodeRefused(OneTimeCodeProblem.counterBased);
    }
    if (kind != 'totp') {
      throw const OneTimeCodeRefused(OneTimeCodeProblem.unknownKind);
    }
    final label = _percentDecoded(
      slash < 0 ? '' : path.substring(slash + 1),
      plusIsSpace: false,
    );
    if (label == null) {
      throw const OneTimeCodeRefused(OneTimeCodeProblem.notALink);
    }
    final params = <String, String>{};
    for (final pair in query.split('&')) {
      if (pair.isEmpty) continue;
      final equals = pair.indexOf('=');
      final name = _percentDecoded(
        equals < 0 ? pair : pair.substring(0, equals),
        plusIsSpace: true,
      );
      final value = _percentDecoded(
        equals < 0 ? '' : pair.substring(equals + 1),
        plusIsSpace: true,
      );
      if (name == null || value == null) {
        throw const OneTimeCodeRefused(OneTimeCodeProblem.notALink);
      }
      params.putIfAbsent(_asciiLower(name), () => value);
    }
    String? param(String name) {
      final value = params[name];
      return value == null || value.isEmpty ? null : value;
    }

    final written = param('secret');
    final secret = written == null ? null : _base32(written);
    if (secret == null) {
      throw const OneTimeCodeRefused(OneTimeCodeProblem.secret);
    }
    final algorithm = switch (param('algorithm')) {
      null => OneTimeCodeAlgorithm.sha1,
      final named =>
        OneTimeCodeAlgorithm.values
            .where((a) => _asciiLower(a.linkName) == _asciiLower(named))
            .firstOrNull,
    };
    if (algorithm == null) {
      throw const OneTimeCodeRefused(OneTimeCodeProblem.algorithm);
    }
    final digits = switch (param('digits')) {
      null => defaultDigits,
      final given => _number(given),
    };
    if (digits == null || (digits != 6 && digits != 8)) {
      throw const OneTimeCodeRefused(OneTimeCodeProblem.digits);
    }
    final period = switch (param('period')) {
      null => defaultPeriod,
      final given => _number(given),
    };
    if (period == null || period < 1 || period > maxPeriod) {
      throw const OneTimeCodeRefused(OneTimeCodeProblem.period);
    }
    final colon = label.indexOf(':');
    final prefix = colon < 0 ? '' : _trimmed(label.substring(0, colon));
    final account = _trimmed(colon < 0 ? label : label.substring(colon + 1));
    final issuer = param('issuer') ?? (prefix.isEmpty ? null : prefix);
    return OneTimeCode._(
      secret,
      issuer: issuer,
      account: account,
      algorithm: algorithm,
      digits: digits,
      period: period,
    );
  }

  /// The one-time code [value] holds ([parse]); null when it holds none.
  static OneTimeCode? tryParse(String value) {
    try {
      return parse(value);
    } on OneTimeCodeRefused {
      return null;
    }
  }

  /// The link a Login keeps (`login:otp`) for [typed]: a link as it is
  /// given, without spaces at its ends, refused when it holds a line
  /// break; a secret alone in base32, as the desktop takes it typed, as a
  /// link of its own, the secret in capitals without spaces and `=`,
  /// under the label [label], the Login's name, `%`-encoded but for
  /// letters, digits and `-._~`, computed with SHA1, 6 digits and 30
  /// seconds. Throws [OneTimeCodeRefused] when [typed] is no one-time
  /// code ([parse]).
  static String linkOf(String typed, {required String label}) {
    parse(typed);
    final trimmed = _trimmed(typed);
    if (_startsAscii(trimmed, scheme)) {
      // A Login keeps one line.
      if (trimmed.contains('\n') || trimmed.contains('\r')) {
        throw const OneTimeCodeRefused(OneTimeCodeProblem.notALink);
      }
      return trimmed;
    }
    final secret = String.fromCharCodes([
      for (final c in trimmed.runes)
        if (!_isSpace(c) && c != 0x3D) c >= 0x61 && c <= 0x7A ? c - 0x20 : c,
    ]);
    return '${scheme}totp/${_percentEncoded(label)}?secret=$secret';
  }

  /// The code at [at], [digits] digits with zeros in front: by RFC 6238,
  /// the HMAC of the count of [period]s since 1970 (RFC 2104) truncated
  /// as RFC 4226 says. A time before 1970 counts as 1970.
  String code(DateTime at) {
    var counter = _seconds(at) ~/ period;
    final message = Uint8List(8);
    for (var i = 7; i >= 0; i--) {
      message[i] = counter & 0xFF;
      counter >>= 8;
    }
    final hash = Hmac(switch (algorithm) {
      OneTimeCodeAlgorithm.sha1 => sha1,
      OneTimeCodeAlgorithm.sha256 => sha256,
      OneTimeCodeAlgorithm.sha512 => sha512,
    }, _secret).convert(message).bytes;
    final offset = hash.last & 0x0F;
    final binary =
        (hash[offset] & 0x7F) << 24 |
        hash[offset + 1] << 16 |
        hash[offset + 2] << 8 |
        hash[offset + 3];
    final modulus = digits == 8 ? 100000000 : 1000000;
    return (binary % modulus).toString().padLeft(digits, '0');
  }

  /// The seconds the code at [at] still holds, 1 to [period].
  int secondsLeft(DateTime at) => period - _seconds(at) % period;

  @override
  String toString() =>
      'OneTimeCode(${algorithm.linkName}, $digits digits, ${period}s)';

  /// The whole seconds since 1970 at [at], 0 before.
  static int _seconds(DateTime at) {
    final ms = at.millisecondsSinceEpoch;
    return ms < 0 ? 0 : ms ~/ 1000;
  }
}

/// The bytes of the base32 secret [text] (RFC 4648): letters in any
/// case and digits 2 to 7, spaces anywhere, `=` only at its end, bits
/// short of a byte at its end left out; null when it is none or holds no
/// byte.
Uint8List? _base32(String text) {
  final out = <int>[];
  var buffer = 0;
  var bits = 0;
  var padded = false;
  for (final c in text.runes) {
    if (_isSpace(c)) continue;
    if (c == 0x3D) {
      padded = true;
      continue;
    }
    if (padded) return null;
    final int value;
    if (c >= 0x41 && c <= 0x5A) {
      value = c - 0x41;
    } else if (c >= 0x61 && c <= 0x7A) {
      value = c - 0x61;
    } else if (c >= 0x32 && c <= 0x37) {
      value = c - 0x32 + 26;
    } else {
      return null;
    }
    buffer = (buffer << 5 | value) & 0xFFFF;
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      out.add(buffer >> bits & 0xFF);
    }
  }
  return out.isEmpty ? null : Uint8List.fromList(out);
}

/// [text] with its `%` escapes decoded as UTF-8, `+` a space with
/// [plusIsSpace], without a byte order mark at its start, which
/// [utf8.decode] leaves out; null for an escape without two hex digits
/// or bytes that are no UTF-8.
String? _percentDecoded(String text, {required bool plusIsSpace}) {
  final bytes = utf8.encode(text);
  final out = <int>[];
  for (var i = 0; i < bytes.length; i++) {
    final b = bytes[i];
    if (b == 0x2B && plusIsSpace) {
      out.add(0x20);
    } else if (b == 0x25) {
      if (i + 2 >= bytes.length) return null;
      final high = _hex(bytes[i + 1]);
      final low = _hex(bytes[i + 2]);
      if (high == null || low == null) return null;
      out.add(high << 4 | low);
      i += 2;
    } else {
      out.add(b);
    }
  }
  try {
    return utf8.decode(out);
  } on FormatException {
    return null;
  }
}

/// The value of the hex digit [c] in either case; null for none.
int? _hex(int c) {
  if (c >= 0x30 && c <= 0x39) return c - 0x30;
  if (c >= 0x41 && c <= 0x46) return c - 0x41 + 10;
  if (c >= 0x61 && c <= 0x66) return c - 0x61 + 10;
  return null;
}

/// [text] in UTF-8 with every byte but ASCII letters, digits and `-._~`
/// as `%` and two capital hex digits.
String _percentEncoded(String text) {
  final out = StringBuffer();
  for (final b in utf8.encode(text)) {
    final kept =
        (b >= 0x41 && b <= 0x5A) ||
        (b >= 0x61 && b <= 0x7A) ||
        (b >= 0x30 && b <= 0x39) ||
        b == 0x2D ||
        b == 0x2E ||
        b == 0x5F ||
        b == 0x7E;
    if (kept) {
      out.writeCharCode(b);
    } else {
      out.write('%${b.toRadixString(16).toUpperCase().padLeft(2, '0')}');
    }
  }
  return out.toString();
}

/// The number [text] is, 1 to 9 ASCII digits and nothing else; null
/// otherwise.
int? _number(String text) {
  if (text.isEmpty || text.length > 9) return null;
  var n = 0;
  for (final c in text.codeUnits) {
    if (c < 0x30 || c > 0x39) return null;
    n = n * 10 + c - 0x30;
  }
  return n;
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
