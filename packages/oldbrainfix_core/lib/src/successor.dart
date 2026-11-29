import 'dart:convert';
import 'dart:typed_data';

import 'pairing.dart';
import 'signing.dart';
import 'store.dart';
import 'sync.dart';

/// The successor of a restored Device (ADR 0016, obf-1169): a Device a
/// Backup was restored on keeps an identity of its own and takes over
/// the old one's pairings. At the restore it signs, as the old Device
/// whose seed the Backup carries, that it succeeds it: its key record
/// and the fingerprint of the certificate it hosts with. A paired Device
/// that pinned the old Device's key as verified takes that statement and
/// pairs the successor in the old one's place, without a new code. The
/// desktop core keeps the twin, `successor.rs`.

/// The header a restored Device sends its statement in, on every request
/// of an automatic sync: base64 of its JSON.
const successorHeader = 'x-oldbrainfix-successor';

/// The paired host's path that answers with its statement: asked with a
/// nonce from `/challenge` and nothing else, once the host's certificate
/// was not the one pinned.
const successorPath = '/successor';

/// The local setting the statement is kept in; never carried by a
/// Backup, never synced.
const _successorKey = 'successor';

/// The bytes the old Device signs: that [device], with [publicKey] and
/// hosting with the certificate of [fingerprint], succeeds [old].
Uint8List successorBytes({
  required String old,
  required String device,
  required List<int> publicKey,
  required String fingerprint,
}) => Uint8List.fromList(
  utf8.encode(
    jsonEncode([
      'successor',
      old,
      device,
      base64.encode(publicKey),
      fingerprint,
    ]),
  ),
);

/// That the Device of [key] succeeds [old], signed by [old]'s key.
class SuccessorStatement {
  /// The old Device's id.
  final String old;

  /// The successor's key record.
  final KeyRecord key;

  /// The fingerprint of the certificate the successor hosts with, hex.
  final String fingerprint;

  /// The old Device's signature over [successorBytes].
  final String signature;

  const SuccessorStatement({
    required this.old,
    required this.key,
    required this.fingerprint,
    required this.signature,
  });

  /// The statement that the Device of [record], hosting with the
  /// certificate of [fingerprint], succeeds the Device of [oldKey].
  factory SuccessorStatement.make(
    SigningKey oldKey,
    KeyRecord record,
    String fingerprint,
  ) {
    final old = deviceIdFromKey(oldKey.publicKey);
    return SuccessorStatement(
      old: old,
      key: record,
      fingerprint: fingerprint,
      signature: oldKey.sign(
        successorBytes(
          old: old,
          device: record.device,
          publicKey: record.publicKey,
          fingerprint: fingerprint,
        ),
      ),
    );
  }

  /// The successor's id.
  String get device => key.device;

  /// Keys sorted, as the desktop core writes it.
  Map<String, Object?> toJson() => {
    'fingerprint': fingerprint,
    'key': key.toJson(),
    'old': old,
    'sig': signature,
  };

  /// As it goes in [successorHeader].
  String get header => base64.encode(utf8.encode(jsonEncode(toJson())));

  /// The statement in [json], or null when it is none: a whole
  /// fingerprint, a valid key record of a Device other than [old].
  static SuccessorStatement? fromJson(Object? json) {
    if (json
        case {
          'fingerprint': final String fingerprint,
          'key': final Object key,
          'old': final String old,
          'sig': final String sig,
        }
        when _wholeFingerprint.hasMatch(fingerprint)) {
      final record = KeyRecord.fromJson(key);
      if (record == null || !record.valid || record.device == old) return null;
      return SuccessorStatement(
        old: old,
        key: record,
        fingerprint: fingerprint,
        signature: sig,
      );
    }
    return null;
  }

  /// The statement in a [successorHeader] value, or null.
  static SuccessorStatement? fromHeader(String? value) {
    if (value == null) return null;
    try {
      return fromJson(jsonDecode(utf8.decode(base64.decode(value))));
    } on FormatException {
      return null;
    }
  }

  /// Whether [oldKey] signed it.
  bool signedBy(List<int> oldKey) =>
      deviceIdFromKey(oldKey) == old &&
      verifySignature(
        oldKey,
        successorBytes(
          old: old,
          device: device,
          publicKey: key.publicKey,
          fingerprint: fingerprint,
        ),
        signature,
      );
}

final _wholeFingerprint = RegExp(r'^[0-9a-f]{64}$');

/// The successor of a restored Device, on both sides.
extension Successors on Store {
  /// The statement this Device keeps that it succeeds the Device a
  /// Backup restored here was made on; null on any other Device.
  SuccessorStatement? get successorStatement {
    final raw = localSetting(_successorKey);
    if (raw == null) return null;
    try {
      return SuccessorStatement.fromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  /// Keeps [statement] as this Device's own.
  void keepSuccessorStatement(SuccessorStatement statement) =>
      setLocalSetting(_successorKey, jsonEncode(statement.toJson()));

  /// The headers this Device's requests of an automatic sync carry: its
  /// statement, when it is a successor.
  Map<String, String> get successorHeaders => {
    if (successorStatement case final s?) successorHeader: s.header,
  };

  /// Takes [statement] from another Device: when its old Device is
  /// paired here, its key pinned as verified signed it, and neither
  /// Device is this one, the successor is paired in its place, with its
  /// name, address, address by hand, its switch for automatic sync and
  /// whether it is another person's Device; its key is pinned as
  /// verified, the old Device's stays, so the entries it wrote are still
  /// checked against it. What the old Device was last said to hold is
  /// not carried: the successor may hold less. Returns the successor's
  /// id, or null when nothing was taken.
  String? takeSuccessor(SuccessorStatement? statement) {
    if (statement == null) return null;
    final self = deviceId;
    final old = statement.old;
    final device = statement.device;
    if (old == self || device == self || device == old) return null;
    final paired = pairedDevice(old);
    final pinned = pinnedKey(old);
    if (paired == null ||
        pinned == null ||
        pinned.trust != KeyTrust.verified ||
        !statement.signedBy(pinned.record.publicKey)) {
      return null;
    }
    learnKeys([statement.key], verifiedDevice: device);
    rememberDevice(
      PairedDevice(
        id: device,
        name: paired.name,
        fingerprint: statement.fingerprint,
        host: paired.host,
        port: paired.port,
        lastSync: paired.lastSync,
        shared: paired.shared,
      ),
    );
    if (!autoSyncOn(old)) setAutoSync(device, false);
    if (handAddress(old) case final hand?) setHandAddress(device, hand.text);
    forgetDevice(old);
    return device;
  }
}
