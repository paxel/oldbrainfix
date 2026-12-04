import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/api.dart' show PrivateKeyParameter;
import 'package:pointycastle/digests/sha256.dart';
import 'package:pointycastle/ecc/api.dart';
import 'package:pointycastle/ecc/curves/secp256r1.dart';
import 'package:pointycastle/macs/hmac.dart';
import 'package:pointycastle/signers/ecdsa_signer.dart';

import 'checklists.dart';
import 'logins.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'store.dart';

/// The COSE algorithm of every passkey made here: ES256, ECDSA on P-256
/// over SHA-256 (obf-1198, ADR 0068).
const passkeyAlgorithm = -7;

/// The flags of authenticatorData (WebAuthn level 3, 6.1): user present,
/// user verified, backup eligible, backed up and attested credential
/// data. A passkey here syncs end to end with its Login, so it is
/// eligible and backed up from the start; the app asks for the
/// fingerprint, the face or the PIN before every use (obf-1197).
abstract final class PasskeyFlags {
  static const userPresent = 0x01;
  static const userVerified = 0x04;
  static const backupEligible = 0x08;
  static const backedUp = 0x10;
  static const attested = 0x40;

  /// The flags of a passkey made: 0x5D.
  static const created =
      userPresent | userVerified | backupEligible | backedUp | attested;

  /// The flags of a sign-in: 0x1D.
  static const asserted =
      userPresent | userVerified | backupEligible | backedUp;
}

/// A passkey as a Login holds it (obf-1198, ADR 0068), under
/// [LoginKeys.passkey] of its credential id: the site it is for, the
/// account there, and the P-256 key it signs with. The key is never
/// handed out, nor shown by [toString]; it lies only in [value].
class Passkey {
  /// The credential id, base64url without padding, as the field's key
  /// holds it.
  final String id;

  /// The site's id, a domain in lower case.
  final String rpId;

  /// The account's id at the site (`user.id`), 1 to 64 bytes.
  final Uint8List userHandle;

  /// The account's name at the site (`user.name`), as the site gave it.
  final String userName;

  /// The account's name to show (`user.displayName`); null for none.
  final String? userDisplayName;

  /// When it was made, in UTC.
  final DateTime created;

  final BigInt _key;

  Passkey._(
    this._key, {
    required this.id,
    required this.rpId,
    required this.userHandle,
    required this.userName,
    required this.userDisplayName,
    required this.created,
  });

  /// A passkey of the private key [privateKey], 32 bytes big-endian, a
  /// number from 1 to the order of P-256 less 1. Refused when [id] is no
  /// credential id, base64url without padding of 1 to 1023 bytes, when
  /// [userHandle] is not 1 to 64 bytes or [rpId] empty.
  factory Passkey({
    required String id,
    required String rpId,
    required Uint8List userHandle,
    required String userName,
    String? userDisplayName,
    required DateTime created,
    required Uint8List privateKey,
  }) {
    final raw = _unbase64(id);
    if (raw == null || raw.isEmpty || raw.length > 1023 || _base64(raw) != id) {
      throw ArgumentError.value(id, 'id', 'no credential id');
    }
    if (userHandle.isEmpty || userHandle.length > 64) {
      throw ArgumentError.value(userHandle, 'userHandle', 'not 1 to 64 bytes');
    }
    final site = _site(rpId);
    if (!_isSite(site)) throw ArgumentError.value(rpId, 'rpId', 'no site');
    final key = _scalar(privateKey);
    if (key == null) {
      throw ArgumentError.value('…', 'privateKey', 'no P-256 private key');
    }
    return Passkey._(
      key,
      id: id,
      rpId: site,
      userHandle: Uint8List.fromList(userHandle),
      userName: userName,
      userDisplayName: userDisplayName,
      created: created.toUtc(),
    );
  }

  /// The passkey the field [LoginKeys.passkey] of [id] holds as [value];
  /// null when it holds none or one this version does not read: [value]
  /// must be a JSON object with `rpId`, `userHandle`, `userName`,
  /// `privateKey` and `created` as [value] writes them, `userDisplayName`
  /// a text when there; other keys are left for a later version. Never
  /// throws.
  static Passkey? parse(String id, String? value) {
    if (value == null) return null;
    final Object? json;
    try {
      json = jsonDecode(value);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, Object?>) return null;
    final (rpId, handle, name, display, key, made) = (
      json['rpId'],
      json['userHandle'],
      json['userName'],
      json['userDisplayName'],
      json['privateKey'],
      json['created'],
    );
    if (rpId is! String || handle is! String || name is! String) return null;
    if (display != null && display is! String) return null;
    if (key is! String || made is! String) return null;
    final created = DateTime.tryParse(made);
    final userHandle = _unbase64(handle);
    final privateKey = _unbase64(key);
    if (created == null || !created.isUtc) return null;
    if (userHandle == null || privateKey == null) return null;
    try {
      return Passkey(
        id: id,
        rpId: rpId,
        userHandle: userHandle,
        userName: name,
        userDisplayName: display as String?,
        created: created,
        privateKey: privateKey,
      );
    } on ArgumentError {
      return null;
    }
  }

