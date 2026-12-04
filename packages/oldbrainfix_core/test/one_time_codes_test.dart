import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'ask_tools_test.dart' show ticking;

DateTime _at(int seconds) =>
    DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);

/// The seeds of RFC 6238's Appendix B in base32: 20, 32 and 64 ASCII
/// bytes of "1234567890" over and over.
const _seedSha1 = 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ';
const _seedSha256 = 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZA====';
const _seedSha512 =
    'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBV'
    'GY3TQOJQGEZDGNBVGY3TQOJQGEZDGNA=';

OneTimeCodeProblem? _refused(String value) {
  try {
    OneTimeCode.parse(value);
    return null;
  } on OneTimeCodeRefused catch (e) {
    return e.problem;
  }
}

void main() {
  test('the codes are those of RFC 6238', () {
    const table = [
      (59, ['94287082', '46119246', '90693936']),
      (1111111109, ['07081804', '68084774', '25091201']),
      (1111111111, ['14050471', '67062674', '99943326']),
      (1234567890, ['89005924', '91819424', '93441116']),
      (2000000000, ['69279037', '90698825', '38618901']),
      (20000000000, ['65353130', '77737706', '47863826']),
    ];
    final codes = [
      for (final (algorithm, seed) in [
        ('SHA1', _seedSha1),
        ('SHA256', _seedSha256),
        ('SHA512', _seedSha512),
      ])
        OneTimeCode.parse(
          'otpauth://totp/RFC?secret=$seed&algorithm=$algorithm&digits=8',
        ),
    ];
    for (final (time, expected) in table) {
      for (final (i, code) in codes.indexed) {
        expect(code.code(_at(time)), expected[i], reason: '$time $i');
      }
    }
  });

  test('a link gives its issuer, account, algorithm, digits and period', () {
    final code = OneTimeCode.parse(
      ' otpauth://TOTP/ACME%20Co:john.doe%40email.com?secret=jbsw y3dp ehpk '
      '3pxp&Issuer=ACME+Co&algorithm=sha256&digits=8&period=60 ',
    );
    expect(code.issuer, 'ACME Co');
    expect(code.account, 'john.doe@email.com');
    expect(code.algorithm, OneTimeCodeAlgorithm.sha256);
    expect(code.digits, 8);
    expect(code.period, 60);
    // The label's issuer when the link names none.
    final labelled = OneTimeCode.parse(
      'otpauth://totp/Bank:%20emil?secret=JBSWY3DP',
    );
    expect(labelled.issuer, 'Bank');
    expect(labelled.account, 'emil');
    expect(labelled.algorithm, OneTimeCodeAlgorithm.sha1);
    expect((labelled.digits, labelled.period), (6, 30));
  });

  test('a secret alone is a code of the defaults', () {
    final alone = OneTimeCode.parse(' jbsw y3dp ehpk 3pxp ');
    final linked = OneTimeCode.parse(
      'otpauth://totp/X?secret=JBSWY3DPEHPK3PXP',
    );
    expect(alone.issuer, isNull);
    expect(alone.account, '');
    final now = _at(1765000000);
    expect(alone.code(now), linked.code(now));
    expect(alone.code(now), hasLength(6));
  });

  test('what is no TOTP code is refused with its reason', () {
    expect(
      _refused('https://example.org/?secret=JBSWY3DP'),
      OneTimeCodeProblem.notALink,
    );
    expect(
      _refused('otpauth://hotp/X?secret=JBSWY3DP&counter=1'),
      OneTimeCodeProblem.counterBased,
    );
    expect(
      _refused('otpauth://steam/X?secret=JBSWY3DP'),
      OneTimeCodeProblem.unknownKind,
    );
    expect(
      _refused('otpauth://totp/X%2?secret=JBSWY3DP'),
      OneTimeCodeProblem.notALink,
    );
    expect(
      _refused('otpauth://totp/X%FF?secret=JBSWY3DP'),
      OneTimeCodeProblem.notALink,
    );
    expect(_refused('otpauth://totp/X'), OneTimeCodeProblem.secret);
    expect(_refused('otpauth://totp/X?secret='), OneTimeCodeProblem.secret);
    expect(
      _refused('otpauth://totp/X?secret=JBSW1'),
      OneTimeCodeProblem.secret,
    );
    expect(
      _refused('otpauth://totp/X?secret=JB=SW'),
      OneTimeCodeProblem.secret,
    );
    expect(_refused(''), OneTimeCodeProblem.secret);
    expect(
      _refused('otpauth://totp/X?secret=JBSWY3DP&algorithm=MD5'),
      OneTimeCodeProblem.algorithm,
    );
    expect(
      _refused('otpauth://totp/X?secret=JBSWY3DP&digits=7'),
      OneTimeCodeProblem.digits,
    );
    expect(
      _refused('otpauth://totp/X?secret=JBSWY3DP&digits=+6'),
      OneTimeCodeProblem.digits,
    );
    expect(
      _refused('otpauth://totp/X?secret=JBSWY3DP&period=301'),
      OneTimeCodeProblem.period,
    );
    expect(
      _refused('otpauth://totp/X?secret=JBSWY3DP&period=-30'),
      OneTimeCodeProblem.period,
    );
    expect(OneTimeCode.tryParse('otpauth://hotp/X?secret=JBSWY3DP'), isNull);
  });

  // Another person's Device may write the link of a Login in a Shared
  // Area: a period of 0 seconds is refused, never divided by.
  test('a period of no seconds is refused', () {
    expect(
      _refused('otpauth://totp/X?secret=JBSWY3DP&period=0'),
      OneTimeCodeProblem.period,
    );
    expect(
      _refused('otpauth://totp/X?secret=JBSWY3DP&period=000'),
      OneTimeCodeProblem.period,
    );
  });

  test('the seconds left count down through a period', () {
    final code = OneTimeCode.parse('JBSWY3DP');
    expect(code.secondsLeft(_at(60)), 30);
    expect(code.secondsLeft(_at(61)), 29);
    expect(code.secondsLeft(_at(89)), 1);
    expect(code.code(_at(60)), code.code(_at(89)));
    expect(code.code(_at(89)), isNot(code.code(_at(90))));
    // Before 1970 counts as 1970.
    expect(code.code(_at(-5)), code.code(_at(0)));
    expect(code.secondsLeft(_at(-5)), 30);
  });

  test('the secret is not shown', () {
    final code = OneTimeCode.parse('otpauth://totp/X?secret=JBSWY3DPEHPK3PXP');
    expect(code.toString(), isNot(contains('72, 101')));
    expect(code.toString(), isNot(contains('JBSW')));
  });

  test('a link is kept as given, and a secret alone becomes one', () {
    expect(
      OneTimeCode.linkOf(
        '  otpauth://totp/X?secret=JBSWY3DP&image=x ',
        label: 'Bank',
      ),
      'otpauth://totp/X?secret=JBSWY3DP&image=x',
    );
    expect(
      OneTimeCode.linkOf(' jbsw y3dp= ', label: 'Bank: Giro & Co ü'),
      'otpauth://totp/Bank%3A%20Giro%20%26%20Co%20%C3%BC?secret=JBSWY3DP',
    );
    expect(
      () =>
          OneTimeCode.linkOf('otpauth://hotp/X?secret=JBSWY3DP', label: 'Bank'),
      throwsA(
        isA<OneTimeCodeRefused>().having(
          (e) => e.problem,
          'problem',
          OneTimeCodeProblem.counterBased,
        ),
      ),
    );
    expect(
      () => OneTimeCode.linkOf('JBSW 1', label: 'Bank'),
      throwsA(isA<OneTimeCodeRefused>()),
    );
    // A Login keeps one line: a link across two is refused, a secret
    // across two is joined.
    expect(
      () => OneTimeCode.linkOf(
        'otpauth://totp/X?secret=JBSW\nY3DP',
        label: 'Bank',
      ),
      throwsA(
        isA<OneTimeCodeRefused>().having(
          (e) => e.problem,
          'problem',
          OneTimeCodeProblem.notALink,
        ),
      ),
    );
    expect(
      OneTimeCode.linkOf('JBSW\r\nY3DP', label: 'Bank'),
      'otpauth://totp/Bank?secret=JBSWY3DP',
    );
  });

  // utf8.decode leaves out a byte order mark at the start; the Rust core
  // does so too, so a link reads the same in both.
  test('a byte order mark at the start of a part is left out', () {
    final code = OneTimeCode.parse(
      'otpauth://totp/%EF%BB%BFBank:emil?%EF%BB%BFsecret=JBSWY3DP',
    );
    expect(code.issuer, 'Bank');
    expect(
      OneTimeCode.parse('otpauth://totp/X?secret=JBSWY3DP&issuer=A%EF%BB%BFB')
          .issuer,
      'A\uFEFFB',
    );
  });

  test('a Login gives the code of its link', () {
    final store = ticking();
    final logins = Logins(store);
    final id = Notes(store).capture('Bank').id;
    expect(logins.oneTimeCodeOf(id), isNull);
    logins.make(id);
    expect(logins.oneTimeCodeOf(id), isNull);
    logins.setOneTimeCode(
      id,
      OneTimeCode.linkOf('JBSWY3DPEHPK3PXP', label: 'Bank'),
    );
    expect(logins.oneTimeCodeOf(id)?.account, 'Bank');
    // A link no code is computed of stays on the Login, and gives none.
    logins.setOneTimeCode(id, 'otpauth://hotp/X?secret=JBSWY3DP');
    expect(logins.oneTimeCodeOf(id), isNull);
    expect(logins.byNote(id)?.oneTimeCode, 'otpauth://hotp/X?secret=JBSWY3DP');
  });

  test('a Login made of a text gives the code of its otp line', () {
    final store = ticking();
    final logins = Logins(store);
    final id = Notes(store).capture('Bank\notp: jbsw y3dp').id;
    logins.make(id);
    final code = logins.oneTimeCodeOf(id);
    final now = _at(1765000000);
    expect(code?.code(now), OneTimeCode.parse('JBSWY3DP').code(now));
  });
}
