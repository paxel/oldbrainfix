import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:pointycastle/api.dart' show PublicKeyParameter;
import 'package:pointycastle/digests/sha256.dart';
import 'package:pointycastle/ecc/api.dart';
import 'package:pointycastle/ecc/curves/secp256r1.dart';
import 'package:pointycastle/signers/ecdsa_signer.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;
import 'shared_areas_test.dart' show exchange, ticking;

/// The bytes of the hex [text], spaces left out.
Uint8List hex(String text) {
  final digits = text.replaceAll(RegExp(r'\s'), '');
  return Uint8List.fromList([
    for (var i = 0; i < digits.length; i += 2)
      int.parse(digits.substring(i, i + 2), radix: 16),
  ]);
}

String hexOf(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// RFC 6979 A.2.5: the P-256 key pair of its vectors, copied from the
/// RFC's text.
const rfcKey =
    'C9AFA9D845BA75166B5C215767B1D6934E50C3DB36E89B127B8A622B120F6721';
const rfcUx =
    '60FED4BA255A9D31C961EB74C6356D68C049B8923B61FA6CE669622E60F29FB6';
const rfcUy =
    '7903FE1008B8BC99A41AE9E95628BC64F2F1B20C2D7E9F5177A3C294D4462299';

/// The credential id 00 01 … 0f.
final fixedId = Uint8List.fromList(List.generate(16, (i) => i));
const fixedIdText = 'AAECAwQFBgcICQoLDA0ODw';

/// SHA-256 of `example.com`, as `sha256sum` gives it.
const exampleHash =
    'a379a6f6eeafb9a55e378c118034e2751e682fab9f2d30ab13d2125586ce1947';

/// The COSE_Key of the RFC's public key, written out by RFC 9053's
/// layout: a map of 5, 1: 2 (EC2), 3: -7 (ES256), -1: 1 (P-256),
/// -2: x and -3: y as byte strings of 32.
const coseHex = 'a5 01 02 03 26 20 01 21 58 20 $rfcUx 22 58 20 $rfcUy';

/// A source of random bytes that hands out [draws] in turn.
Uint8List Function(int) draws(List<List<int>> draws) {
  var i = 0;
  return (length) {
    final draw = draws[i++];
    expect(draw, hasLength(length));
    return Uint8List.fromList(draw);
  };
}

/// Whether [der] is a valid ECDSA-SHA256 signature of [message] by the
/// P-256 [publicKey], as pointycastle's verifier reads it.
bool verifies(Uint8List publicKey, List<int> message, Uint8List der) {
  final curve = ECCurve_secp256r1();
  final point = curve.curve.decodePoint(publicKey);
  // The DER of two INTEGERs, each short.
  expect(der[0], 0x30);
  final rLength = der[3];
  final r = BigInt.parse(hexOf(der.sublist(4, 4 + rLength)), radix: 16);
  final s = BigInt.parse(hexOf(der.sublist(6 + rLength)), radix: 16);
  final verifier = ECDSASigner(SHA256Digest())
    ..init(false, PublicKeyParameter<ECPublicKey>(ECPublicKey(point, curve)));
  return verifier.verifySignature(
    Uint8List.fromList(message),
    ECSignature(r, s),
  );
}

void main() {
  group('CBOR', () {
    // RFC 8949 Appendix A.
    final vectors = <Object, String>{
      0: '00',
      1: '01',
      10: '0a',
      23: '17',
      24: '1818',
      25: '1819',
      100: '1864',
      1000: '1903e8',
      1000000: '1a000f4240',
      1000000000000: '1b000000e8d4a51000',
      -1: '20',
      -10: '29',
      -100: '3863',
      -1000: '3903e7',
      -9223372036854775808: '3b7fffffffffffffff',
      '': '60',
      'a': '6161',
      'IETF': '6449455446',
      '"\\': '62225c',
      'ü': '62c3bc',
      '水': '63e6b0b4',
      '\u{10151}': '64f0908591',
    };
    for (final MapEntry(key: value, value: bytes) in vectors.entries) {
      test('$value', () {
        expect(hexOf(PasskeyBytes.cbor(value)), bytes);
      });
    }

    test('byte strings and maps', () {
      expect(hexOf(PasskeyBytes.cbor(Uint8List(0))), '40');
      expect(hexOf(PasskeyBytes.cbor(hex('01020304'))), '4401020304');
      expect(hexOf(PasskeyBytes.cbor(<Object, Object>{})), 'a0');
      expect(hexOf(PasskeyBytes.cbor({1: 2, 3: 4})), 'a201020304');
      expect(
        hexOf(
          PasskeyBytes.cbor({'a': 'A', 'b': 'B', 'c': 'C', 'd': 'D', 'e': 'E'}),
        ),
        'a56161614161626142616361436164614461656145',
      );
    });

    test('map keys go in CTAP2 canonical order', () {
      // Major type first, then length, then bytes: 1, 3, 24, -1, -25,
      // "b", "aa", whatever order they were given in.
      final map = {'aa': 0, -25: 0, 'b': 0, 24: 0, -1: 0, 3: 0, 1: 0};
      expect(
        hexOf(PasskeyBytes.cbor(map)),
        'a7 0100 0300 181800 2000 381800 616200 62616100'.replaceAll(' ', ''),
      );
    });

    test('anything else is refused', () {
      expect(() => PasskeyBytes.cbor(1.5), throwsArgumentError);
      expect(() => PasskeyBytes.cbor([1]), throwsArgumentError);
      expect(() => PasskeyBytes.cbor({1: null}), throwsArgumentError);
    });
  });

  group('the bytes of a fixed key', () {
    final passkey = Passkey(
      id: fixedIdText,
      rpId: 'example.com',
      userHandle: hex('75736572'),
      userName: 'emil@example.org',
      created: DateTime.utc(2026, 3, 1, 9),
      privateKey: hex(rfcKey),
    );

    test('the public key is the RFC\'s', () {
      expect(hexOf(passkey.publicKey), '04$rfcUx$rfcUy'.toLowerCase());
      expect(passkey.rawId, fixedId);
    });

    test('its COSE_Key', () {
      expect(
        hexOf(PasskeyBytes.coseKey(passkey.publicKey)),
        hexOf(hex(coseHex)),
      );
    });

    test('the authenticatorData of making it and of a sign-in', () {
      final made = PasskeyBytes.authenticatorData(
        rpId: 'example.com',
        flags: PasskeyFlags.created,
        credentialId: fixedId,
        publicKey: passkey.publicKey,
      );
      expect(PasskeyFlags.created, 0x5d);
      expect(
        hexOf(made),
        hexOf(
          hex(
            '$exampleHash 5d 00000000 '
            '00000000000000000000000000000000 0010 '
            '000102030405060708090a0b0c0d0e0f $coseHex',
          ),
        ),
      );
      expect(PasskeyFlags.asserted, 0x1d);
      expect(
        hexOf(
          PasskeyBytes.authenticatorData(
            rpId: 'example.com',
            flags: PasskeyFlags.asserted,
          ),
        ),
        '${exampleHash}1d00000000',
      );
    });

    test('the attestationObject has no attestation', () {
      final made = PasskeyBytes.authenticatorData(
        rpId: 'example.com',
        flags: PasskeyFlags.created,
        credentialId: fixedId,
        publicKey: passkey.publicKey,
      );
      expect(made, hasLength(148));
      // {"fmt": "none", "attStmt": {}, "authData": h'…'}, the keys by
      // length.
      expect(
        hexOf(PasskeyBytes.attestationObject(made)),
        'a3 63 666d74 64 6e6f6e65 67 61747453746d74 a0 '
                    '68 6175746844617461 58 94'
                .replaceAll(' ', '') +
            hexOf(made),
      );
    });

    test('its SubjectPublicKeyInfo', () {
      expect(
        hexOf(PasskeyBytes.subjectPublicKeyInfo(passkey.publicKey)),
        hexOf(
          hex(
            '3059 3013 0607 2a8648ce3d0201 0608 2a8648ce3d030107 '
            '0342 00 04 $rfcUx $rfcUy',
          ),
        ),
      );
    });

    test('the signature of "sample" is RFC 6979\'s, deterministic', () {
      final signature = passkey.sign(utf8.encode('sample'));
      // A.2.5, SHA-256, "sample": r and s both with the high bit set.
      expect(
        hexOf(signature),
        hexOf(
          hex(
            '3046 0221 00 '
            'EFD48B2AACB6A8FD1140DD9CD45E81D69D2C877B56AAF991C34D0EA84EAF3716 '
            '0221 00 '
            'F7CB1C942D657C41D436C7A1B6E29F65F3E900DBB9AFF4064DC4AB2F843ACDA8',
          ),
        ),
      );
      // "test": s starts with 0x01, so it goes without a zero byte.
      expect(
        hexOf(passkey.sign(utf8.encode('test'))),
        hexOf(
          hex(
            '3045 0221 00 '
            'F1ABB023518351CD71D881567B1EA663ED3EFCF6C5132B354F28D3B0B7D38367 '
            '0220 '
            '019F4113742A2B14BD25926B49C649155F267E60D3814B4C0CC84250E46F0083',
          ),
        ),
      );
      expect(
        verifies(passkey.publicKey, utf8.encode('sample'), signature),
        isTrue,
      );
    });

    test('DER integers keep their fewest bytes', () {
      expect(
        hexOf(PasskeyBytes.derSignature(BigInt.from(0x7f), BigInt.from(0x80))),
        '3007'
        '02017f'
        '02020080',
      );
      expect(
        hexOf(PasskeyBytes.derSignature(BigInt.zero, BigInt.one)),
        '3006'
        '020100'
        '020101',
      );
    });

    test('clientDataJSON in the spec\'s order and escaping', () {
      expect(
        PasskeyBytes.clientDataJson(
          type: 'webauthn.get',
          challenge: hex('fbff'),
          origin: 'https://a"b\\c\n',
        ),
        '{"type":"webauthn.get","challenge":"-_8",'
        '"origin":"https://a\\"b\\\\c\\u000a","crossOrigin":false}',
      );
    });
  });

  group('the stored value', () {
    test('goes back to the same passkey', () {
      final passkey = Passkey(
        id: fixedIdText,
        rpId: 'Example.com ',
        userHandle: hex('fbff00'),
        userName: 'Emil',
        userDisplayName: 'Emil Ü',
        created: DateTime.utc(2026, 3, 1, 9, 0, 0, 5),
        privateKey: hex(rfcKey),
      );
      expect(
        passkey.value,
        '{"created":"2026-03-01T09:00:00.005Z",'
        '"privateKey":"ya-p2EW6dRZrXCFXZ7HWk05Qw9s26JsSe4piKxIPZyE",'
        '"rpId":"example.com","userDisplayName":"Emil Ü",'
        '"userHandle":"-_8A","userName":"Emil"}',
      );
      final back = Passkey.parse(fixedIdText, passkey.value);
      expect(back, isNotNull);
      expect(back?.value, passkey.value);
      expect(back?.publicKey, passkey.publicKey);
      expect(back?.userHandle, hex('fbff00'));
      expect(back?.created, DateTime.utc(2026, 3, 1, 9, 0, 0, 5));
      expect(passkey.toString(), isNot(contains('ya-p2EW6')));
    });

    test('a broken one is no passkey, and nothing throws', () {
      final good = jsonDecode(
        Passkey(
          id: fixedIdText,
          rpId: 'example.com',
          userHandle: hex('01'),
          userName: 'emil',
          created: DateTime.utc(2026, 3, 1),
          privateKey: hex(rfcKey),
        ).value,
      ) as Map<String, Object?>;
      String changed(String key, Object? value) =>
          jsonEncode({...good, key: value}..removeWhere((_, v) => v == null));
      final n = ECCurve_secp256r1().n;
      String key(BigInt v) => base64Url
          .encode(hex(v.toRadixString(16).padLeft(64, '0')))
          .replaceAll('=', '');
      for (final value in [
        null,
        '',
        'no json',
        '[]',
        '"text"',
        changed('rpId', null),
        changed('rpId', ''),
        changed('rpId', 7),
        changed('rpId', 'example.com\nx'),
        changed('rpId', 'example.com/x'),
        changed('rpId', 'a b'),
        changed('userHandle', null),
        changed('userHandle', ''),
        changed('userHandle', 'a+b/'),
        changed('userHandle', base64Url.encode(Uint8List(65))),
        changed('userName', null),
        changed('userDisplayName', 3),
        changed('privateKey', null),
        changed('privateKey', 'AAAA'),
        changed('privateKey', key(BigInt.zero)),
        changed('privateKey', key(n)),
        changed('created', null),
        changed('created', 'yesterday'),
        changed('created', '2026-03-01T09:00:00'),
      ]) {
        expect(Passkey.parse(fixedIdText, value), isNull, reason: value);
      }
      for (final id in [
        '',
        'AAECAwQFBgcICQoLDA0ODw==',
        'a/b',
        'AAECAwQFBgcICQoLDA0ODx',
      ]) {
        expect(Passkey.parse(id, jsonEncode(good)), isNull, reason: id);
      }
      expect(Passkey.parse(fixedIdText, jsonEncode(good)), isNotNull);
      expect(
        Passkey.parse(fixedIdText, jsonEncode({...good, 'later': 1})),
        isNotNull,
      );
    });
  });

  group('the request JSON', () {
    final creation = {
      'rp': {'id': 'example.com', 'name': 'Example'},
      'user': {'id': 'dXNlcg', 'name': 'emil', 'displayName': 'Emil'},
      'challenge': 'Y2hhbGxlbmdl',
      'pubKeyCredParams': [
        {'type': 'public-key', 'alg': -8},
        {'type': 'public-key', 'alg': -7},
        {'type': 'public-key', 'alg': -257},
      ],
      'excludeCredentials': [
        {'type': 'public-key', 'id': 'AAECAwQFBgcICQoLDA0ODw=='},
        {'type': 'public-key', 'id': 'not base64!'},
      ],
      'authenticatorSelection': {'residentKey': 'required'},
      'attestation': 'direct',
    };

    test('a creation is read', () {
      final options = PasskeyCreationOptions.parse(jsonEncode(creation));
      expect(options.rpId, 'example.com');
      expect(options.userHandle, utf8.encode('user'));
      expect(options.userName, 'emil');
      expect(options.userDisplayName, 'Emil');
      expect(options.challenge, utf8.encode('challenge'));
      expect(options.excludeCredentials, [fixedIdText]);
      expect(
        options.clientDataJson('https://example.com'),
        '{"type":"webauthn.create","challenge":"Y2hhbGxlbmdl",'
        '"origin":"https://example.com","crossOrigin":false}',
      );
    });

    test('a site without ES256 is refused', () {
      final without = {
        ...creation,
        'pubKeyCredParams': [
          {'type': 'public-key', 'alg': -257},
          {'type': 'public-key', 'alg': -8},
        ],
      };
      expect(
        () => PasskeyCreationOptions.parse(jsonEncode(without)),
        throwsA(
          isA<PasskeyRefused>().having(
            (r) => r.problem,
            'problem',
            PasskeyProblem.noEs256,
          ),
        ),
      );
      // None named is ES256 and RS256 by the spec.
      final none = {...creation, 'pubKeyCredParams': <Object>[]};
      expect(
        PasskeyCreationOptions.parse(jsonEncode(none)).rpId,
        'example.com',
      );
    });

    test('without rp.id the https origin names the site', () {
      final bare = {
        ...creation,
        'rp': {'name': 'Example'},
      };
      expect(
        PasskeyCreationOptions.parse(
          jsonEncode(bare),
          origin: 'https://Login.Example.com:8443',
        ).rpId,
        'login.example.com',
      );
      // An rpId is a host alone: it becomes a Login's address and name.
      for (final id in ['example.com\nsite: x', 'a/b', 'a b', 'x@y', 'x:1']) {
        expect(
          () => PasskeyCreationOptions.parse(
            jsonEncode({
              ...creation,
              'rp': {'id': id},
            }),
          ),
          throwsA(isA<PasskeyRefused>()),
          reason: id,
        );
      }
      for (final origin in [null, 'android:apk-key-hash:abc', 'http://x.org']) {
        expect(
          () => PasskeyCreationOptions.parse(jsonEncode(bare), origin: origin),
          throwsA(isA<PasskeyRefused>()),
        );
      }
    });

    test('what is no such request is refused', () {
      for (final json in [
        'no json',
        '[]',
        jsonEncode({...creation, 'user': null}),
        jsonEncode({...creation, 'challenge': null}),
        jsonEncode({...creation, 'challenge': 'a+b'}),
        jsonEncode({
          ...creation,
          'user': {'id': '', 'name': 'emil'},
        }),
        jsonEncode({
          ...creation,
          'user': {'id': 'dXNlcg', 'name': 3},
        }),
        jsonEncode({...creation, 'pubKeyCredParams': 'ES256'}),
        jsonEncode({...creation, 'excludeCredentials': 'all'}),
      ]) {
        expect(
          () => PasskeyCreationOptions.parse(json),
          throwsA(
            isA<PasskeyRefused>().having(
              (r) => r.problem,
              'problem',
              PasskeyProblem.notOptions,
            ),
          ),
          reason: json,
        );
      }
    });

    test('a sign-in is read', () {
      final options = PasskeyRequestOptions.parse(
        jsonEncode({
          'rpId': 'Example.com',
          'challenge': 'Y2hhbGxlbmdl',
          'allowCredentials': [
            {'type': 'public-key', 'id': fixedIdText},
          ],
          'userVerification': 'preferred',
        }),
      );
      expect(options.rpId, 'example.com');
      expect(options.allowCredentials, [fixedIdText]);
      expect(
        options.clientDataJson('android:apk-key-hash:abc'),
        '{"type":"webauthn.get","challenge":"Y2hhbGxlbmdl",'
        '"origin":"android:apk-key-hash:abc","crossOrigin":false}',
      );
      expect(
        () => PasskeyRequestOptions.parse('{"rpId":"example.com"}'),
        throwsA(isA<PasskeyRefused>()),
      );
    });
  });

  group('in the store', () {
    late DateTime Function() clock;
    late Store store;
    late Passkeys passkeys;

    setUp(() {
      clock = ticking();
      store = device(clock, 'Ann');
      passkeys = Passkeys(store);
    });

    final hash = Uint8List.fromList(List.generate(32, (i) => 0xa0 + i % 16));

    /// A Login of [text] made from a Plain Note.
    String login(Store store, String text, {String? place}) {
      final id = Notes(store).capture(text, place: place).id;
      Logins(store).make(id);
      return id;
    }

    PasskeyRegistration make(
      String rpId,
      String userName, {
      List<int> handle = const [1],
      List<int>? id,
      Store? on,
    }) => Passkeys(on ?? store).create(
      rpId: rpId,
      userHandle: Uint8List.fromList(handle),
      userName: userName,
      displayName: 'Emil',
      clientDataHash: hash,
      random: draws([id ?? fixedId, hex(rfcKey)]),
    );

    test('a passkey goes into the Login of its username and site', () {
      final amazon = login(
        store,
        'Example\nuser: Emil@Example.org\nhttps://www.example.com/login',
      );
      login(store, 'Other\nuser: emil@example.org\nhttps://other.org');
      login(store, 'Other user\nuser: ben\nhttps://example.com');
      final made = make('Example.COM', ' emil@example.org ');
      expect(made.noteId, amazon);
      expect(made.credentialId, fixedIdText);
      expect(Logins(store).byNote(amazon)?.passkeys, [fixedIdText]);
      final value = store.current(amazon, LoginKeys.passkey(fixedIdText));
      final held = Passkey.parse(fixedIdText, value);
      expect(held?.rpId, 'example.com');
      expect(held?.userName, ' emil@example.org ');
      expect(held?.userDisplayName, 'Emil');
      expect(held?.created.isUtc, isTrue);
      expect(held?.publicKey, hex('04$rfcUx$rfcUy'));
      expect(made.clientDataJson, isNull);
      expect(
        made.publicKey,
        PasskeyBytes.subjectPublicKeyInfo(hex('04$rfcUx$rfcUy')),
      );
      expect(
        made.authenticatorData,
        PasskeyBytes.authenticatorData(
          rpId: 'example.com',
          flags: PasskeyFlags.created,
          credentialId: fixedId,
          publicKey: hex('04$rfcUx$rfcUy'),
        ),
      );
    });

    test('without one a new Login in Unsorted is made', () {
      final trashed = login(store, 'Old\nuser: emil\nhttps://example.com');
      Notes(store).trash(trashed);
      final plain = login(store, 'Plain\nuser: emil\nhttps://example.com');
      Logins(store).toPlain(plain);
      final made = make('example.com', 'emil');
      expect(made.noteId, isNot(anyOf(trashed, plain)));
      final note = Notes(store).byId(made.noteId);
      expect(note?.text, 'example.com');
      expect(note?.place, isNull);
      expect(note?.spawned, isFalse);
      final held = Logins(store).byNote(made.noteId);
      expect(held?.username, 'emil');
      expect(held?.addresses, ['https://example.com']);
      expect(held?.passkeys, [fixedIdText]);
      // An empty username makes a Login without one.
      final nameless = make('example.com', ' ', id: List.filled(16, 9));
      expect(Logins(store).byNote(nameless.noteId)?.username, isNull);
      // A name of more than one line is no username: the field holds one.
      final lines = make('example.com', 'a\nb', id: List.filled(16, 8));
      expect(lines.noteId, isNot(nameless.noteId));
      expect(Logins(store).byNote(lines.noteId)?.username, isNull);
      expect(
        Passkey.parse(
          lines.credentialId,
          store.current(lines.noteId, LoginKeys.passkey(lines.credentialId)),
        )?.userName,
        'a\nb',
      );
    });

    test('a passkey of the same site and account is replaced', () {
      final first = make('example.com', 'emil');
      final other = make(
        'example.com',
        'emil',
        handle: [2],
        id: List.filled(16, 1),
      );
      final again = make('example.com', 'emil', id: List.filled(16, 2));
      expect({first.noteId, other.noteId, again.noteId}, hasLength(1));
      expect(
        store.current(first.noteId, LoginKeys.passkey(fixedIdText)),
        isNull,
      );
      expect(
        Logins(store).byNote(first.noteId)?.passkeys,
        [other.credentialId, again.credentialId]..sort(),
      );
    });

    test('a site excluding one held is refused', () {
      make('example.com', 'emil');
      expect(
        () => passkeys.create(
          rpId: 'example.com',
          userHandle: hex('02'),
          userName: 'emil',
          clientDataHash: hash,
          excludeCredentials: ['AAECAwQFBgcICQoLDA0ODw=='],
          random: draws([List.filled(16, 7), hex(rfcKey)]),
        ),
        throwsA(
          isA<PasskeyRefused>().having(
            (r) => r.problem,
            'problem',
            PasskeyProblem.excluded,
          ),
        ),
      );
      // Excluded for another site only, it is made.
      passkeys.create(
        rpId: 'other.org',
        userHandle: hex('02'),
        userName: 'emil',
        clientDataHash: hash,
        excludeCredentials: [fixedIdText],
        random: draws([List.filled(16, 7), hex(rfcKey)]),
      );
    });

    test('one hash or one clientDataJSON', () {
      expect(
        () => passkeys.create(
          rpId: 'example.com',
          userHandle: hex('01'),
          userName: 'emil',
        ),
        throwsArgumentError,
      );
      expect(
        () => passkeys.create(
          rpId: 'example.com',
          userHandle: hex('01'),
          userName: 'emil',
          clientDataHash: Uint8List(31),
        ),
        throwsArgumentError,
      );
    });

    test('the offers for a site, newest first', () {
      final a = make('example.com', 'emil');
      final b = make('example.com', 'ben', handle: [2], id: List.filled(16, 1));
      make('other.org', 'emil', id: List.filled(16, 2));
      final trashed = make(
        'example.com',
        'cleo',
        handle: [3],
        id: List.filled(16, 3),
      );
      Notes(store).trash(trashed.noteId);
      final merged = make(
        'example.com',
        'dora',
        handle: [4],
        id: List.filled(16, 4),
      );
      // As a version before obf-1236 merged any Kinds.
      store.append(merged.noteId, NoteKeys.merged, a.noteId);
      final plain = make(
        'example.com',
        'eve',
        handle: [5],
        id: List.filled(16, 5),
      );
      Logins(store).toPlain(plain.noteId);
      final offers = passkeys.forRp('EXAMPLE.com');
      expect(offers.map((o) => o.credentialId), [
        b.credentialId,
        a.credentialId,
      ]);
      expect(offers.first.noteId, b.noteId);
      expect(offers.first.name, 'example.com');
      expect(offers.first.userName, 'ben');
      expect(offers.first.userDisplayName, 'Emil');
      expect(
        passkeys
            .forRp('example.com', allowCredentials: ['$fixedIdText==', 'x!'])
            .map((o) => o.credentialId),
        [fixedIdText],
      );
      expect(passkeys.forRp('example.org'), isEmpty);
    });

    test('a passkey of a pending set shown is neither offered nor used', () {
      final note = login(store, 'Example\nuser: emil\nhttps://example.com');
      final planted = Passkey(
        id: fixedIdText,
        rpId: 'example.com',
        userHandle: hex('01'),
        userName: 'emil',
        created: DateTime.utc(2026, 3, 2),
        privateKey: hex(rfcKey),
      );
      final set = store.openPending('ai-task', shown: true);
      store.draftPending(
        set,
        note,
        LoginKeys.passkey(fixedIdText),
        planted.value,
      );
      expect(
        store.current(note, LoginKeys.passkey(fixedIdText)),
        planted.value,
      );
      expect(passkeys.forRp('example.com'), isEmpty);
      expect(
        passkeys.assertion(
          credentialId: fixedIdText,
          rpId: 'example.com',
          clientDataHash: hash,
        ),
        isNull,
      );
    });

    test('a sign-in signs authenticatorData and the hash', () {
      final made = make('example.com', 'emil');
      final signed = passkeys.assertion(
        credentialId: fixedIdText,
        rpId: 'example.com',
        clientDataHash: hash,
      );
      expect(signed, isNotNull);
      final data = signed?.authenticatorData ?? Uint8List(0);
      expect(hexOf(data), '${exampleHash}1d00000000');
      final message = [...data, ...hash];
      final signature = signed?.signature ?? Uint8List(0);
      expect(verifies(hex('04$rfcUx$rfcUy'), message, signature), isTrue);
      // RFC 6979: the same bytes signed again give the same signature.
      final held = Passkey.parse(
        fixedIdText,
        store.current(made.noteId, LoginKeys.passkey(fixedIdText)),
      );
      expect(held?.sign(message), signature);
      expect(signed?.userHandle, hex('01'));
      expect(signed?.credentialId, fixedIdText);
    });

    test('a sign-in needs the site, a Login and the log', () {
      final made = make('example.com', 'emil');
      PasskeyAssertion? sign(String rpId, {String id = fixedIdText}) => passkeys
          .assertion(credentialId: id, rpId: rpId, clientDataHash: hash);
      expect(sign('example.com'), isNotNull);
      expect(sign('evil.com'), isNull);
      expect(sign('example.com', id: 'AAECAwQFBgcICQoLDA0OEA'), isNull);
      expect(sign('example.com', id: '!'), isNull);
      Logins(store).toPlain(made.noteId);
      expect(sign('example.com'), isNull);
      Logins(store).make(made.noteId);
      expect(sign('example.com'), isNotNull);
      Notes(store).trash(made.noteId);
      expect(sign('example.com'), isNull);
      Notes(store).restore(made.noteId);
      final other = login(store, 'Other\nuser: x\nhttps://other.org');
      // As a version before obf-1236 merged any Kinds.
      store.append(made.noteId, NoteKeys.merged, other);
      expect(sign('example.com'), isNull);
    });

    test('the responses as Credential Manager takes them', () {
      final made = passkeys.createFor(
        PasskeyCreationOptions.parse(
          jsonEncode({
            'rp': {'id': 'example.com'},
            'user': {'id': 'AQ', 'name': 'emil', 'displayName': 'Emil'},
            'challenge': 'Y2hhbGxlbmdl',
            'pubKeyCredParams': [
              {'type': 'public-key', 'alg': -7},
            ],
          }),
        ),
        origin: 'https://example.com',
        random: draws([fixedId, hex(rfcKey)]),
      );
      final clientData =
          '{"type":"webauthn.create","challenge":"Y2hhbGxlbmdl",'
          '"origin":"https://example.com","crossOrigin":false}';
      expect(made.clientDataJson, clientData);
      String b64(List<int> bytes) =>
          base64Url.encode(bytes).replaceAll('=', '');
      expect(jsonDecode(made.responseJson), {
        'authenticatorAttachment': 'platform',
        'clientExtensionResults': <String, Object?>{},
        'id': fixedIdText,
        'rawId': fixedIdText,
        'response': {
          'attestationObject': b64(made.attestationObject),
          'authenticatorData': b64(made.authenticatorData),
          'clientDataJSON': b64(utf8.encode(clientData)),
          'publicKey': b64(made.publicKey),
          'publicKeyAlgorithm': -7,
          'transports': ['internal', 'hybrid'],
        },
        'type': 'public-key',
      });

      final request = PasskeyRequestOptions.parse(
        jsonEncode({
          'rpId': 'example.com',
          'challenge': 'Y2hhbGxlbmdl',
          'allowCredentials': [
            {'type': 'public-key', 'id': fixedIdText},
          ],
        }),
      );
      final signed = passkeys.assertionFor(
        request,
        fixedIdText,
        origin: 'https://example.com',
      );
      final getData = request.clientDataJson('https://example.com');
      expect(signed?.clientDataJson, getData);
      final message = [
        ...?signed?.authenticatorData,
        ...sha256.convert(utf8.encode(getData)).bytes,
      ];
      expect(
        verifies(
          hex('04$rfcUx$rfcUy'),
          message,
          signed?.signature ?? Uint8List(0),
        ),
        isTrue,
      );
      expect(jsonDecode(signed?.responseJson ?? ''), {
        'authenticatorAttachment': 'platform',
        'clientExtensionResults': <String, Object?>{},
        'id': fixedIdText,
        'rawId': fixedIdText,
        'response': {
          'authenticatorData': b64(hex('${exampleHash}1d00000000')),
          'clientDataJSON': b64(utf8.encode(getData)),
          'signature': b64(signed?.signature ?? const []),
          'userHandle': 'AQ',
        },
        'type': 'public-key',
      });
      // With the browser's hash, the browser puts its own clientDataJSON
      // in place of `{}`.
      final browser = passkeys.assertionFor(
        request,
        fixedIdText,
        clientDataHash: hash,
      );
      final response = jsonDecode(browser?.responseJson ?? '') as Map;
      expect((response['response'] as Map)['clientDataJSON'], 'e30');
      // Not in the allow list.
      expect(
        passkeys.assertionFor(
          PasskeyRequestOptions(
            rpId: 'example.com',
            challenge: hex('00'),
            allowCredentials: const ['AQ'],
          ),
          fixedIdText,
          clientDataHash: hash,
        ),
        isNull,
      );
    });

    test('a Login this Device may not change is refused', () {
      final ben = device(clock, 'Ben');
      final area = store.share(Places(store).addArea('Household').id);
      exchange(ben, store, inviting: Invite(area, role: AreaRole.member));
      final shared = login(
        store,
        'Example\nuser: emil\nhttps://example.com',
        place: area,
      );
      exchange(ben, store);
      expect(Logins(ben).byNote(shared), isNotNull);
      expect(() => make('example.com', 'emil', on: ben), throwsStateError);
      expect(Logins(ben).byNote(shared)?.passkeys, isEmpty);
      // His own Login of the same site and name is taken first.
      final his = login(ben, 'Mine\nuser: emil\nhttps://example.com');
      expect(make('example.com', 'emil', on: ben).noteId, his);
    });

    test('a passkey a Member plants on another\'s Login is not used', () {
      final ben = device(clock, 'Ben');
      final area = store.share(Places(store).addArea('Household').id);
      exchange(ben, store, inviting: Invite(area, role: AreaRole.member));
      final shared = login(
        store,
        'Example\nuser: emil\nhttps://example.com',
        place: area,
      );
      exchange(ben, store);
      // As a modified app would, newer than anything of Ann's.
      final planted = Passkey(
        id: fixedIdText,
        rpId: 'example.com',
        userHandle: hex('01'),
        userName: 'emil',
        created: DateTime.utc(2030),
        privateKey: hex(rfcKey),
      );
      ben.append(
        shared,
        LoginKeys.passkey(fixedIdText),
        planted.value,
        date: DateTime.utc(2030),
      );
      exchange(ben, store);
      expect(
        store.allEntries().any(
          (e) => e.field == LoginKeys.passkey(fixedIdText),
        ),
        isTrue,
      );
      expect(passkeys.forRp('example.com'), isEmpty);
      expect(
        passkeys.assertion(
          credentialId: fixedIdText,
          rpId: 'example.com',
          clientDataHash: hash,
        ),
        isNull,
      );
    });
  });
}