  /// The value of its field: one JSON object, keys sorted, the bytes
  /// base64url without padding, `created` in ISO 8601 UTC,
  /// `userDisplayName` left out when null.
  String get value => jsonEncode({
    'created': created.toIso8601String(),
    'privateKey': _base64(_bytesOf(_key, 32)),
    'rpId': rpId,
    'userDisplayName': ?userDisplayName,
    'userHandle': _base64(userHandle),
    'userName': userName,
  });

  /// The credential id's bytes.
  Uint8List get rawId => _unbase64(id) ?? Uint8List(0);

  /// The public key, the uncompressed point of 65 bytes: 0x04, x, y.
  Uint8List get publicKey => _publicOf(_key);

  /// The DER ECDSA-SHA256 signature of [message], its k deterministic
  /// by RFC 6979: the same message gives the same bytes.
  Uint8List sign(List<int> message) {
    final signer = ECDSASigner(SHA256Digest(), HMac(SHA256Digest(), 64))
      ..init(
        true,
        PrivateKeyParameter<ECPrivateKey>(ECPrivateKey(_key, _curve)),
      );
    final signature =
        signer.generateSignature(Uint8List.fromList(message)) as ECSignature;
    return PasskeyBytes.derSignature(signature.r, signature.s);
  }

  @override
  String toString() => 'Passkey($id, $rpId, $userName)';
}

/// The bytes WebAuthn level 3 and CTAP2 want of a passkey (obf-1198, ADR
/// 0068), each built on its own.
abstract final class PasskeyBytes {
  /// [value] in CBOR (RFC 8949) as CTAP2 writes it canonically: an int
  /// as an unsigned or negative integer in its shortest head, a
  /// [Uint8List] as a byte string, a [String] as a text string of UTF-8,
  /// a [Map] of such keys and values with its keys sorted by major type,
  /// then by the length of their bytes, then by their bytes. Anything
  /// else is refused.
  static Uint8List cbor(Object value) {
    final out = BytesBuilder(copy: false);
    _cbor(out, value);
    return out.takeBytes();
  }

  /// The COSE_Key (RFC 9053) of the P-256 [publicKey], the uncompressed
  /// point of 65 bytes: `{1: 2, 3: -7, -1: 1, -2: x, -3: y}`.
  static Uint8List coseKey(Uint8List publicKey) {
    final (x, y) = _coordinates(publicKey);
    return cbor({1: 2, 3: passkeyAlgorithm, -1: 1, -2: x, -3: y});
  }

  /// The authenticatorData (WebAuthn level 3, 6.1): the SHA-256 of
  /// [rpId], the [flags], the sign count [signCount] as 4 bytes, and with
  /// [credentialId] and [publicKey] the attested credential data: the
  /// AAGUID of 16 zero bytes, the id's length as 2 bytes, the id and the
  /// COSE_Key of the public key.
  static Uint8List authenticatorData({
    required String rpId,
    required int flags,
    int signCount = 0,
    Uint8List? credentialId,
    Uint8List? publicKey,
  }) {
    if ((credentialId == null) != (publicKey == null)) {
      throw ArgumentError('a credential id goes with its public key');
    }
    final out = BytesBuilder(copy: false)
      ..add(sha256.convert(utf8.encode(rpId)).bytes)
      ..addByte(flags & 0xff)
      ..add(_bigEndian(signCount, 4));
    if (credentialId != null && publicKey != null) {
      if (credentialId.length > 0xffff) {
        throw ArgumentError.value(credentialId, 'credentialId', 'too long');
      }
      out
        ..add(Uint8List(16))
        ..add(_bigEndian(credentialId.length, 2))
        ..add(credentialId)
        ..add(coseKey(publicKey));
    }
    return out.takeBytes();
  }

  /// The attestationObject of [authenticatorData] with no attestation:
  /// `{"fmt": "none", "attStmt": {}, "authData": …}` in CBOR.
  static Uint8List attestationObject(Uint8List authenticatorData) => cbor({
    'fmt': 'none',
    'attStmt': const <Object, Object>{},
    'authData': authenticatorData,
  });

  /// The SubjectPublicKeyInfo (RFC 5480) of the P-256 [publicKey] in
  /// DER: id-ecPublicKey on prime256v1, the point as a bit string.
  static Uint8List subjectPublicKeyInfo(Uint8List publicKey) {
    _coordinates(publicKey);
    return Uint8List.fromList([..._spkiPrefix, ...publicKey]);
  }

  /// The ECDSA signature ([r], [s]) in DER: a SEQUENCE of two INTEGERs,
  /// each in its fewest bytes, a zero byte before one whose high bit is
  /// set.
  static Uint8List derSignature(BigInt r, BigInt s) {
    List<int> integer(BigInt v) {
      final bytes = _bytesOf(v, 0);
      final body = bytes.isEmpty || bytes.first >= 0x80 ? [0, ...bytes] : bytes;
      return [0x02, ..._derLength(body.length), ...body];
    }

    final body = [...integer(r), ...integer(s)];
    return Uint8List.fromList([0x30, ..._derLength(body.length), ...body]);
  }

  /// The clientDataJSON (WebAuthn level 3, 5.8.1.1) of a [type],
  /// `webauthn.create` or `webauthn.get`, for the [challenge] asked by
  /// the [origin], not cross-origin: its keys in the order the spec
  /// serializes them, each text as the spec escapes it.
  static String clientDataJson({
    required String type,
    required Uint8List challenge,
    required String origin,
  }) =>
      '{"type":${_ccd(type)},"challenge":${_ccd(_base64(challenge))},'
      '"origin":${_ccd(origin)},"crossOrigin":false}';
}

/// A request that is no passkey this app makes or signs with (obf-1198).
enum PasskeyProblem {
  /// The request is no JSON of the options, or lacks a part they need.
  notOptions,

  /// The site takes no ES256 key ([passkeyAlgorithm]).
  noEs256,

  /// A passkey of the credentials the site excludes is held here.
  excluded,
}

/// A request refused, with its [problem].
class PasskeyRefused implements Exception {
  final PasskeyProblem problem;

  const PasskeyRefused(this.problem);

  @override
  String toString() => 'PasskeyRefused(${problem.name})';
}

/// What a site asks to make a passkey (PublicKeyCredentialCreationOptions
/// as JSON, WebAuthn level 3, 5.4), read from the text Android's
/// Credential Manager hands over.
class PasskeyCreationOptions {
  final String rpId;
  final Uint8List userHandle;
  final String userName;
  final String? userDisplayName;
  final Uint8List challenge;

  /// The credential ids the site holds already, base64url without
  /// padding.
  final List<String> excludeCredentials;

  const PasskeyCreationOptions({
    required this.rpId,
    required this.userHandle,
    required this.userName,
    this.userDisplayName,
    required this.challenge,
    this.excludeCredentials = const [],
  });

  /// The options [json] holds. `rp.id` names the site, or else the host
  /// of [origin] when that is a web address of `https`; `user.id` and
  /// `challenge` are base64url, `user.id` of 1 to 64 bytes;
  /// `pubKeyCredParams` must name `public-key` with `alg` -7, or be
  /// empty, which the spec reads as ES256 and RS256. A credential of
  /// `excludeCredentials` whose id is no base64url is left out. Refused
  /// otherwise ([PasskeyRefused]).
  static PasskeyCreationOptions parse(String json, {String? origin}) {
    final options = _object(_decode(json));
    final rp = _object(options['rp'] ?? const <String, Object?>{});
    final user = _object(options['user']);
    final params = options['pubKeyCredParams'] ?? const <Object?>[];
    if (params is! List<Object?>) _refuse();
    if (params.isNotEmpty &&
        !params.any(
          (p) =>
              p is Map<String, Object?> &&
              p['type'] == 'public-key' &&
              p['alg'] is num &&
              p['alg'] == passkeyAlgorithm,
        )) {
      throw const PasskeyRefused(PasskeyProblem.noEs256);
    }
    final handle = _bytesAt(user, 'id');
    if (handle.isEmpty || handle.length > 64) _refuse();
    final name = user['name'];
    final display = user['displayName'];
    if (name is! String || (display != null && display is! String)) {
      _refuse();
    }
    return PasskeyCreationOptions(
      rpId: _rpId(rp['id'], origin),
      userHandle: handle,
      userName: name,
      userDisplayName: display as String?,
      challenge: _bytesAt(options, 'challenge'),
      excludeCredentials: _credentials(options['excludeCredentials']),
    );
  }

  /// The clientDataJSON of making the passkey for [origin].
  String clientDataJson(String origin) => PasskeyBytes.clientDataJson(
    type: 'webauthn.create',
    challenge: challenge,
    origin: origin,
  );
}

/// What a site asks to sign in with a passkey
/// (PublicKeyCredentialRequestOptions as JSON, WebAuthn level 3, 5.5).
class PasskeyRequestOptions {
  final String rpId;
  final Uint8List challenge;

  /// The credential ids the site takes, base64url without padding; any
  /// of the site's while empty.
  final List<String> allowCredentials;

  const PasskeyRequestOptions({
    required this.rpId,
    required this.challenge,
    this.allowCredentials = const [],
  });

  /// The options [json] holds: `rpId`, or else the host of [origin] when
  /// that is a web address of `https`; `challenge` base64url; a
  /// credential of `allowCredentials` whose id is no base64url is left
  /// out. Refused otherwise ([PasskeyRefused]).
  static PasskeyRequestOptions parse(String json, {String? origin}) {
    final options = _object(_decode(json));
    return PasskeyRequestOptions(
      rpId: _rpId(options['rpId'], origin),
      challenge: _bytesAt(options, 'challenge'),
      allowCredentials: _credentials(options['allowCredentials']),
    );
  }

  /// The clientDataJSON of signing in for [origin].
  String clientDataJson(String origin) => PasskeyBytes.clientDataJson(
    type: 'webauthn.get',
    challenge: challenge,
    origin: origin,
  );
}

/// A passkey made ([Passkeys.create]): the Login it went into and what
/// goes back to the site.
class PasskeyRegistration {
  /// The credential id, base64url without padding.
  final String credentialId;

  /// The Login the passkey lies in.
  final String noteId;
  final Uint8List authenticatorData;
  final Uint8List attestationObject;

  /// The public key's SubjectPublicKeyInfo in DER.
  final Uint8List publicKey;

  /// The clientDataJSON hashed; null when the caller gave its hash.
  final String? clientDataJson;

  const PasskeyRegistration({
    required this.credentialId,
    required this.noteId,
    required this.authenticatorData,
    required this.attestationObject,
    required this.publicKey,
    this.clientDataJson,
  });

  /// The registration response as Android's Credential Manager takes it,
  /// `PublicKeyCredential.toJSON()` of WebAuthn level 3, keys sorted.
  /// Without [clientDataJson] its `clientDataJSON` is `{}`, which the
  /// browser that gave the hash puts its own in place of.
  String get responseJson => jsonEncode({
    'authenticatorAttachment': 'platform',
    'clientExtensionResults': const <String, Object?>{},
    'id': credentialId,
    'rawId': credentialId,
    'response': {
      'attestationObject': _base64(attestationObject),
      'authenticatorData': _base64(authenticatorData),
      'clientDataJSON': _clientData(clientDataJson),
      'publicKey': _base64(publicKey),
      'publicKeyAlgorithm': passkeyAlgorithm,
      'transports': const ['internal', 'hybrid'],
    },
    'type': 'public-key',
  });
}

/// A sign-in with a passkey ([Passkeys.assertion]): what goes back to
/// the site.
class PasskeyAssertion {
  /// The credential id, base64url without padding.
  final String credentialId;
  final Uint8List authenticatorData;

  /// The DER ECDSA-SHA256 signature of the authenticatorData and the
  /// clientDataHash.
  final Uint8List signature;
  final Uint8List userHandle;

  /// The clientDataJSON hashed; null when the caller gave its hash.
  final String? clientDataJson;

  const PasskeyAssertion({
    required this.credentialId,
    required this.authenticatorData,
    required this.signature,
    required this.userHandle,
    this.clientDataJson,
  });

  /// The authentication response as Android's Credential Manager takes
  /// it, `PublicKeyCredential.toJSON()` of WebAuthn level 3, keys sorted;
  /// `clientDataJSON` as [PasskeyRegistration.responseJson] has it.
  String get responseJson => jsonEncode({
    'authenticatorAttachment': 'platform',
    'clientExtensionResults': const <String, Object?>{},
    'id': credentialId,
    'rawId': credentialId,
    'response': {
      'authenticatorData': _base64(authenticatorData),
      'clientDataJSON': _clientData(clientDataJson),
      'signature': _base64(signature),
      'userHandle': _base64(userHandle),
    },
    'type': 'public-key',
  });
}

/// A passkey offered for a site ([Passkeys.forRp]), with the Login it
/// lies in.
class PasskeyOffer {
  /// The credential id, base64url without padding.
  final String credentialId;

  /// The Login it lies in, and that Login's name as it shows.
  final String noteId;
  final String name;

  /// The account at the site, as the site named it.
  final String userName;
  final String? userDisplayName;
  final DateTime created;

  const PasskeyOffer({
    required this.credentialId,
    required this.noteId,
    required this.name,
    required this.userName,
    this.userDisplayName,
    required this.created,
  });
}

/// The phone as a passkey provider (obf-1198, ADR 0068): a passkey is
/// made into a Login, offered for its site and signs a sign-in. Only
/// the log counts: a passkey of a pending set shown is neither offered
/// nor used, and one of a Login trashed, merged or made a Plain Note
/// again neither.
class Passkeys {
  final Store store;

  Passkeys(this.store);

  /// Makes a passkey for the site [rpId] and its account [userHandle],
  /// [userName] and [displayName], and writes it into a Login: the
  /// newest one neither trashed nor merged of the username [userName]
  /// (trimmed, ASCII letters in any case) with an address on the host
  /// [rpId], one this Device may change first and one holding a passkey
  /// of that account first among those; else a new Login in Unsorted
  /// named [rpId] with that username and the address `https://<rpId>`.
  /// A passkey of the same site and account in that Login is removed.
  /// The key and the 16 bytes of the credential id come from [random],
  /// secure bytes unless given; the clientDataHash is [clientDataHash],
  /// 32 bytes, or the SHA-256 of [clientDataJson], one of them given.
  /// Refused ([PasskeyRefused]) when a passkey of [excludeCredentials]
  /// for the site is held, and with a [StateError] when the Logins that
  /// match may not be changed here.
  PasskeyRegistration create({
    required String rpId,
    required Uint8List userHandle,
    required String userName,
    String? displayName,
    Uint8List? clientDataHash,
    String? clientDataJson,
    List<String> excludeCredentials = const [],
    Uint8List Function(int length)? random,
  }) {
    _hashOf(clientDataHash, clientDataJson);
    final site = _site(rpId);
    if (excludeCredentials.isNotEmpty &&
        forRp(site, allowCredentials: excludeCredentials).isNotEmpty) {
      throw const PasskeyRefused(PasskeyProblem.excluded);
    }
    final bytes = random ?? _secureBytes;
    final passkey = Passkey(
      id: _base64(bytes(16)),
      rpId: site,
      userHandle: userHandle,
      userName: userName,
      userDisplayName: displayName,
      created: store.clock(),
      privateKey: _newKey(bytes),
    );
    final noteId = store.batch(() {
      final String noteId;
      if (_loginFor(passkey) case final id?) {
        noteId = id;
      } else {
        noteId = Notes(store).capture(passkey.rpId).id;
        final name = userName.trim();
        final line = !name.contains('\n') && !name.contains('\r');
        LoginFields(
          username: name.isEmpty || !line ? null : name,
          addresses: ['https://${passkey.rpId}'],
        ).writeTo(store, noteId);
      }
      for (final held in _passkeysOf(
        Store.latestFields(store.loggedHistory(noteId)),
      )) {
        if (held.rpId == passkey.rpId &&
            _same(held.userHandle, passkey.userHandle)) {
          store.append(noteId, LoginKeys.passkey(held.id), null);
        }
      }
      store.append(noteId, LoginKeys.passkey(passkey.id), passkey.value);
      return noteId;
    });
    final authenticatorData = PasskeyBytes.authenticatorData(
      rpId: passkey.rpId,
      flags: PasskeyFlags.created,
      credentialId: passkey.rawId,
      publicKey: passkey.publicKey,
    );
    return PasskeyRegistration(
      credentialId: passkey.id,
      noteId: noteId,
      authenticatorData: authenticatorData,
      attestationObject: PasskeyBytes.attestationObject(authenticatorData),
      publicKey: PasskeyBytes.subjectPublicKeyInfo(passkey.publicKey),
      clientDataJson: clientDataJson,
    );
  }

  /// [create] for the [options] a site gave: with the clientDataHash
  /// [clientDataHash] a browser gave, else the clientDataJSON of the
  /// options for [origin].
  PasskeyRegistration createFor(
    PasskeyCreationOptions options, {
    String? origin,
    Uint8List? clientDataHash,
    Uint8List Function(int length)? random,
  }) => create(
    rpId: options.rpId,
    userHandle: options.userHandle,
    userName: options.userName,
    displayName: options.userDisplayName,
    clientDataHash: clientDataHash,
    clientDataJson: clientDataHash == null
        ? options.clientDataJson(_origin(origin))
        : null,
    excludeCredentials: options.excludeCredentials,
    random: random,
  );

  /// The passkeys for the site [rpId] of Logins neither trashed nor
  /// merged, those of [allowCredentials] alone when it is not empty,
  /// newest first, by id among those made at once.
  List<PasskeyOffer> forRp(
    String rpId, {
    List<String> allowCredentials = const [],
  }) {
    final site = _site(rpId);
    final allowed = {
      for (final id in allowCredentials)
        if (_unbase64(id) case final raw?) _base64(raw),
    };
    final offers = [
      for (final (noteId, passkey) in _held())
        if (passkey.rpId == site &&
            (allowed.isEmpty || allowed.contains(passkey.id)))
          PasskeyOffer(
            credentialId: passkey.id,
            noteId: noteId,
            name: _nameOf(noteId),
            userName: passkey.userName,
            userDisplayName: passkey.userDisplayName,
            created: passkey.created,
          ),
    ];
    offers.sort((a, b) {
      final by = b.created.compareTo(a.created);
      return by != 0 ? by : a.credentialId.compareTo(b.credentialId);
    });
    return offers;
  }

  /// Signs in to the site [rpId] with the passkey [credentialId] of a
  /// Login neither trashed nor merged: the authenticatorData, sign count
  /// 0, and its signature together with the clientDataHash
  /// [clientDataHash], 32 bytes, or the SHA-256 of [clientDataJson], one
  /// of them given. Null when no such passkey of that site is held.
  PasskeyAssertion? assertion({
    required String credentialId,
    required String rpId,
    Uint8List? clientDataHash,
    String? clientDataJson,
  }) {
    final hash = _hashOf(clientDataHash, clientDataJson);
    final raw = _unbase64(credentialId);
    if (raw == null) return null;
    final id = _base64(raw);
    final site = _site(rpId);
    for (final (_, passkey) in _held()) {
      if (passkey.id != id || passkey.rpId != site) continue;
      final authenticatorData = PasskeyBytes.authenticatorData(
        rpId: passkey.rpId,
        flags: PasskeyFlags.asserted,
      );
      return PasskeyAssertion(
        credentialId: passkey.id,
        authenticatorData: authenticatorData,
        signature: passkey.sign([...authenticatorData, ...hash]),
        userHandle: passkey.userHandle,
        clientDataJson: clientDataJson,
      );
    }
    return null;
  }

  /// [assertion] for the [options] a site gave, with the passkey
  /// [credentialId] the person picked: with the clientDataHash
  /// [clientDataHash] a browser gave, else the clientDataJSON of the
  /// options for [origin]. Null as there, and for a passkey the options
  /// do not allow.
  PasskeyAssertion? assertionFor(
    PasskeyRequestOptions options,
    String credentialId, {
    String? origin,
    Uint8List? clientDataHash,
  }) {
    final allowed = options.allowCredentials;
    final raw = _unbase64(credentialId);
    if (raw == null) return null;
    if (allowed.isNotEmpty && !allowed.contains(_base64(raw))) return null;
    return assertion(
      credentialId: credentialId,
      rpId: options.rpId,
      clientDataHash: clientDataHash,
      clientDataJson: clientDataHash == null
          ? options.clientDataJson(_origin(origin))
          : null,
    );
  }

  /// The Login [passkey] goes into, as the log holds it; null for a new
  /// one.
  String? _loginFor(Passkey passkey) {
    final name = _asciiLower(passkey.userName.trim());
    final site = _host(passkey.rpId);
    if (site.isEmpty) return null;
    bool matches(Map<String, String?> fields) =>
        parseListKind(fields[ChecklistKeys.kind])?.list == LoginKeys.login &&
        _asciiLower((fields[LoginKeys.username] ?? '').trim()) == name &&
        Logins.addressesOf(fields[LoginKeys.addresses])
            .any((a) => _host(a) == site);
    final logins = Logins(store);
    final found = <({String id, bool mine, bool holds, String captured})>[];
    for (final MapEntry(key: id, value: shown)
        in store.currentFieldsOfType(NoteKeys.typeNote).entries) {
      if (!matches(shown)) continue;
      final fields = _loggedLogin(id, logins);
      if (fields == null || !matches(fields)) continue;
      found.add((
        id: id,
        mine: logins.mayChange(id),
        holds: _passkeysOf(fields).any(
          (held) =>
              held.rpId == passkey.rpId &&
              _same(held.userHandle, passkey.userHandle),
        ),
        captured: fields[NoteKeys.captured] ?? '',
      ));
    }
    if (found.isEmpty) return null;
    int rank(bool b) => b ? 0 : 1;
    found.sort((a, b) {
      for (final by in [
        rank(a.mine).compareTo(rank(b.mine)),
        rank(a.holds).compareTo(rank(b.holds)),
        b.captured.compareTo(a.captured),
        a.id.compareTo(b.id),
      ]) {
        if (by != 0) return by;
      }
      return 0;
    });
    final first = found.first;
    if (!first.mine) {
      throw StateError('the Login ${first.id} may not be changed here');
    }
    return first.id;
  }

  /// Each passkey of a Login neither trashed nor merged with its Note, as
  /// the log holds it: what a pending set shown adds is not read.
  Iterable<(String, Passkey)> _held() sync* {
    final logins = Logins(store);
    for (final MapEntry(key: id, value: shown)
        in store.currentFieldsOfType(NoteKeys.typeNote).entries) {
      if (!shown.keys.any(_isPasskeyKey)) continue;
      final fields = _loggedLogin(id, logins);
      if (fields == null) continue;
      for (final passkey in _passkeysOf(fields)) {
        yield (id, passkey);
      }
    }
  }

  /// The fields of the Note [noteId] as the log holds them, without what
  /// a pending set shown adds, while it is a Login neither trashed nor
  /// merged; null otherwise.
  Map<String, String?>? _loggedLogin(String noteId, Logins logins) {
    final fields = Store.latestFields(store.loggedHistory(noteId));
    if (fields[NoteKeys.type] != NoteKeys.typeNote ||
        fields[NoteKeys.trashed] != null ||
        fields[NoteKeys.merged] != null ||
        parseListKind(fields[ChecklistKeys.kind])?.list != LoginKeys.login ||
        !logins.isLogin(noteId)) {
      return null;
    }
    return fields;
  }

  /// The passkeys a Note's [fields] hold that read.
  static List<Passkey> _passkeysOf(Map<String, String?> fields) => [
    for (final MapEntry(:key, :value) in fields.entries)
      if (_isPasskeyKey(key))
        ?Passkey.parse(key.substring(LoginKeys.passkeyPrefix.length), value),
  ];

  /// The name of the Login [noteId] as it shows, trimmed.
  String _nameOf(String noteId) {
    final note = Notes(store).byId(noteId);
    return note == null ? '' : NoteKinds.name(note.screenText).trim();
  }
}

/// Whether [key] is the field of a passkey.
bool _isPasskeyKey(String key) =>
    key.length > LoginKeys.passkeyPrefix.length &&
    key.startsWith(LoginKeys.passkeyPrefix);

/// The clientDataHash: [hash], 32 bytes, or the SHA-256 of [json]; one
/// of them must be given.
Uint8List _hashOf(Uint8List? hash, String? json) {
  if ((hash == null) == (json == null)) {
    throw ArgumentError('one of clientDataHash and clientDataJson');
  }
  if (hash != null) {
    if (hash.length != 32) {
      throw ArgumentError.value(hash, 'clientDataHash', 'not 32 bytes');
    }
    return hash;
  }
  return Uint8List.fromList(sha256.convert(utf8.encode(json ?? '')).bytes);
}

/// [origin], which a clientDataJSON needs.
String _origin(String? origin) =>
    origin ?? (throw ArgumentError('an origin or a clientDataHash'));

/// The response's `clientDataJSON` for [json]: `{}` without one.
String _clientData(String? json) => _base64(utf8.encode(json ?? '{}'));

/// [rpId] as a passkey holds it: trimmed, ASCII letters in lower case.
String _site(String rpId) => _asciiLower(rpId.trim());

/// Whether [site] is a host alone, as an rpId is: not empty, without
/// white space, control characters and any of `/`, `\`, `?`, `#`, `@` and
/// `:`, so it goes into a Login's address and name as one line.
bool _isSite(String site) =>
    site.isNotEmpty &&
    !site.runes.any(
      (c) =>
          c <= 0x20 ||
          c == 0x7f ||
          c == 0x85 ||
          '/\\?#@:'.contains(String.fromCharCode(c)) ||
          _isWideSpace(c),
    );

/// Whether [c] is a white space or line break beyond ASCII.
bool _isWideSpace(int c) =>
    c == 0xa0 ||
    c == 0x1680 ||
    (c >= 0x2000 && c <= 0x200a) ||
    c == 0x2028 ||
    c == 0x2029 ||
    c == 0x202f ||
    c == 0x205f ||
    c == 0x3000;

/// The host of the address [address] as it is compared to a site: in
/// lower case, without `www.` and dots at its end ([hostOfAddresses]).
String _host(String address) {
  var host = _asciiLower(hostOfAddresses([address.trim()]));
  while (host.endsWith('.')) {
    host = host.substring(0, host.length - 1);
  }
  return host;
}

/// Whether [a] and [b] hold the same bytes.
bool _same(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// [text] with its ASCII capitals in lower case, nothing else changed.
String _asciiLower(String text) => String.fromCharCodes([
  for (final c in text.codeUnits) c >= 0x41 && c <= 0x5A ? c | 0x20 : c,
]);

// ------------------------------------------------------ request JSON

Never _refuse() => throw const PasskeyRefused(PasskeyProblem.notOptions);

Object? _decode(String json) {
  try {
    return jsonDecode(json);
  } on FormatException {
    _refuse();
  }
}

Map<String, Object?> _object(Object? json) =>
    json is Map<String, Object?> ? json : _refuse();

/// The bytes of the base64url text at [key] of [json].
Uint8List _bytesAt(Map<String, Object?> json, String key) {
  final text = json[key];
  if (text is! String) _refuse();
  return _unbase64(text) ?? _refuse();
}

/// The site of `rp.id` or `rpId` [id], else of the `https` [origin].
String _rpId(Object? id, String? origin) {
  if (id != null && id is! String) _refuse();
  var site = _site(id as String? ?? '');
  if (site.isEmpty && origin != null) {
    final uri = Uri.tryParse(origin.trim());
    if (uri != null && uri.scheme == 'https') site = _site(uri.host);
  }
  return _isSite(site) ? site : _refuse();
}

/// The ids of the credential descriptors [list], base64url without
/// padding; those that are no base64url left out.
List<String> _credentials(Object? list) {
  if (list == null) return const [];
  if (list is! List<Object?>) _refuse();
  return [
    for (final c in list)
      if (c is Map<String, Object?>)
        if (c['id'] case final String id)
          if (_unbase64(id) case final raw? when raw.isNotEmpty) _base64(raw),
  ];
}

// ------------------------------------------------------ bytes

final _curve = ECCurve_secp256r1();

/// id-ecPublicKey (1.2.840.10045.2.1) on prime256v1 (1.2.840.10045.3.1.7)
/// and the head of the BIT STRING of 66 bytes the point follows.
const _spkiPrefix = [
  0x30, 0x59, 0x30, 0x13, 0x06, 0x07, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, //
  0x01, 0x06, 0x08, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07, 0x03,
  0x42, 0x00,
];

/// The scalar [bytes] hold, 32 of them, when it is from 1 to n - 1.
BigInt? _scalar(List<int> bytes) {
  if (bytes.length != 32) return null;
  final d = _unsigned(bytes);
  return d > BigInt.zero && d < _curve.n ? d : null;
}

/// A new private key of 32 bytes of [bytes], drawn again until it is a
/// scalar of P-256.
Uint8List _newKey(Uint8List Function(int length) bytes) {
  while (true) {
    final key = bytes(32);
    if (_scalar(key) != null) return Uint8List.fromList(key);
  }
}

Uint8List _publicOf(BigInt d) {
  final point = _curve.G * d;
  if (point == null) throw StateError('no public key');
  return point.getEncoded(false);
}

/// The x and y of the uncompressed point [publicKey], 32 bytes each.
(Uint8List, Uint8List) _coordinates(Uint8List publicKey) {
  if (publicKey.length != 65 || publicKey.first != 0x04) {
    throw ArgumentError.value(publicKey, 'publicKey', 'no uncompressed point');
  }
  return (publicKey.sublist(1, 33), publicKey.sublist(33));
}

Uint8List _secureBytes(int length) {
  final random = Random.secure();
  return Uint8List.fromList([
    for (var i = 0; i < length; i++) random.nextInt(256),
  ]);
}

BigInt _unsigned(List<int> bytes) {
  var v = BigInt.zero;
  for (final b in bytes) {
    v = (v << 8) | BigInt.from(b);
  }
  return v;
}

/// [v] big-endian in [length] bytes, zeros in front; in its fewest bytes
/// for a [length] of 0, none for 0.
Uint8List _bytesOf(BigInt v, int length) {
  final out = <int>[];
  var rest = v;
  while (rest > BigInt.zero) {
    out.add((rest & BigInt.from(0xff)).toInt());
    rest >>= 8;
  }
  while (out.length < length) {
    out.add(0);
  }
  return Uint8List.fromList(out.reversed.toList());
}

/// [v], not negative, big-endian in [length] bytes.
Uint8List _bigEndian(int v, int length) => Uint8List.fromList([
  for (var i = length - 1; i >= 0; i--) (v >> (8 * i)) & 0xff,
]);

List<int> _derLength(int length) => length < 0x80 ? [length] : [0x81, length];

void _cbor(BytesBuilder out, Object value) {
  switch (value) {
    case int v when v >= 0:
      _cborHead(out, 0, v);
    case int v:
      _cborHead(out, 1, -1 - v);
    case Uint8List v:
      _cborHead(out, 2, v.length);
      out.add(v);
    case String v:
      final bytes = utf8.encode(v);
      _cborHead(out, 3, bytes.length);
      out.add(bytes);
    case Map<Object?, Object?> v:
      final entries = [
        for (final MapEntry(:key, :value) in v.entries)
          (
            PasskeyBytes.cbor(key ?? (throw ArgumentError('a null key'))),
            value ?? (throw ArgumentError('a null value')),
          ),
      ]..sort((a, b) => _cborKeyOrder(a.$1, b.$1));
      _cborHead(out, 5, entries.length);
      for (final (key, entry) in entries) {
        out.add(key);
        _cbor(out, entry);
      }
    default:
      throw ArgumentError.value(value, 'value', 'not written as CBOR here');
  }
}

/// The head of an item of the major type [major] and the argument [n],
/// in its fewest bytes.
void _cborHead(BytesBuilder out, int major, int n) {
  final type = major << 5;
  if (n < 24) {
    out.addByte(type | n);
  } else if (n < 0x100) {
    out
      ..addByte(type | 24)
      ..addByte(n);
  } else if (n < 0x10000) {
    out
      ..addByte(type | 25)
      ..add(_bigEndian(n, 2));
  } else if (n < 0x100000000) {
    out
      ..addByte(type | 26)
      ..add(_bigEndian(n, 4));
  } else {
    out
      ..addByte(type | 27)
      ..add(_bigEndian(n, 8));
  }
}

/// CTAP2's canonical order of the encoded keys [a] and [b]: by major
/// type, then by length, then byte by byte.
int _cborKeyOrder(Uint8List a, Uint8List b) {
  final major = (a.first >> 5).compareTo(b.first >> 5);
  if (major != 0) return major;
  if (a.length != b.length) return a.length.compareTo(b.length);
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return a[i].compareTo(b[i]);
  }
  return 0;
}

/// [bytes] in base64url without padding.
String _base64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

/// The bytes of the base64url [text], padded or not; null when it is no
/// base64url.
Uint8List? _unbase64(String text) {
  var body = text;
  while (body.endsWith('=')) {
    body = body.substring(0, body.length - 1);
  }
  if (body.length % 4 == 1 || !RegExp(r'^[A-Za-z0-9_-]*$').hasMatch(body)) {
    return null;
  }
  try {
    return base64Url.decode(base64Url.normalize(body));
  } on FormatException {
    return null;
  }
}

/// [text] as the spec's CCDToString writes it: in quotes, `"` and `\`
/// after a backslash, a code point below 0x20 as `\u` and four
/// lowercase hex digits, everything else as it is.
String _ccd(String text) {
  final out = StringBuffer('"');
  for (final c in text.runes) {
    if (c == 0x22 || c == 0x5c) {
      out
        ..write(r'\')
        ..writeCharCode(c);
    } else if (c < 0x20) {
      out.write('\\u${c.toRadixString(16).padLeft(4, '0')}');
    } else {
      out.writeCharCode(c);
    }
  }
  out.write('"');
  return out.toString();
}
